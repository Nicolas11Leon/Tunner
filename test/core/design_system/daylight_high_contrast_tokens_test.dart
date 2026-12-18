import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/daylight_high_contrast_tokens.dart';

void main() {
  test('DaylightHighContrastTokens.sunlightStudio meets WCAG AAA contrast', () {
    const t = DaylightHighContrastTokens.sunlightStudio;
    final l1 = t.textPrimary.computeLuminance();
    final l2 = t.panelBackground.computeLuminance();
    final ratio = (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
    expect(ratio, greaterThanOrEqualTo(7.0));
  });
}
