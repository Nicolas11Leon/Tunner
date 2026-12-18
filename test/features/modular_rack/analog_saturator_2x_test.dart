import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/analog_saturator_2x.dart';

void main() {
  group('AnalogSaturator2x (MODULAR-09)', () {
    test('saturates cleanly with 2x oversampling, finite bounded output', () {
      final sat = AnalogSaturator2x(drive: 6.0, mix: 1.0, bias: 0.1);
      final out = List<double>.generate(
        256,
        (i) => sat.processSample(math.sin(2 * math.pi * 440.0 * i / 48000.0)),
      );

      expect(out.every((v) => v.isFinite && v.abs() <= 1.1), isTrue);
      // Asymmetric tube bias produces non-zero DC/even harmonic content
      final mean = out.reduce((a, b) => a + b) / out.length;
      expect(mean.abs(), greaterThan(0.0));
    });
  });
}
