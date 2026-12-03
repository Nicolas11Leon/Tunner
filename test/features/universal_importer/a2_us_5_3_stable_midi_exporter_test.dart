import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';

void main() {
  group('A2-US-5.3 Stable MIDI Exporter Tests', () {
    const exporter = CanonicalMidiExporter();

    test(
      '1. Deterministic & stable ordering at same tick: meta < ProgramChange < NoteOff < NoteOn + originalIndex tie-breaker',
      () {
        // Construct >40 repeated notes so unstable quicksort would trigger if not strictly ordered,
        // and place notes in reverse chronological order inside measure.notes to verify stability.
        final notes = <HierarchicalNote>[];
        for (int i = 23; i >= 0; i--) {
          notes.add(
            HierarchicalNote.note(
              startTick: i * 160,
              durationTicks: 160,
              noteName: 'Do4',
              velocity: 90,
            ),
          );
        }

        final score = HierarchicalScore(
          title: 'Stable Ordering Stress',
          baseBpm: 120,
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: notes,
            ),
          ],
        );

        final bytes1 = exporter.exportScore(
          score: score,
          programNumber: 40,
          format: 0,
        );
        final bytes2 = exporter.exportScore(
          score: score,
          programNumber: 40,
          format: 0,
        );
        expect(bytes1, equals(bytes2));

        final smf = _parseSmf(bytes1);
        expect(smf.tracks.length, equals(1));
        final track = smf.tracks.first;

        // Tick 0: all Meta events strictly before ProgramChange, and ProgramChange strictly before NoteOn
        final tick0Events = track.where((e) => e.tick == 0).toList();
        expect(tick0Events, isNotEmpty);

        int lastMetaIdx = -1;
        int firstPcIdx = -1;
        int firstNoteOnIdx = -1;
        for (int i = 0; i < tick0Events.length; i++) {
          final ev = tick0Events[i];
          if (ev.kind == _EventKind.meta) lastMetaIdx = i;
          if (ev.kind == _EventKind.programChange && firstPcIdx == -1) {
            firstPcIdx = i;
          }
          if (ev.kind == _EventKind.noteOn && firstNoteOnIdx == -1) {
            firstNoteOnIdx = i;
          }
        }
        expect(lastMetaIdx, greaterThanOrEqualTo(0));
        expect(firstPcIdx, greaterThan(lastMetaIdx));
        expect(firstNoteOnIdx, greaterThan(firstPcIdx));

        // At every boundary tick where NoteOff and NoteOn coincide on same pitch/channel,
        // NoteOff MUST strictly precede NoteOn.
        for (int i = 1; i < 24; i++) {
          final boundaryTick = i * 160;
          final boundaryEvents = track
              .where((e) => e.tick == boundaryTick)
              .toList();
          final offIdx = boundaryEvents.indexWhere(
            (e) => e.kind == _EventKind.noteOff && e.pitch == 60,
          );
          final onIdx = boundaryEvents.indexWhere(
            (e) => e.kind == _EventKind.noteOn && e.pitch == 60,
          );
          expect(offIdx, greaterThanOrEqualTo(0));
          expect(onIdx, greaterThan(offIdx));
        }

        // Also check SMF Format 1 subtrack ordering (Meta TrackName < ProgramChange < NoteOn)
        final multiScore = HierarchicalScore(
          title: 'Format 1 Order',
          baseBpm: 120,
          staffCount: 2,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  staff: 1,
                  voice: 1,
                ),
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do3',
                  staff: 2,
                  voice: 1,
                ),
              ],
            ),
          ],
        );
        final smf1 = _parseSmf(exporter.exportScore(score: multiScore));
        expect(smf1.format, equals(1));
        for (int t = 1; t < smf1.tracks.length; t++) {
          final t0 = smf1.tracks[t].where((e) => e.tick == 0).toList();
          final metaPos = t0.lastIndexWhere((e) => e.kind == _EventKind.meta);
          final pcPos = t0.indexWhere(
            (e) => e.kind == _EventKind.programChange,
          );
          final onPos = t0.indexWhere((e) => e.kind == _EventKind.noteOn);
          expect(pcPos, greaterThan(metaPos));
          expect(onPos, greaterThan(pcPos));
        }
      },
    );

    test(
      '2. Fuses intra-measure, inter-measure, and chained ties (tieStart/tieStop) without re-articulation',
      () {
        // Measure 0 (4/4): C4 (0..4) tied to C4 (4..8), then F4 (8..16) tied across barline
        // Measure 1 (4/4): F4 (0..4) tied to F4 (4..8) -> 3-note chain across barline, then F4 untied (8..12)
        final score = HierarchicalScore(
          title: 'Ties Fusion Test',
          baseBpm: 100,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  tieStart: true,
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Do4',
                  tieStop: true,
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 8,
                  noteName: 'Fa4',
                  isTied: true,
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Fa4',
                  tieStart: true,
                  tieStop: true,
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Fa4',
                  tieStop: true,
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
                HierarchicalNote.rest(startTick: 12, durationTicks: 4),
              ],
            ),
          ],
        );

        final smf = _parseSmf(exporter.exportScore(score: score));
        final notePairs = smf.notePairs;

        // Expected exactly 3 sounding notes:
        // 1) Do4 (60): 0 .. 960 (8 legacy ticks * 120)
        // 2) Fa4 (65): 960 .. 2880 (16 legacy ticks * 120)
        // 3) Fa4 (65): 2880 .. 3360 (4 legacy ticks * 120)
        expect(notePairs.length, equals(3));

        expect(notePairs[0].pitch, equals(60));
        expect(notePairs[0].startTick, equals(0));
        expect(notePairs[0].endTick, equals(960));

        expect(notePairs[1].pitch, equals(65));
        expect(notePairs[1].startTick, equals(960));
        expect(notePairs[1].endTick, equals(2880));

        expect(notePairs[2].pitch, equals(65));
        expect(notePairs[2].startTick, equals(2880));
        expect(notePairs[2].endTick, equals(3360));
      },
    );

    test(
      '3. Throws explicit FormatException/ArgumentError on invalid note names instead of silent C4 fallback',
      () {
        for (final invalid in [
          'XYZ',
          'Q4',
          'C###4',
          'C10',
          'Mi bemol 4',
          '   ',
        ]) {
          expect(
            () => CanonicalMidiExporter.noteNameToMidiPitch(invalid),
            throwsA(anyOf(isA<FormatException>(), isA<ArgumentError>())),
            reason: 'Expected explicit error for "$invalid"',
          );

          final invalidScore = HierarchicalScore(
            title: 'Invalid Note',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: [
                  HierarchicalNote.note(
                    startTick: 0,
                    durationTicks: 4,
                    noteName: invalid,
                  ),
                ],
              ),
            ],
          );

          expect(
            () => exporter.exportScore(score: invalidScore),
            throwsA(anyOf(isA<FormatException>(), isA<ArgumentError>())),
            reason: 'exportScore must reject "$invalid" explicitly',
          );
        }
      },
    );

    test(
      '4. Preserves per-note dynamic velocity from explicit velocity and dynamic markings',
      () {
        final score = HierarchicalScore(
          title: 'Dynamic Velocity Test',
          baseBpm: 100,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  velocity: 36,
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Re4',
                  dynamicMarking: 'pp',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Mi4',
                  dynamicMarking: 'mf',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Fa4',
                  dynamicMarking: 'ff',
                ),
              ],
            ),
          ],
        );

        final smf = _parseSmf(exporter.exportScore(score: score));
        final velocities = smf.notePairs.map((n) => n.velocity).toList();
        expect(velocities, equals([36, 32, 80, 112]));
      },
    );

    test(
      '5. Emits real major/minor mode in Meta 0x59 (Key Signature) from MeasureEntity and KeyMap',
      () {
        // Test A: MeasureEntity with C minor (-3 fifths, KeyMode.minor)
        final minorMeasureScore = HierarchicalScore(
          title: 'C Minor Study',
          baseBpm: 90,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              keySignatureFifths: -3,
              keyMode: theory.KeyMode.minor,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 16,
                  noteName: 'Do4',
                ),
              ],
            ),
          ],
        );

        final smfA = _parseSmf(exporter.exportScore(score: minorMeasureScore));
        expect(smfA.keySignatures, equals([(tick: 0, fifths: -3, mode: 1)]));

        // Test B: KeyMap switching from D major (+2, 0) to B minor (+2, 1) at measure 1
        final keyMapScore = HierarchicalScore(
          title: 'Major to Relative Minor',
          baseBpm: 120,
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          keyMap: theory.KeyMap.fromChanges([
            theory.KeyChange(tick: 0, fifths: 2, mode: theory.KeyMode.major),
            theory.KeyChange(tick: 3840, fifths: 2, mode: theory.KeyMode.minor),
          ]),
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              keySignatureFifths: 2,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 3840,
                  noteName: 'Re4',
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              keySignatureFifths: 2,
              keyMode: theory.KeyMode.minor,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 3840,
                  noteName: 'Si3',
                ),
              ],
            ),
          ],
        );

        final smfB = _parseSmf(exporter.exportScore(score: keyMapScore));
        expect(
          smfB.keySignatures,
          equals([
            (tick: 0, fifths: 2, mode: 0),
            (tick: 3840, fifths: 2, mode: 1),
          ]),
        );
      },
    );

    test(
      '6. Aligns End-Of-Track (FF 2F 00) to exact end of final measure even with trailing rests',
      () {
        // 2 measures of 4/4 at 480 PPQ -> total length = 3840 ticks.
        // Only note ends at tick 480 (1st beat of measure 0); rest of bar 0 and all of bar 1 are rests.
        final score = HierarchicalScore(
          title: 'Trailing Rests EOT Alignment',
          baseBpm: 120,
          staffCount: 2,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  staff: 1,
                  voice: 1,
                ),
                HierarchicalNote.rest(
                  startTick: 4,
                  durationTicks: 12,
                  staff: 1,
                  voice: 1,
                ),
                HierarchicalNote.rest(
                  startTick: 0,
                  durationTicks: 16,
                  staff: 2,
                  voice: 1,
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.rest(
                  startTick: 0,
                  durationTicks: 16,
                  staff: 1,
                  voice: 1,
                ),
                HierarchicalNote.rest(
                  startTick: 0,
                  durationTicks: 16,
                  staff: 2,
                  voice: 1,
                ),
              ],
            ),
          ],
        );

        // Format 0
        final smf0 = _parseSmf(exporter.exportScore(score: score, format: 0));
        expect(smf0.eotTicks, equals([3840]));

        // Format 1: conductor track AND every note track end at exact 3840
        final smf1 = _parseSmf(exporter.exportScore(score: score, format: 1));
        expect(smf1.eotTicks.length, greaterThanOrEqualTo(2));
        for (final eotTick in smf1.eotTicks) {
          expect(eotTick, equals(3840));
        }
      },
    );

    test(
      '7. Exports complete TempoMap (FF 51 03) even when bpm is omitted, including linear ramps',
      () {
        final tempoMap = theory.TempoMap.fromEvents([
          theory.TempoEvent(tick: 0, bpm: 120.0),
          theory.TempoEvent(tick: 3840, bpm: 60.0),
          theory.TempoEvent(tick: 7680, bpm: 96.0),
        ]);

        final score = HierarchicalScore(
          title: 'Multi-Tempo Study',
          baseBpm: 120,
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          tempoMap: tempoMap,
          measures: [
            for (int m = 0; m < 3; m++)
              MeasureEntity(
                index: m,
                timeSignature: TimeSignature.commonTime44,
                ticksPerQuarter: theory.ppq,
                notes: [
                  HierarchicalNote.note(
                    startTick: 0,
                    durationTicks: 3840,
                    noteName: 'Do4',
                  ),
                ],
              ),
          ],
        );

        // Call exportScore WITHOUT specifying bpm explicitly
        final smf = _parseSmf(exporter.exportScore(score: score));
        expect(
          smf.tempos,
          equals([
            (tick: 0, usPerQuarter: 500000, bpm: 120),
            (tick: 3840, usPerQuarter: 1000000, bpm: 60),
            (tick: 7680, usPerQuarter: 625000, bpm: 96),
          ]),
        );

        // Linear ramp (accelerando 60 -> 120 over 1 bar) emits progressive tempo steps
        final rampScore = HierarchicalScore(
          title: 'Accelerando Ramp',
          baseBpm: 60,
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          tempoMap: theory.TempoMap.fromEvents([
            theory.TempoEvent(
              tick: 0,
              bpm: 60.0,
              curve: theory.TempoCurveType.linear,
            ),
            theory.TempoEvent(tick: 3840, bpm: 120.0),
          ]),
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 3840,
                  noteName: 'La4',
                ),
              ],
            ),
          ],
        );

        final rampSmf = _parseSmf(exporter.exportScore(score: rampScore));
        expect(rampSmf.tempos.length, greaterThan(2));
        expect(rampSmf.tempos.first.bpm, equals(60));
        expect(rampSmf.tempos.last.bpm, equals(120));
        for (int i = 1; i < rampSmf.tempos.length; i++) {
          expect(
            rampSmf.tempos[i].usPerQuarter,
            lessThan(rampSmf.tempos[i - 1].usPerQuarter),
          );
        }
      },
    );

    test(
      '8. Exports FullSongScore with ExpressiveNote ties, dynamics, keyMap, tempoMap and EOT alignment',
      () {
        final fullSong = theory.FullSongScore(
          metadata: const theory.SongMetadata(
            title: 'Full Song Export',
            initialTempo: 110.0,
          ),
          parts: [
            theory.Part(
              id: 'piano',
              instrumentId: 'acoustic_grand_piano',
              gmProgram: 0,
              bank: 0,
              channel: 0,
              staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
              transposition: theory.Interval.unison,
              range: theory.Range(
                minPitch: theory.SpelledPitch.parse('A0'),
                maxPitch: theory.SpelledPitch.parse('C8'),
              ),
            ),
          ],
          measures: [
            theory.TheoryMeasure(
              measureNumber: 1,
              timeSignature: const theory.TimeSignature(4, 4),
              voices: {
                1: [
                  theory.ExpressiveNote(
                    pitch: theory.SpelledPitch.parse('E4'),
                    duration: theory.MusicalDuration.half,
                    tie: const theory.NoteTie(start: true),
                    velocity: 45,
                  ),
                  theory.ExpressiveNote(
                    pitch: theory.SpelledPitch.parse('E4'),
                    duration: theory.MusicalDuration.quarter,
                    tie: const theory.NoteTie(stop: true),
                    velocity: 45,
                  ),
                  theory.ExpressiveNote(
                    pitch: null,
                    duration: theory.MusicalDuration.quarter,
                  ),
                ],
              },
            ),
          ],
          form: const theory.SongForm(sections: []),
          chordTrack: const theory.ChordTrack(entries: {}),
        );

        final bytes = exporter.exportFullSong(
          score: fullSong,
          keyMap: theory.KeyMap.constant(
            fifths: -1,
            mode: theory.KeyMode.minor,
          ),
          tempoMap: theory.TempoMap.fromEvents([
            theory.TempoEvent(tick: 0, bpm: 110.0),
            theory.TempoEvent(tick: 1920, bpm: 140.0),
          ]),
        );

        final smf = _parseSmf(bytes);
        expect(smf.ppqn, equals(theory.ppq));
        expect(smf.keySignatures, equals([(tick: 0, fifths: -1, mode: 1)]));
        expect(smf.tempos.map((t) => t.bpm).toList(), equals([110, 140]));
        expect(smf.notePairs.length, equals(1));
        expect(smf.notePairs.first.pitch, equals(64));
        expect(smf.notePairs.first.velocity, equals(45));
        expect(smf.notePairs.first.startTick, equals(0));
        expect(smf.notePairs.first.endTick, equals(2880));
        expect(smf.eotTicks.every((t) => t == 3840), isTrue);
      },
    );
  });
}

