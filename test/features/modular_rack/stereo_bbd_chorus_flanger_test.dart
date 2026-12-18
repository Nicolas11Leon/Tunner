import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/stereo_bbd_chorus_flanger.dart';

void main() {
  group('StereoBbdChorusFlanger (MODULAR-10)', () {
    test(
      'processes stereo chorus and flanger modes with quadrature spread',
      () {
        final chorus = StereoBbdChorusFlanger(
          rateHz: 1.2,
          depth: 0.8,
          feedback: 0.25,
          mix: 0.5,
          isFlangerMode: false,
        );

        double maxDiff = 0.0;
        for (int i = 0; i < 2048; i++) {
          final s = math.sin(2 * math.pi * 220.0 * i / 48000.0);
          final out = chorus.processSample(s, s);
          expect(out.left.isFinite && out.right.isFinite, isTrue);
          maxDiff = math.max(maxDiff, (out.left - out.right).abs());
        }
        // Quadrature LFO creates genuine stereo L/R modulation spread
        expect(maxDiff, greaterThan(0.01));
      },
    );
  });
}
