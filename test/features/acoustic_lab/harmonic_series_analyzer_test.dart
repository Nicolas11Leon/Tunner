import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/acoustic_lab/domain/harmonic_series_analyzer.dart';

void main() {
  test('Partial ratios use H1 even when H2 is louder', () {
    const h1 = HarmonicBarEntity(
      harmonicNumber: 1,
      frequencyHz: 440,
      relativeAmplitude: 0.5,
      dbLevel: -6,
      intervalLabel: 'H1',
    );
    const h2 = HarmonicBarEntity(
      harmonicNumber: 2,
      frequencyHz: 880,
      relativeAmplitude: 1,
      dbLevel: 0,
      intervalLabel: 'H2',
    );
    const result = TimbreAnalysisResult(
      fundamentalHz: 440,
      harmonics: [h1, h2],
      spectralCentroidHz: 0,
      totalHarmonicDistortionPercent: 0,
      timbreClassification: '',
    );
    expect(result.ratioToFundamental(h1), 1);
    expect(result.ratioToFundamental(h2), 2);
    expect(TimbreAnalysisResult.empty.ratioToFundamental(h2), isNull);
  });

  group('HarmonicSeriesAnalyzer Tests', () {
    const analyzer = HarmonicSeriesAnalyzer(maxHarmonics: 8);

    test(
      'Returns empty result when fundamental is non-positive or sub-acoustic or no samples',
      () {
        final res0 = analyzer.analyze(fundamentalHz: 0.0);
        expect(res0.harmonics, isEmpty);
        expect(res0.spectralCentroidHz, equals(0.0));

        final resSub = analyzer.analyze(fundamentalHz: 15.0);
        expect(resSub.harmonics, isEmpty);

        final resNoSamples = analyzer.analyze(fundamentalHz: 440.0);
        expect(resNoSamples.harmonics, isEmpty);
        expect(resNoSamples.spectralCentroidHz, equals(0.0));
      },
    );

    test(
      'Generates 8 harmonics with exact integer multiples when samples are supplied',
      () {
        const sampleRate = 44100.0;
        const numSamples = 1024;
        const f0 = 440.0;

        final samples = List.generate(numSamples, (i) {
          return math.sin(2.0 * math.pi * f0 * i / sampleRate);
        });

        final result = analyzer.analyze(
          fundamentalHz: 440.0,
          samples: samples,
          sampleRate: sampleRate,
        );

        expect(result.harmonics.length, equals(8));
        expect(result.harmonics[0].harmonicNumber, equals(1));
        expect(result.harmonics[0].frequencyHz, equals(440.0));
        expect(result.harmonics[0].intervalLabel, contains("Fundamental"));

        expect(result.harmonics[1].harmonicNumber, equals(2));
        expect(result.harmonics[1].frequencyHz, equals(880.0));

        expect(result.harmonics[2].harmonicNumber, equals(3));
        expect(result.harmonics[2].frequencyHz, equals(1320.0));

        expect(result.harmonics[7].harmonicNumber, equals(8));
        expect(result.harmonics[7].frequencyHz, equals(3520.0));
      },
    );

    test('Calculates low THD for pure sine wave', () {
      const sampleRate = 44100.0;
      const numSamples = 1024;
      const f0 = 440.0;

      // Generar onda senoidal pura a 440 Hz
      final samples = List.generate(numSamples, (i) {
        return math.sin(2.0 * math.pi * f0 * i / sampleRate);
      });

      final result = analyzer.analyze(
        fundamentalHz: f0,
        samples: samples,
        sampleRate: sampleRate,
      );

      expect(result.harmonics.length, equals(8));
      expect(result.harmonics.first.relativeAmplitude, greaterThan(0.9));
      // En onda pura, los armónicos 2 a 8 son despreciables
      expect(result.totalHarmonicDistortionPercent, lessThan(8.0));
      expect(result.timbreClassification, contains("Puro"));
    });

    test(
      'Calculates higher THD and brighter centroid for rich harmonic wave',
      () {
        const sampleRate = 44100.0;
        const numSamples = 1024;
        const f0 = 440.0;

        // Generar onda rica en armónicos (fundamental + 2do + 3er armónico prominentes)
        final samples = List.generate(numSamples, (i) {
          final t = i / sampleRate;
          return 0.6 * math.sin(2.0 * math.pi * f0 * t) +
              0.4 * math.sin(2.0 * math.pi * (2 * f0) * t) +
              0.3 * math.sin(2.0 * math.pi * (3 * f0) * t);
        });

        final result = analyzer.analyze(
          fundamentalHz: f0,
          samples: samples,
          sampleRate: sampleRate,
        );

        expect(result.totalHarmonicDistortionPercent, greaterThan(25.0));
        expect(result.spectralCentroidHz, greaterThan(f0));
      },
    );

    test(
      'Distinguishes digital silence from weak sine and weak noise (TF-AC01)',
      () {
        const sampleRate = 44100.0;
        const numSamples = 4096;
        const f0 = 440.0;

        final silence = List<double>.filled(numSamples, 0.0);
        final silenceResult = analyzer.analyze(
          fundamentalHz: f0,
          samples: silence,
          sampleRate: sampleRate,
        );
        expect(silenceResult.harmonics, isEmpty);
        expect(silenceResult.fundamentalHz, 0.0);
        expect(silenceResult.timbreClassification, contains('Sin señal'));

        final weakSine = List<double>.generate(
          numSamples,
          (i) => 0.005 * math.sin(2.0 * math.pi * f0 * (i / sampleRate)),
        );
        final sineResult = analyzer.analyze(
          fundamentalHz: f0,
          samples: weakSine,
          sampleRate: sampleRate,
        );
        expect(sineResult.harmonics.length, analyzer.maxHarmonics);
        expect(sineResult.timbreClassification, contains('Puro'));

        final weakNoise = List<double>.generate(
          numSamples,
          (i) => 0.005 * (((i * 73) % 19) / 9.5 - 1.0),
        );
        final noiseResult = analyzer.analyze(
          fundamentalHz: f0,
          samples: weakNoise,
          sampleRate: sampleRate,
        );
        expect(noiseResult.harmonics.length, analyzer.maxHarmonics);
        expect(
          noiseResult.timbreClassification,
          isNot(contains('Sin señal')),
        );
      },
    );
  });
}
