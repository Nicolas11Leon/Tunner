import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

import '../../golden_acoustic/acoustic_signal_generator.dart';

void main() {
  const generator = AcousticSignalGenerator();
  const detector = McleodPitchMethod();

  for (final rate in AcousticSignalGenerator.standardSampleRates) {
    final window = AcousticSignalGenerator.windowSizeForSampleRate(rate);
    for (var midi = 96; midi <= 108; midi++) {
      final reference = AcousticSignalGenerator.midiToFrequencyHz(midi);
      for (final harmonic in [false, true]) {
        test('High register: $rate Hz, MIDI $midi, harmonic=$harmonic', () {
          final signal = harmonic
              ? generator.harmonicSeriesInverseSqrtH(
                  frequencyHz: reference,
                  sampleRate: rate,
                  sampleCount: window,
                )
              : generator.pureSine(
                  frequencyHz: reference,
                  sampleRate: rate,
                  sampleCount: window,
                );
          final result = detector.estimatePitch(signal, sampleRate: rate);
          expect(result.pitched, isTrue);
          expect(centsError(result.pitchHz, reference).abs(), lessThan(3.0));
        });
      }
    }
  }
}
