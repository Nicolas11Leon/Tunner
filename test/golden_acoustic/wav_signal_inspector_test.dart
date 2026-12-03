import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';

import 'acoustic_signal_generator.dart';
import 'wav_signal_inspector.dart';

void main() {
  const generator = AcousticSignalGenerator();
  const inspector = WavSignalInspector();
  const wavCodec = CanonicalWavCodec();

  group('WavSignalInspector', () {
    test('approves clean 16-bit PCM sine WAV without clicks, DC, or noise', () {
      const sampleRate = 44100;
      const fundamentalHz = 440.0;
      final samples = generator.pureSine(
        frequencyHz: fundamentalHz,
        sampleRate: sampleRate,
        sampleCount: 4096,
        amplitude: 0.75,
      );

      final wavBytes = wavCodec.encodeMono16Bit(
        samples,
        sampleRate: sampleRate,
      );
      final report = inspector.inspectWavBytes(
        wavBytes,
        fundamentalHz: fundamentalHz,
      );

      expect(report.sampleCount, 4096);
      expect(report.sampleRate, sampleRate);
      expect(report.peakAmplitude, closeTo(0.75, 0.005));
      expect(report.rms, closeTo(0.75 / 1.41421356, 0.01));
      expect(report.dcOffset.abs(), lessThan(0.002));
      expect(report.hasClicks, isFalse);
      expect(report.clickCount, 0);
      expect(report.nonHarmonicEnergyRatio, isNotNull);
      expect(report.nonHarmonicEnergyRatio!, lessThan(1e-5));
      expect(report.isClean, isTrue);
    });

    test('detects synthetic click transient exceeding 8 * sigma_diff', () {
      const sampleRate = 44100;
      const fundamentalHz = 440.0;
      final samples = generator.pureSine(
        frequencyHz: fundamentalHz,
        sampleRate: sampleRate,
        sampleCount: 4096,
        amplitude: 0.4,
      );

      const clickIndex = 2048;
      samples[clickIndex] = 0.95;

      final wavBytes = wavCodec.encodeMono16Bit(
        samples,
        sampleRate: sampleRate,
      );
      final report = inspector.inspectWavBytes(
        wavBytes,
        fundamentalHz: fundamentalHz,
      );

      expect(report.hasClicks, isTrue);
      expect(report.clickCount, greaterThanOrEqualTo(1));
      expect(report.clickIndices, contains(clickIndex));
      expect(report.isClean, isFalse);
    });

    test('detects synthetic DC offset and non-harmonic DC energy', () {
      const sampleRate = 48000;
      const fundamentalHz = 329.63;
      final sine = generator.pureSine(
        frequencyHz: fundamentalHz,
        sampleRate: sampleRate,
        sampleCount: 4096,
        amplitude: 0.5,
      );

      final biased = Float64List(sine.length);
      const syntheticDc = 0.25;
      for (int i = 0; i < sine.length; i++) {
        biased[i] = sine[i] + syntheticDc;
      }

      final wavBytes = wavCodec.encodeMono16Bit(biased, sampleRate: sampleRate);
      final report = inspector.inspectWavBytes(
        wavBytes,
        fundamentalHz: fundamentalHz,
      );

      expect(report.dcOffset, closeTo(syntheticDc, 0.005));
      expect(report.hasExcessiveDcOffset, isTrue);
      expect(report.nonHarmonicEnergyRatio, isNotNull);
      expect(report.nonHarmonicEnergyRatio!, greaterThan(0.25));
      expect(report.isClean, isFalse);
    });

    test('distinguishes clean harmonic spectrum from -30 dB white noise', () {
      const sampleRate = 44100;
      const fundamentalHz = 220.0;
      final harmonic = generator.harmonicSeriesInverseH(
        frequencyHz: fundamentalHz,
        sampleRate: sampleRate,
        sampleCount: 4096,
        amplitude: 0.8,
      );
      final noisy = generator.addWhiteNoise(
        signal: harmonic,
        noiseRelativeDb: -30.0,
      );

      final cleanReport = inspector.inspectSamples(
        harmonic,
        sampleRate: sampleRate,
        fundamentalHz: fundamentalHz,
      );
      final noisyReport = inspector.inspectSamples(
        noisy,
        sampleRate: sampleRate,
        fundamentalHz: fundamentalHz,
      );

      expect(cleanReport.nonHarmonicEnergyRatio!, lessThan(1e-12));
      expect(cleanReport.isClean, isTrue);

      // -30 dB relative RMS corresponds to ~0.001 noise energy ratio.
      expect(noisyReport.nonHarmonicEnergyRatio!, greaterThan(0.0005));
      expect(noisyReport.nonHarmonicEnergyRatio!, lessThan(0.002));
    });
  });

  group('AcousticSignalGenerator', () {
    test('centsError computes exact logarithmic pitch difference', () {
      expect(centsError(440.0, 440.0), closeTo(0.0, 1e-12));
      expect(centsError(880.0, 440.0), closeTo(1200.0, 1e-12));
      expect(centsError(220.0, 440.0), closeTo(-1200.0, 1e-12));
      expect(
        centsError(440.0 * 1.0594630943592953, 440.0),
        closeTo(100.0, 1e-9),
      );
    });

    test('produces deterministic noise and valid Float32List conversions', () {
      final base = generator.weakFundamental(
        frequencyHz: 440.0,
        sampleRate: 44100,
        sampleCount: 1024,
      );
      final noisyA = generator.addWhiteNoise(signal: base);
      final noisyB = generator.addWhiteNoise(signal: base);
      expect(noisyA, orderedEquals(noisyB));

      final asFloat32 = AcousticSignalGenerator.toFloat32(base);
      expect(asFloat32, isA<Float32List>());
      expect(asFloat32.length, equals(base.length));
      for (int i = 0; i < asFloat32.length; i++) {
        expect(asFloat32[i], closeTo(base[i], 1e-6));
      }
    });
  });
}
