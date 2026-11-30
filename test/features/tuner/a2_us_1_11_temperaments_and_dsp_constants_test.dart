import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:tunner/features/tuner/domain/temperament_engine.dart';
import 'package:tunner/features/tuner/domain/signal_conditioning_filter.dart';
import 'package:tunner/features/tuner/domain/offline_pitch_contour_analyzer.dart';

void main() {
  group('A2-US-1.11: Temperaments and DSP Constants Verification', () {
    test('Werckmeister III canonical cents offsets and B note correction', () {
      final w3 = TemperamentEngine.werckmeisterIII;
      expect(w3.id, equals('werckmeister_iii'));
      // Verify B (index 11) is -7.82 cents
      expect(w3.centsOffsets[11], closeTo(-7.82, 0.001));
      // Verify other chromatic offsets
      expect(w3.centsOffsets[0], equals(0.0));
      expect(w3.centsOffsets[2], closeTo(-7.82, 0.001));
    });

    test('Werckmeister IV primary source reference and offsets', () {
      final w4 = TemperamentEngine.werckmeisterIV;
      expect(w4.id, equals('werckmeister_iv'));
      expect(w4.description, contains('Musicalische Temperatur'));
      expect(w4.centsOffsets.length, equals(12));
    });

    test('Default anchorA4 and concert pitch reference A4 = 440.0 Hz (ISO 16)', () {
      const engine = TemperamentEngine();
      final freqEqual = engine.getTargetFrequency(
        midiNumber: 69,
        temperament: TemperamentEngine.equalTemperament,
        a4Ref: 440.0,
      );
      expect(freqEqual, equals(440.0));

      final freqW3 = engine.getTargetFrequency(
        midiNumber: 69,
        temperament: TemperamentEngine.werckmeisterIII,
        a4Ref: 440.0,
        anchorA4: true,
      );
      expect(freqW3, equals(440.0));
    });

    test('Dynamic DC blocker pole R calculation for various sample rates', () {
      // R = 1 - (2 * pi * fc / fs), fc = 15 Hz
      final r441 = SignalConditioningFilter.computeDynamicPole(44100.0, cutoffHz: 15.0);
      expect(r441, closeTo(1.0 - (2.0 * 3.141592653589793 * 15.0 / 44100.0), 1e-5));

      final r480 = SignalConditioningFilter.computeDynamicPole(48000.0, cutoffHz: 15.0);
      expect(r480, closeTo(1.0 - (2.0 * 3.141592653589793 * 15.0 / 48000.0), 1e-5));

      final r960 = SignalConditioningFilter.computeDynamicPole(96000.0, cutoffHz: 15.0);
      expect(r960, closeTo(1.0 - (2.0 * 3.141592653589793 * 15.0 / 96000.0), 1e-5));
    });

    test('Offline pitch contour analyzer window center timestamp calculation', () {
      // Verify that analysis timestamp uses window center: t_center = t_start + N / (2 * fs)
      const sampleRate = 44100;
      const windowSize = 4096;
      const hopSize = 1024;

      // Dummy samples (silence or sine)
      final samples = Float64List(16384);
      const analyzer = OfflinePitchContourAnalyzer();
      final result = analyzer.analyzeSamples(
        samples,
        sampleRate: sampleRate,
        windowSize: windowSize,
        hopSize: hopSize,
      );

      expect(result.samples, isNotEmpty);
      // For offset = 0, expected timeMs = round((0 + 4096 / 2) / 44100 * 1000)
      const expectedTimeSeconds = (0 + windowSize / 2.0) / sampleRate;
      final expectedTimeMs = (expectedTimeSeconds * 1000.0).round();
      expect(result.samples.first.timeMs, equals(expectedTimeMs));
    });
  });
}
