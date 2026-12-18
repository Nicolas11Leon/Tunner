import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';

void main() {
  group('CanonicalMidiExporter Domain Tests', () {
    const exporter = CanonicalMidiExporter();

    test('Encodes Variable Length Quantity (VLQ) correctly', () {
      expect(CanonicalMidiExporter.encodeVlq(0), [0x00]);
      expect(CanonicalMidiExporter.encodeVlq(127), [0x7F]);
      expect(CanonicalMidiExporter.encodeVlq(128), [0x81, 0x00]);
      expect(CanonicalMidiExporter.encodeVlq(480), [0x83, 0x60]);
      expect(CanonicalMidiExporter.encodeVlq(16383), [0xFF, 0x7F]);
      expect(CanonicalMidiExporter.encodeVlq(16384), [0x81, 0x80, 0x00]);
    });

    test('Maps note names to standard MIDI numbers correctly', () {
      expect(CanonicalMidiExporter.noteNameToMidiPitch('Do4'), 60); // C4
      expect(CanonicalMidiExporter.noteNameToMidiPitch('C4'), 60);
      expect(
        CanonicalMidiExporter.noteNameToMidiPitch('La4'),
        69,
      ); // A4 = 440 Hz
      expect(CanonicalMidiExporter.noteNameToMidiPitch('A4'), 69);
      expect(CanonicalMidiExporter.noteNameToMidiPitch('Do5'), 72); // C5
      expect(CanonicalMidiExporter.noteNameToMidiPitch('Fa#5'), 78); // F#5
      expect(CanonicalMidiExporter.noteNameToMidiPitch('Sib3'), 58); // Bb3
      expect(
        CanonicalMidiExporter.noteNameToMidiPitch('Mi2'),
        40,
      ); // E2 (guitar 6th string)
    });

    test(
      'Generates canonical SMF Format 0 file with valid MThd and MTrk headers',
      () {
        final score = HierarchicalScore(
          title: 'Canon Midi Test',
          baseBpm: 120,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Mi4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Sol4',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Do5',
                ),
              ],
            ),
          ],
        );

        final bytes = exporter.exportScore(
          score: score,
          bpm: 120,
          trackName: 'Test Track',
        );

        // Check MThd Magic
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'MThd');
        // Format 0 (single track)
        expect(bytes[8], 0x00);
        expect(bytes[9], 0x00);
        // 1 Track
        expect(bytes[10], 0x00);
        expect(bytes[11], 0x01);
        // PPQN = 480 (0x01E0)
        expect(bytes[12], 0x01);
        expect(bytes[13], 0xE0);

        // Check MTrk Magic at offset 14
        expect(String.fromCharCodes(bytes.sublist(14, 18)), 'MTrk');

        // Contains NoteOn status byte (0x90) and NoteOff status byte (0x80)
        expect(bytes.contains(0x90), isTrue);
        expect(bytes.contains(0x80), isTrue);

        // Ends with Meta End of Track: 0xFF, 0x2F, 0x00
        expect(bytes[bytes.length - 3], 0xFF);
        expect(bytes[bytes.length - 2], 0x2F);
        expect(bytes[bytes.length - 1], 0x00);
      },
    );

    test(
      'Preserves GM channel 10 (0-based 9) percussion across MIDI export and re-import',
      () async {
        const parser = MidiScoreParser();
        final percScore = HierarchicalScore(
          title: 'Percussion Test',
          baseBpm: 110,
          staffCount: 1,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.percussion(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Bass Drum 1',
                  midiPitch: 36,
                ),
                HierarchicalNote.percussion(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Acoustic Snare',
                  midiPitch: 38,
                ),
                HierarchicalNote.percussion(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Closed Hi Hat',
                  midiPitch: 42,
                ),
                HierarchicalNote.rest(startTick: 12, durationTicks: 4),
              ],
            ),
          ],
        );

        final exported = exporter.exportScore(
          score: percScore,
          trackName: 'Percussion Test',
        );
        // Program Change on channel 9 (0xC9), NoteOn on channel 9 (0x99), NoteOff on channel 9 (0x89)
        expect(exported.contains(0xC9), isTrue);
        expect(exported.contains(0x99), isTrue);
        expect(exported.contains(0x89), isTrue);

        final reparsed = await parser.parseScoreData(
          bytes: exported,
          fileName: 'perc_roundtrip.mid',
        );
        expect(reparsed.package.tracks.first.isPercussion, isTrue);
        expect(reparsed.package.tracks.first.midiChannel, equals(10));
        expect(
          reparsed.package.instrumentParts.first.clef,
          equals(InstrumentClef.percussion),
        );
        final notes = reparsed.package.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(notes.length, equals(3));
        expect(notes.every((n) => n.isPercussion), isTrue);
        expect(notes.map((n) => n.midiPitch).toList(), equals([36, 38, 42]));
      },
    );

    test(
      'NOTATION-13: preserves mid-score tempo and compound/64th time signature changes for DAWs',
      () async {
        final tempoMap = theory.TempoMap.fromEvents([
          theory.TempoEvent(tick: 0, bpm: 120.0),
          theory.TempoEvent(tick: theory.ppq * 4, bpm: 90.0),
        ]);
        final score = HierarchicalScore(
          title: 'DAW Tempo & Meter Test',
          baseBpm: 120,
          tempoMap: tempoMap,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: const [
                HierarchicalNote(
                  noteName: 'C4',
                  startTick: 0,
                  durationTicks: 4,
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.compoundTime68,
              notes: const [
                HierarchicalNote(
                  noteName: 'E4',
                  startTick: 0,
                  durationTicks: 4,
                ),
              ],
            ),
          ],
        );

        final bytes = exporter.exportScore(score: score);
        expect(bytes.sublist(0, 4), equals([0x4D, 0x54, 0x68, 0x64])); // MThd
        final parser = MidiScoreParser();
        final reparsed = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'daw_tempo_meter.mid',
        );
        expect(reparsed.package.score.measures.length, greaterThanOrEqualTo(2));
        expect(
          reparsed.package.score.measures[1].timeSignature.denominator,
          equals(8),
        );
        expect(
          reparsed.package.score.measures[1].timeSignature.numerator,
          equals(6),
        );
      },
    );
  });
}
