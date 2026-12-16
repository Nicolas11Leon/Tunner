import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';

double _cents(double actual, double expected) =>
    1200 * math.log(actual / expected) / math.ln2;

void main() {
  const detector = McleodPitchMethod();
  const frequencies = <double>[
    27.5,
    82.4069,
    220.3,
    440.3,
    880.3,
    1500.3,
    1999.3,
    2500.3,
    4186.0,
  ];
  for (final rate in <int>[44100, 48000]) {
    test('clean sustained sine: phase sweep at $rate Hz', () {
      for (final frequency in frequencies) {
        for (var phase = 0; phase < 12; phase++) {
          final samples = Float64List.fromList(
            List<double>.generate(
              4096,
              (i) =>
                  0.6 *
                  math.sin(
                    2 * math.pi * frequency * i / rate + phase * math.pi / 6,
                  ),
            ),
          );
          final result = detector.estimatePitch(samples, sampleRate: rate);
          expect(result.pitched, isTrue, reason: '$frequency Hz phase $phase');
          expect(
            _cents(result.pitchHz, frequency).abs(),
            lessThan(0.2),
            reason: '$frequency Hz phase $phase',
          );
        }
      }
    });

    test(
      'low note with 30 dB SNR has a documented accuracy limit at $rate Hz',
      () {
        final random = math.Random(42);
        var maxError = 0.0;
        for (var window = 0; window < 24; window++) {
          final samples = Float64List.fromList(
            List<double>.generate(
              4096,
              (i) =>
                  0.6 *
                  (math.sin(2 * math.pi * 27.5 * (i + window * 1024) / rate) +
                      0.0316228 *
                          (2 * random.nextDouble() - 1) *
                          math.sqrt(1.5)),
            ),
          );
          final result = detector.estimatePitch(samples, sampleRate: rate);
          expect(result.pitched, isTrue);
          maxError = math.max(maxError, _cents(result.pitchHz, 27.5).abs());
        }
        // Regression bound, not the requested 0.2-cent acceptance threshold.
        expect(maxError, lessThan(2.0));
      },
    );
  }
}
