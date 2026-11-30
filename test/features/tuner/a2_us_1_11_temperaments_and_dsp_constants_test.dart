import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/offline_pitch_contour_analyzer.dart';
import 'package:tunner/features/tuner/domain/signal_conditioning_filter.dart';
import 'package:tunner/features/tuner/domain/temperament_engine.dart';

void main() {
  group('A2-US-1.11: Temperaments and DSP Constants Verification', () {
    test('DSP-26: Werckmeister III canonical cents offsets (B = -7.82 c)', () {
      final w3 = TemperamentEngine.werckmeisterIII;
      expect(w3.id, equals('werckmeister_iii'));
      expect(w3.description, contains('Musicalische Temperatur'));
      expect(w3.centsOffsets[0], equals(0.0));
      expect(w3.centsOffsets[2], closeTo(-7.82, 0.01));
      expect(w3.centsOffsets[11], closeTo(-7.82, 0.01));
    });

    test(
      'DSP-27: Werckmeister IV (1691) matches primary source 1/3-comma fifths without Septenarius (VI) mixup',
      () {
        final w4 = TemperamentEngine.werckmeisterIV;
        expect(w4.id, equals('werckmeister_iv'));
        expect(w4.description, contains('Musicalische Temperatur'));
        expect(w4.centsOffsets.length, equals(12));

        // C-G (-1/3 P): 701.955 - 7.82 = 694.135 -> G = -5.87 c
        expect(w4.centsOffsets[7], closeTo(-5.87, 0.02));
        // F#-C# (-1/3 P) and C#-G# pure: F# = -1.96 c, C# = -7.82 c, G# = -7.82 c
        expect(w4.centsOffsets[6], closeTo(-1.96, 0.02));
        expect(w4.centsOffsets[1], closeTo(-7.82, 0.02));
        expect(w4.centsOffsets[8], closeTo(-7.82, 0.02));
        // Bb-F (-1/3 P) with widened Eb-Bb (+1/3 P): Bb = +3.91 c, F = +5.87 c
        expect(w4.centsOffsets[10], closeTo(3.91, 0.02));
        expect(w4.centsOffsets[5], closeTo(5.87, 0.02));
        // D-A (-1/3 P): D = -3.91 c, A = -11.73 c
        expect(w4.centsOffsets[2], closeTo(-3.91, 0.02));
        expect(w4.centsOffsets[9], closeTo(-11.73, 0.02));
      },
    );

    test(
      'DSP-28: Single explicit defaultAnchorA4 eliminates 11.73c drift between live engine and OfflinePitchContourAnalyzer',
      () {
        const engine = TemperamentEngine();
        const analyzer = OfflinePitchContourAnalyzer();
        final w3 = TemperamentEngine.werckmeisterIII;

        // Synthesize pure 440.0 Hz sine wave (A4 = MIDI 69)
        const sampleRate = 44100;
        final samples = Float64List(8192);
        for (int i = 0; i < samples.length; i++) {
          samples[i] = 0.8 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate);
        }

        // Live target frequency using default anchorA4:
        final liveTargetHz = engine.getTargetFrequency(
          midiNumber: 69,
          temperament: w3,
          a4Ref: 440.0,
        );
        final liveCents = engine.calculateCentsDeviation(
          detectedFrequency: 440.0,
          targetFrequency: liveTargetHz,
        );

        // Offline contour using default anchorA4:
        final offlineResult = analyzer.analyzeSamples(
          samples,
          sampleRate: sampleRate,
          temperament: w3,
          a4Ref: 440.0,
        );
        expect(offlineResult.voicedFrameCount, greaterThan(0));
        final offlineCents = offlineResult.samples.first.centsDeviation;

        // Both use TemperamentEngine.defaultAnchorA4 (false -> +11.73 c on 440 Hz in W3)
        expect(liveCents, closeTo(11.73, 0.05));
        expect(offlineCents, closeTo(liveCents, 0.25));
      },
    );

    test(
      'DSP-30: Dynamic DC blocker pole R = 1 - 2*pi*fc/fs scales with sampleRate',
      () {
        for (final fs in const <double>[44100.0, 48000.0, 96000.0]) {
          final r = SignalConditioningFilter.computeDynamicPole(
            fs,
            cutoffHz: 15.0,
          );
          expect(r, closeTo(1.0 - (2.0 * math.pi * 15.0 / fs), 1e-9));
        }

        // Impulse response decay depends on sampleRate via dynamic pole
        final impulse = Float64List(64)..[0] = 1.0;
        final out44 = SignalConditioningFilter().conditionSamples(
          impulse,
          sampleRate: 44100.0,
        );
        final out96 = SignalConditioningFilter().conditionSamples(
          impulse,
          sampleRate: 96000.0,
        );
        expect((out96[10] - out44[10]).abs(), greaterThan(1e-3));
      },
    );

    test(
      'DSP-33: OfflinePitchContourAnalyzer stamps samples at window center (offset + N/2)/fs',
      () {
        const sampleRate = 44100;
        const windowSize = 4096;
        const hopSize = 1024;

        final samples = Float64List(8192);
        const analyzer = OfflinePitchContourAnalyzer();
        final result = analyzer.analyzeSamples(
          samples,
          sampleRate: sampleRate,
          windowSize: windowSize,
          hopSize: hopSize,
        );

        expect(result.samples.length, greaterThanOrEqualTo(2));
        final expectedFirstMs = (((0 + windowSize / 2.0) / sampleRate) * 1000.0)
            .round();
        final expectedSecondMs =
            (((hopSize + windowSize / 2.0) / sampleRate) * 1000.0).round();
        expect(result.samples[0].timeMs, equals(expectedFirstMs));
        expect(result.samples[1].timeMs, equals(expectedSecondMs));
      },
    );
  });
}
