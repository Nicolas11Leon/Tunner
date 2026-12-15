import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

import 'acoustic_signal_generator.dart';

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
            });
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
          });
        }
      });
    });
  }
}
