import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/midi_smf_renderer.dart';

Uint8List smf(List<int> track) => Uint8List.fromList([
  0x4d,
  0x54,
  0x68,
  0x64,
  0,
  0,
  0,
  6,
  0,
  0,
  0,
  1,
  1,
  0xe0,
  0x4d,
  0x54,
  0x72,
  0x6b,
  (track.length >> 24) & 255,
  (track.length >> 16) & 255,
  (track.length >> 8) & 255,
  track.length & 255,
  ...track,
]);

void main() {
  test('tempo changes, bank, pan and running status survive extraction', () {
    final bytes = smf([
      0, 0xff, 0x51, 3, 0x07, 0xa1, 0x20, // 120 BPM
      0, 0xb0, 0, 4, 0, 10, 32, // Bank 4, left pan, running status
      0, 0xc0, 12, 0, 0x90, 60, 100,
      0x83, 0x60, 0xff, 0x51, 3, 0x0f, 0x42, 0x40, // 60 BPM at beat 2
      0x83, 0x60, 0x80, 60, 0,
      0, 0xff, 0x2f, 0,
    ]);
    final result = MidiSmfRenderer.extractMidiEvents(bytes);
    expect(result.events, hasLength(1));
    final note = result.events.single;
    expect(note.midiPitch, 60);
    expect(note.patch, 12);
    expect(note.bank, 4);
    expect(note.pan, -0.5);
    expect(note.durationSeconds, closeTo(1.5, 0.0001));
    expect(result.durationSeconds, closeTo(1.5, 0.0001));
  });

  test('percussion, repeated notes, all notes off and hanging notes close', () {
    final result = MidiSmfRenderer.extractMidiEvents(
      smf([
        0,
        0x99,
        36,
        90,
        0x83,
        0x60,
        36,
        80,
        0x83,
        0x60,
        0xb9,
        123,
        0,
        0,
        0x90,
        64,
        100,
        0,
        0xff,
        0x2f,
        0,
      ]),
    );
    expect(result.events, hasLength(3));
    expect(result.events.first.bank, 128);
    expect(result.events[1].bank, 128);
    expect(result.events.last.midiPitch, 64);
    expect(result.events.last.durationSeconds, greaterThan(0));
  });

  test('invalid and truncated data produce safe silent renders', () {
    const renderer = MidiSmfRenderer();
    expect(MidiSmfRenderer.isSmfMidiBytes(null), isFalse);
    expect(MidiSmfRenderer.extractMidiEvents(Uint8List(2)).events, isEmpty);
    final stereo = renderer.renderMidiToStereo(
      midiBytes: Uint8List(0),
      sampleRate: 8000,
    );
    expect(stereo.left, everyElement(0));
    expect(stereo.right, everyElement(0));
    final truncated = smf([0, 0x90, 60]);
    expect(MidiSmfRenderer.extractMidiEvents(truncated).events, isEmpty);
    final sysex = smf([0, 0xf0, 2, 1, 0xf7, 0, 0xff, 0x2f, 0]);
    expect(
      MidiSmfRenderer.extractMidiEvents(sysex, fallbackBpm: double.nan).events,
      isEmpty,
    );
  });
}
