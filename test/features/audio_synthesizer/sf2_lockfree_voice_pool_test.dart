import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_voice_pool_ffi.dart';

const _sf2Path = 'assets/soundfonts/TimGM6mb.sf2';

void main() {
  group('SF2 C11 Lock-Free Polyphonic Voice Pool', () {
    test(
      'prioritizes released voices before active voices and never drops dense chords',
      () {
        final pool = TinySoundFontVoicePoolFfi.fromFile(
          _sf2Path,
          sampleRate: 48000,
          maxVoices: 8,
        );
        addTearDown(pool.dispose);

        expect(pool.maxVoices, 8);

        for (int key = 48; key < 54; key++) {
          expect(pool.noteOn(midiKey: key, velocity: 0.8), 0);
        }
        pool.renderPlanar(128);

        for (int key = 48; key < 51; key++) {
          expect(pool.noteOff(midiKey: key), 0);
        }
        pool.renderPlanar(128);

        for (int key = 60; key < 66; key++) {
          expect(pool.noteOn(midiKey: key, velocity: 0.85), 0);
        }
        pool.renderPlanar(128);

        final stats = pool.readStats();
        expect(stats.maxVoices, 8);
        expect(stats.activeVoices, lessThanOrEqualTo(8));
        expect(stats.peakActiveVoices, lessThanOrEqualTo(8));
        expect(stats.totalNotesTriggered, 12);
        expect(stats.stolenVoices, greaterThan(0));
        expect(stats.stolenReleasedVoices, greaterThan(0));
        expect(pool.stolenVoiceCount, stats.stolenVoices);

        pool.resetStats();
        expect(pool.stolenVoiceCount, 0);
      },
    );

    test(
      'TinySoundFontFfi renders dense chords and rapid passages without NaN or silence',
      () {
        final synth = TinySoundFontFfi.fromFile(
          _sf2Path,
          sampleRate: 48000,
          maxVoices: 12,
        );
        addTearDown(synth.dispose);

        for (int i = 0; i < 24; i++) {
          synth.noteOn(
            bank: 0,
            preset: 0,
            midiKey: 48 + (i % 24),
            velocity: 0.85,
          );
        }
        expect(synth.activeVoiceCount, lessThanOrEqualTo(12));
        expect(synth.activeVoiceCount, greaterThan(0));

        final buffer = synth.renderPlanar(1024);
        double peak = 0.0;
        for (int i = 0; i < buffer.left.length; i++) {
          expect(buffer.left[i].isFinite, isTrue);
          expect(buffer.right[i].isFinite, isTrue);
          peak = math.max(
            peak,
            math.max(buffer.left[i].abs(), buffer.right[i].abs()),
          );
        }
        expect(peak, greaterThan(1e-4));
      },
    );
  });
}
