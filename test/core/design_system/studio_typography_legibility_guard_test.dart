import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/studio_typography_legibility_guard.dart';

void main() {
  test(
    'StudioTypographyLegibilityGuard enforces >= 10px and lifts low contrast',
    () {
      final fixed = StudioTypographyLegibilityGuard.ensureLegible(
        const TextStyle(fontSize: 8.0, color: Color(0xFF404040)),
        background: const Color(0xFF101014),
      );
      expect(fixed.fontSize, 10.0);
      expect(fixed.color!.computeLuminance(), greaterThan(0.1));
    },
  );
}
