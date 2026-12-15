import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';

theory.Part part(String id, int channel, int program) => theory.Part(
  id: id,
  instrumentId: id,
  gmProgram: program,
  bank: 0,
  channel: channel,
  staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
  transposition: theory.Interval.unison,
  range: theory.Range(
    minPitch: theory.SpelledPitch.parse('A0'),
    maxPitch: theory.SpelledPitch.parse('C8'),
  ),
);

List<Uint8List> tracks(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final count = data.getUint16(10);
  var offset = 14;
  final result = <Uint8List>[];
  for (var i = 0; i < count; i++) {
    expect(String.fromCharCodes(bytes.sublist(offset, offset + 4)), 'MTrk');
    final size = data.getUint32(offset + 4);
    result.add(Uint8List.sublistView(bytes, offset + 8, offset + 8 + size));
    offset += 8 + size;
  }
  expect(offset, bytes.length);
  return result;
}

void main() {
  const exporter = CanonicalMidiExporter();
  theory.FullSongScore song(List<theory.Part> parts) => theory.FullSongScore(
    metadata: const theory.SongMetadata(title: '', initialTempo: 0),
    parts: parts,
    measures: [
      theory.TheoryMeasure(
        measureNumber: 1,
        timeSignature: const theory.TimeSignature(4, 4),
        voices: {
          1: [
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('C4'),
              duration: theory.MusicalDuration.quarter,
              velocity: 90,
            ),
          ],
        },
      ),
    ],
    form: const theory.SongForm(sections: []),
    chordTrack: theory.ChordTrack(entries: {}),
  );

  test(
    'exports separate metadata and instrument tracks for multiple parts',
    () {
      final bytes = exporter.exportFullSong(
        score: song([part('Piano', 0, 0), part('Violin', 1, 40)]),
        format: 1,
      );
      expect(bytes[9], 1);
      final data = tracks(bytes);
      expect(data, hasLength(3));
      expect(data[1], containsAllInOrder([0xC0, 0]));
      expect(data[2], containsAllInOrder([0xC1, 40]));
      expect(data[1], contains(0x90));
      for (final track in data) {
        expect(track.sublist(track.length - 3), [0xFF, 0x2F, 0]);
      }
    },
  );

  test('empty part list uses a default instrument and tempo', () {
    final bytes = exporter.exportFullSong(score: song([]), format: 1);
    final data = tracks(bytes);
    expect(data, hasLength(2));
    expect(data[1], containsAllInOrder([0xC0, 0]));
    expect(data[1], contains(0x90));
  });
}
