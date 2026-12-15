import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/radix2_fft_engine.dart';

void main() {
  test(
    'radix two magnitudes agree with a direct DFT including zero padding',
    () {
      for (final size in [64, 128, 256]) {
        final engine = Radix2FftEngine(size);
        for (final count in [size, size ~/ 2]) {
          final samples = List<double>.generate(
            count,
            (i) =>
                0.6 * math.sin(2 * math.pi * 7 * i / size) +
                0.2 * math.cos(2 * math.pi * 13 * i / size),
          );
          final spectrum = engine.computeMagnitudeSpectrum(
            samples,
            length: count,
          );
          final hann = engine.getHannWindow(count);
          final scale = 2 / engine.getHannWindowSum(count);
          for (var k = 0; k <= size ~/ 2; k++) {
            var re = 0.0, im = 0.0;
            for (var n = 0; n < count; n++) {
              final phase = -2 * math.pi * k * n / size;
              re += samples[n] * hann[n] * math.cos(phase);
              im += samples[n] * hann[n] * math.sin(phase);
            }
            final edge = k == 0 || k == size ~/ 2;
            final expected =
                math.sqrt(re * re + im * im) * scale * (edge ? 0.5 : 1);
            expect(
              spectrum[k],
              closeTo(expected, 1e-10),
              reason: 'size=$size count=$count bin=$k',
            );
          }
        }
      }
    },
  );
}