// ---------------------------------------------------------------------------
// Minimal Strict SMF Binary Inspector for Test Verification
// ---------------------------------------------------------------------------

enum _EventKind { meta, programChange, noteOff, noteOn, endOfTrack }

class _ParsedSmfEvent {
  final int tick;
  final _EventKind kind;
  final int? pitch;
  final int? velocity;
  final int? channel;

  const _ParsedSmfEvent({
    required this.tick,
    required this.kind,
    this.pitch,
    this.velocity,
    this.channel,
  });
}

class _ParsedNotePair {
  final int channel;
  final int pitch;
  final int velocity;
  final int startTick;
  final int endTick;

  const _ParsedNotePair({
    required this.channel,
    required this.pitch,
    required this.velocity,
    required this.startTick,
    required this.endTick,
  });
}

class _ParsedSmf {
  final int format;
  final int ppqn;
  final List<List<_ParsedSmfEvent>> tracks;
  final List<_ParsedNotePair> notePairs;
  final List<({int tick, int usPerQuarter, int bpm})> tempos;
  final List<({int tick, int fifths, int mode})> keySignatures;
  final List<int> eotTicks;

  const _ParsedSmf({
    required this.format,
    required this.ppqn,
    required this.tracks,
    required this.notePairs,
    required this.tempos,
    required this.keySignatures,
    required this.eotTicks,
  });
}

