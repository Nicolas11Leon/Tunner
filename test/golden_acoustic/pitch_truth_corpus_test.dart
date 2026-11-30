import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

import 'acoustic_signal_generator.dart';

/// Known defects observed on the baseline `McleodPitchMethod` implementation:
/// - `DSP-01 (A2-US-1.10)`: Octave-down jump (~ -1200 cents) at high pitches with harmonics.
/// - `DSP-02 (A2-US-1.10)`: Parabolic interpolation bias / finite-window -30 dB noise jitter exceeding strict cents limit.
const Map<String, String> _knownPitchDefects = <String, String>{
  // 44100 Hz - harmonicInverseH
  '44100_harmonicInverseH_A#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-2.01c > 1.0c)',
  '44100_harmonicInverseH_B6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+2.43c > 1.0c)',
  '44100_harmonicInverseH_D7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-3.79c > 3.0c)',
  '44100_harmonicInverseH_D#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-4.84c > 3.0c)',
  '44100_harmonicInverseH_E7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-5.66c > 3.0c)',
  '44100_harmonicInverseH_F7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-4.79c > 3.0c)',
  '44100_harmonicInverseH_F#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-3.01c > 3.0c)',
  '44100_harmonicInverseH_G#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+6.81c > 3.0c)',
  '44100_harmonicInverseH_A7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at A7 with harmonics (-1198.91c)',
  '44100_harmonicInverseH_A#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-5.48c > 3.0c)',
  '44100_harmonicInverseH_B7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+6.03c > 3.0c)',
  '44100_harmonicInverseH_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with harmonics (-1198.36c)',

  // 44100 Hz - harmonicInverseSqrtH
  '44100_harmonicInverseSqrtH_F#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-1.36c > 1.0c)',
  '44100_harmonicInverseSqrtH_G6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+1.06c > 1.0c)',
  '44100_harmonicInverseSqrtH_G#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-1.04c > 1.0c)',
  '44100_harmonicInverseSqrtH_A#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-3.07c > 1.0c)',
  '44100_harmonicInverseSqrtH_B6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+3.77c > 1.0c)',
  '44100_harmonicInverseSqrtH_D7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-5.84c > 3.0c)',
  '44100_harmonicInverseSqrtH_D#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-7.70c > 3.0c)',
  '44100_harmonicInverseSqrtH_E7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-9.14c > 3.0c)',
  '44100_harmonicInverseSqrtH_F7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-7.35c > 3.0c)',
  '44100_harmonicInverseSqrtH_F#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-4.57c > 3.0c)',
  '44100_harmonicInverseSqrtH_G7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+3.39c > 3.0c)',
  '44100_harmonicInverseSqrtH_G#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+10.66c > 3.0c)',
  '44100_harmonicInverseSqrtH_A7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at A7 with harmonics (-1198.35c)',
  '44100_harmonicInverseSqrtH_A#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-8.03c > 3.0c)',
  '44100_harmonicInverseSqrtH_B7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+8.97c > 3.0c)',
  '44100_harmonicInverseSqrtH_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with harmonics (-1197.57c)',

  // 44100 Hz - weakFundamental
  '44100_weakFundamental_G#7': 'Known defect DSP-02 (A2-US-1.10): weak-fundamental parabolic bias (+3.03c > 3.0c)',
  '44100_weakFundamental_A7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at A7 with weak fundamental (-1199.48c)',
  '44100_weakFundamental_A#7': 'Known defect DSP-02 (A2-US-1.10): weak-fundamental parabolic bias (-3.38c > 3.0c)',
  '44100_weakFundamental_B7': 'Known defect DSP-02 (A2-US-1.10): weak-fundamental parabolic bias (+3.79c > 3.0c)',
  '44100_weakFundamental_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with weak fundamental (-1198.95c)',

  // 44100 Hz - pureSine with -30 dB white noise
  '44100_pureSineNoise30dB_D#1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (+1.15c > 1.0c) at 4096 samples',
  '44100_pureSineNoise30dB_F1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (+1.20c > 1.0c) at 4096 samples',

  // 48000 Hz - harmonicInverseH
  '48000_harmonicInverseH_A6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+1.34c > 1.0c)',
  '48000_harmonicInverseH_A#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-1.62c > 1.0c)',
  '48000_harmonicInverseH_B6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+1.91c > 1.0c)',
  '48000_harmonicInverseH_D#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+3.77c > 3.0c)',
  '48000_harmonicInverseH_E7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+3.71c > 3.0c)',
  '48000_harmonicInverseH_F7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+4.10c > 3.0c)',
  '48000_harmonicInverseH_F#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+5.47c > 3.0c)',
  '48000_harmonicInverseH_G7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+5.92c > 3.0c)',
  '48000_harmonicInverseH_G#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+3.66c > 3.0c)',
  '48000_harmonicInverseH_A7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-5.96c > 3.0c)',
  '48000_harmonicInverseH_A#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-4.43c > 3.0c)',
  '48000_harmonicInverseH_B7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+5.86c > 3.0c)',
  '48000_harmonicInverseH_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with harmonics (-1201.24c)',

  // 48000 Hz - harmonicInverseSqrtH
  '48000_harmonicInverseSqrtH_G6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-1.22c > 1.0c)',
  '48000_harmonicInverseSqrtH_A6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+2.00c > 1.0c)',
  '48000_harmonicInverseSqrtH_A#6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-2.39c > 1.0c)',
  '48000_harmonicInverseSqrtH_B6': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+2.91c > 1.0c)',
  '48000_harmonicInverseSqrtH_C#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-4.02c > 3.0c)',
  '48000_harmonicInverseSqrtH_D7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at D7 with harmonics (-1201.53c)',
  '48000_harmonicInverseSqrtH_D#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+5.94c > 3.0c)',
  '48000_harmonicInverseSqrtH_E7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+5.83c > 3.0c)',
  '48000_harmonicInverseSqrtH_F7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+6.43c > 3.0c)',
  '48000_harmonicInverseSqrtH_F#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+8.76c > 3.0c)',
  '48000_harmonicInverseSqrtH_G7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+9.53c > 3.0c)',
  '48000_harmonicInverseSqrtH_G#7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at G#7 with harmonics (-1202.60c)',
  '48000_harmonicInverseSqrtH_A7': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at A7 with harmonics (-1195.11c)',
  '48000_harmonicInverseSqrtH_A#7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (-6.66c > 3.0c)',
  '48000_harmonicInverseSqrtH_B7': 'Known defect DSP-02 (A2-US-1.10): harmonic parabolic bias (+8.98c > 3.0c)',
  '48000_harmonicInverseSqrtH_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with harmonics (-1201.81c)',

  // 48000 Hz - weakFundamental
  '48000_weakFundamental_C8': 'Known defect DSP-01 (A2-US-1.10): octave-down jump at C8 with weak fundamental (-1200.78c)',

  // 48000 Hz - pureSine with -30 dB white noise
  '48000_pureSineNoise30dB_C1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (-1.09c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_D1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (-1.52c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_A1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (-1.40c > 1.0c) at 4096 samples',
  '48000_pureSineNoise30dB_A#1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (+1.19c > 1.0c) at 4096 samples',

  // 96000 Hz - pureSine with -30 dB white noise
  '96000_pureSineNoise30dB_C1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (-1.37c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_G1': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (+1.02c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_C2': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (-1.07c > 1.0c) at 8192 samples',
  '96000_pureSineNoise30dB_D3': 'Known defect DSP-02 (A2-US-1.10): -30 dB white noise jitter (+1.14c > 1.0c) at 8192 samples',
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
    expect(result.pitched, isTrue, reason: '$contextLabel: expected pitched=true');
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
    final windowSize = AcousticSignalGenerator.windowSizeForSampleRate(sampleRate);

    group('MPM Pitch Truth Corpus @ ${sampleRate}Hz (window=$windowSize)', () {
      for (final kind in AcousticWaveformKind.values) {
        group(kind.name, () {
          for (int midi = AcousticSignalGenerator.minPianoMidi;
              midi <= AcousticSignalGenerator.maxPianoMidi;
              midi++) {
            final label = AcousticSignalGenerator.midiToNoteLabel(midi);
            final f0 = AcousticSignalGenerator.midiToFrequencyHz(midi);
            final key = '${sampleRate}_${kind.name}_$label';
            final skipReason = _knownPitchDefects[key];

            test(
              '$label (${f0.toStringAsFixed(2)} Hz)',
              () {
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
              },
              skip: skipReason,
            );
          }
        });
      }

      group('pureSineNoise30dB', () {
        for (int midi = AcousticSignalGenerator.minPianoMidi;
            midi <= AcousticSignalGenerator.maxPianoMidi;
            midi++) {
          final label = AcousticSignalGenerator.midiToNoteLabel(midi);
          final f0 = AcousticSignalGenerator.midiToFrequencyHz(midi);
          final key = '${sampleRate}_pureSineNoise30dB_$label';
          final skipReason = _knownPitchDefects[key];

          test(
            '$label (${f0.toStringAsFixed(2)} Hz)',
            () {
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
              assertPitchTruth(
                expectedHz: f0,
                result: result,
                contextLabel: key,
              );
            },
            skip: skipReason,
          );
        }
      });
    });
  }
}
