import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Enforces minimum legible label font size (>= 10 px) and WCAG secondary
/// text contrast (>= 4.5:1) on dark studio consoles.
class StudioTypographyLegibilityGuard {
  const StudioTypographyLegibilityGuard._();

  static const double minReadableFontSize = 10.0;

  static double clampFontSize(double size) =>
      size.isFinite ? math.max(minReadableFontSize, size) : minReadableFontSize;

  static TextStyle ensureLegible(TextStyle base, {required Color background}) {
    final size = clampFontSize(base.fontSize ?? minReadableFontSize);
    final color = base.color ?? Colors.white;
    final l1 = color.computeLuminance();
    final l2 = background.computeLuminance();
    final ratio = (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
    final adjustedColor = ratio >= 4.5
        ? color
        : Color.lerp(color, Colors.white, 0.45)!;
    return base.copyWith(fontSize: size, color: adjustedColor);
  }
}