_ParsedSmf _parseSmf(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  expect(String.fromCharCodes(bytes.sublist(0, 4)), equals('MThd'));
  final headerLen = bd.getUint32(4);
  final format = bd.getUint16(8);
  final numTracks = bd.getUint16(10);
  final ppqn = bd.getUint16(12);

  int offset = 8 + headerLen;
  final tracks = <List<_ParsedSmfEvent>>[];
  final notePairs = <_ParsedNotePair>[];
  final tempos = <({int tick, int usPerQuarter, int bpm})>[];
  final keySignatures = <({int tick, int fifths, int mode})>[];
  final eotTicks = <int>[];

  for (int t = 0; t < numTracks && offset + 8 <= bytes.length; t++) {
    expect(
      String.fromCharCodes(bytes.sublist(offset, offset + 4)),
      equals('MTrk'),
    );
    final trackLen = bd.getUint32(offset + 4);
    offset += 8;
    final trackEnd = (offset + trackLen).clamp(0, bytes.length);

    int cursor = offset;
    int absTick = 0;
    int runningStatus = 0;
    final trackEvents = <_ParsedSmfEvent>[];
    final active = <(int ch, int pitch), (int tick, int vel)>{};

    while (cursor < trackEnd) {
      int delta = 0;
      for (int i = 0; i < 4 && cursor < trackEnd; i++) {
        final b = bytes[cursor++];
        delta = (delta << 7) | (b & 0x7F);
        if ((b & 0x80) == 0) break;
      }
      absTick += delta;
      if (cursor >= trackEnd) break;

      int status = bytes[cursor];
      if (status < 0x80) {
        status = runningStatus;
      } else {
        cursor++;
        runningStatus = status >= 0xF0 ? 0 : status;
      }

      if (status == 0xFF) {
        final metaType = bytes[cursor++];
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        final dataEnd = (cursor + len).clamp(0, trackEnd);
        if (metaType == 0x2F) {
          eotTicks.add(absTick);
          trackEvents.add(
            _ParsedSmfEvent(tick: absTick, kind: _EventKind.endOfTrack),
          );
        } else {
          if (metaType == 0x51 && dataEnd - cursor >= 3) {
            final us =
                (bytes[cursor] << 16) |
                (bytes[cursor + 1] << 8) |
                bytes[cursor + 2];
            tempos.add((
              tick: absTick,
              usPerQuarter: us,
              bpm: (60000000.0 / us).round(),
            ));
          } else if (metaType == 0x59 && dataEnd - cursor >= 2) {
            final rawSf = bytes[cursor];
            final fifths = rawSf >= 128 ? rawSf - 256 : rawSf;
            final mode = bytes[cursor + 1];
            keySignatures.add((tick: absTick, fifths: fifths, mode: mode));
          }
          trackEvents.add(
            _ParsedSmfEvent(tick: absTick, kind: _EventKind.meta),
          );
        }
        cursor = dataEnd;
      } else if (status == 0xF0 || status == 0xF7) {
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        cursor = (cursor + len).clamp(0, trackEnd);
      } else {
        final type = status & 0xF0;
        final ch = status & 0x0F;
        if (type == 0xC0 || type == 0xD0) {
          if (cursor < trackEnd) cursor++;
          if (type == 0xC0) {
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.programChange,
                channel: ch,
              ),
            );
          }
        } else if (type == 0x90 || type == 0x80) {
          final pitch = bytes[cursor++];
          final vel = bytes[cursor++];
          if (type == 0x90 && vel > 0) {
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.noteOn,
                pitch: pitch,
                velocity: vel,
                channel: ch,
              ),
            );
            active[(ch, pitch)] = (absTick, vel);
          } else {
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.noteOff,
                pitch: pitch,
                velocity: vel,
                channel: ch,
              ),
            );
            final started = active.remove((ch, pitch));
            if (started != null) {
              notePairs.add(
                _ParsedNotePair(
                  channel: ch,
                  pitch: pitch,
                  velocity: started.$2,
                  startTick: started.$1,
                  endTick: absTick,
                ),
              );
            }
          }
        } else {
          if (cursor + 1 < trackEnd) cursor += 2;
        }
      }
    }

    tracks.add(trackEvents);
    offset = trackEnd;
  }

  return _ParsedSmf(
    format: format,
    ppqn: ppqn,
    tracks: tracks,
    notePairs: notePairs,
    tempos: tempos,
    keySignatures: keySignatures,
    eotTicks: eotTicks,
  );
}
