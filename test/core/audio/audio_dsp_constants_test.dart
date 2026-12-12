import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_dsp_constants.dart';

void main() {
  group('Audio DSP design constants', () {
    test('preserves the resampler kernel and numeric tolerances', () {
      expect(ResamplerDspConstants.sincHalfWidth, 8);
      expect(ResamplerDspConstants.sincZeroTolerance, 1e-8);
      expect(ResamplerDspConstants.minimumWeightSum, 1e-12);
    });

    test('preserves look-ahead limiter defaults', () {
      expect(LimiterDspConstants.defaultCeiling, 0.998);
      expect(LimiterDspConstants.defaultLookaheadMs, 5.0);
      expect(LimiterDspConstants.defaultAttackMs, 1.5);
      expect(LimiterDspConstants.defaultReleaseMs, 50.0);
    });

    test('preserves RBJ biquad defaults and guards', () {
      expect(BiquadDspConstants.butterworthQ, 0.70710678);
      expect(BiquadDspConstants.defaultSampleRate, 44100);
      expect(BiquadDspConstants.lowShelfHz, 100.0);
      expect(BiquadDspConstants.peakingHz, 1000.0);
      expect(BiquadDspConstants.highShelfHz, 8000.0);
      expect(BiquadDspConstants.minimumNormalizationDenominator, 1e-7);
    });

    test('preserves dynamics, reverb and ADSR parameters', () {
      expect(DynamicsDspConstants.defaultRatio, 2.0);
      expect(DynamicsDspConstants.defaultAttackMs, 10.0);
      expect(DynamicsDspConstants.defaultReleaseMs, 100.0);
      expect(ReverbDspConstants.bypassRampMs, 5.0);
      expect(ReverbDspConstants.maximumBypassRampSamples, 48000);
      expect(AdsrDspConstants.defaultAttackSeconds, 0.02);
      expect(AdsrDspConstants.defaultDecaySeconds, 0.08);
      expect(AdsrDspConstants.defaultSustainLevel, 0.7);
      expect(AdsrDspConstants.defaultReleaseSeconds, 0.15);
      expect(AdsrDspConstants.idleAmplitudeThreshold, 0.0001);
    });

    test('documents vocal, spatial and convolution algorithm bounds', () {
      expect(VocalPitchShiftDspConstants.activeShiftRatioTolerance, 0.005);
      expect(VocalPitchShiftDspConstants.markSearchPeriodFraction, 0.25);
      expect(VocalPitchShiftDspConstants.maximumFormantLifterSeconds, 0.0028);
      expect(VocalPitchShiftDspConstants.minimumFrameEnergy, 1e-10);
      expect(BinauralPannerDspConstants.delayBufferSamples, 128);
      expect(BinauralPannerDspConstants.ildMinimumFrequencyHz, 1500.0);
      expect(BinauralPannerDspConstants.ildMaximumFrequencyHz, 18000.0);
      expect(IrConvolutionDspConstants.minimumPartitionSamples, 16);
      expect(IrConvolutionDspConstants.maximumPartitionSamples, 2048);
      expect(IrConvolutionDspConstants.normalizedPeakCeiling, 0.95);
      expect(Sf2OscillatorDspConstants.defaultAttackSeconds, 0.015);
      expect(Sf2OscillatorDspConstants.envelopeSilenceThreshold, 0.0001);
    });
  });
}
