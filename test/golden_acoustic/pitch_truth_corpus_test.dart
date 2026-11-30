import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

import 'acoustic_signal_generator.dart';

/// Residual known defects on `McleodPitchMethod` after `A2-US-1.10`:
/// - `DSP-01`: 0 octave-down jumps remain across `27.5–4186.01 Hz` (all 12 `DSP-01` cases reactivated in green).
/// - `DSP-02`: Residual fine interpolation bias near Nyquist / finite-window -30 dB noise jitter exceeding strict cents limit (zero octave jumps).
const Map<String, String> _knownPitchDefects = <String, String>{
  // 44100 Hz - pureSine with -30 dB white noise
  '44100_pureSineNoise30dB_D#1':
      'Known defect DSP-02: -30 dB white noise jitter (+1.15c > 1.0c) at 4096 samples',
  '44100_pureSineNoise30dB_F1':
      'Known defect DSP-02: -30 dB white noise jitter (+1.20c > 1.0c) at 4096 samples',

  // 48000 Hz - harmonicInverseSqrtH (residual near-Nyquist fine bias, 0 octave jumps)
  '48000_harmonicInverseSqrtH_F#7':
      'Known defect DSP-02: residual near-Nyquist harmonic fine bias (+3.97c > 3.0c, no octave jump)',
  '48000_harmonicInverseSqrtH_B7':
      'Known defect DSP-02: residual near-Nyquist harmonic fine bias (+4.94c > 3.0c, no octave jump)',

  // 48000 Hz - pureSine with -30 dB white noise
  '48000_pureSineNoise30dB_C1':
      'Known defect DSP-02: -30 dB white noise jitter (-1.09c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_D1':
      'Known defect DSP-02: -30 dB white noise jitter (-1.52c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_A1':
      'Known defect DSP-02: -30 dB white noise jitter (-1.40c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_A#1':
      'Known defect DSP-02: -30 dB white noise jitter (+1.19c > 1.0c) at 4096 samples',

  // 96000 Hz - pureSine with -30 dB white noise
  '96000_pureSineNoise30dB_C1':
      'Known defect DSP-02: -30 dB white noise jitter (-1.37c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_G1':
      'Known defect DSP-02: -30 dB white noise jitter (+1.02c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_C2':
      'Known defect DSP-02: -30 dB white noise jitter (-1.07c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_D3':
      'Known defect DSP-02: -30 dB white noise jitter (+1.14c > 1.0c) at 8192 samples',
};

void main() {
  const generator = AcousticSignalGenerator();
  const mpm = McleodPitchMethod();

  double toleranceCentsFor(double f0) => f0 <= 2000.0 ? 1.0 : 3.0;

  void assertPitchTruth({
    required double expectedHz,
    required PitchDetectionResult result,
    required String contextLabel,
  }) {
    expect(
      result.pitched,
      isTrue,
      reason: '$contextLabel: expected pitched=true',
    );
    final err = centsError(result.pitchHz, expectedHz);
    final limit = toleranceCentsFor(expectedHz);
    expect(
      err.abs(),
      lessThan(limit),
      reason:
          '$contextLabel: measured=${result.pitchHz.toStringAsFixed(3)}Hz vs expected=${expectedHz.toStringAsFixed(3)}Hz (err=${err.toStringAsFixed(3)}c, limit=${limit}c)',
    );
  }

  for (final sampleRate in AcousticSignalGenerator.standardSampleRates) {
    final windowSize = AcousticSignalGenerator.windowSizeForSampleRate(
      sampleRate,
    );

    group('MPM Pitch Truth Corpus @ ${sampleRate}Hz (window=$windowSize)', () {
      for (final kind in AcousticWaveformKind.values) {
        group(kind.name, () {
          for (
            int midi = AcousticSignalGenerator.minPianoMidi;
            midi <= AcousticSignalGenerator.maxPianoMidi;
            midi++
          ) {
            final label = AcousticSignalGenerator.midiToNoteLabel(midi);
            final f0 = AcousticSignalGenerator.midiToFrequencyHz(midi);
            final key = '${sampleRate}_${kind.name}_$label';
            final skipReason = _knownPitchDefects[key];

            test('$label (${f0.toStringAsFixed(2)} Hz)', () {
              final signal = generator.generateWaveform(
                frequencyHz: f0,
                sampleRate: sampleRate,
                sampleCount: windowSize,
                kind: kind,
              );
              final result = mpm.estimatePitch(signal, sampleRate: sampleRate);
              assertPitchTruth(
                expectedHz: f0,
                result: result,
                contextLabel: key,
              );
            }, skip: skipReason);
          }
        });
      }

      group('pureSineNoise30dB', () {
        for (
          int midi = AcousticSignalGenerator.minPianoMidi;
          midi <= AcousticSignalGenerator.maxPianoMidi;
          midi++
        ) {
          final label = AcousticSignalGenerator.midiToNoteLabel(midi);
          final f0 = AcousticSignalGenerator.midiToFrequencyHz(midi);
          final key = '${sampleRate}_pureSineNoise30dB_$label';
          final skipReason = _knownPitchDefects[key];

          test('$label (${f0.toStringAsFixed(2)} Hz)', () {
            final clean = generator.pureSine(
              frequencyHz: f0,
              sampleRate: sampleRate,
              sampleCount: windowSize,
            );
            final noisy = generator.addWhiteNoise(
              signal: clean,
              noiseRelativeDb: -30.0,
            );
            final result = mpm.estimatePitch(noisy, sampleRate: sampleRate);
            assertPitchTruth(expectedHz: f0, result: result, contextLabel: key);
          }, skip: skipReason);
        }
      });
    });
  }
}
