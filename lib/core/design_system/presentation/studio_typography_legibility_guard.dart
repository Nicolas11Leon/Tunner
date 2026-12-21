import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Enforces minimum legible label font size (>= 10 px) and WCAG AA text
/// contrast (>= 4.5:1) across both dark and light studio surfaces.
class StudioTypographyLegibilityGuard {
  const StudioTypographyLegibilityGuard._();

  static const double minReadableFontSize = 10.0;
  static const double minWcagAaContrastRatio = 4.5;
  static const double _lightSurfaceLuminanceThreshold = 0.5;
  static const Color _darkInk = Color.fromARGB(255, 10, 15, 26);
  static const Color _lightInk = Colors.white;

  static double clampFontSize(double size) =>
      size.isFinite ? math.max(minReadableFontSize, size) : minReadableFontSize;

  static TextStyle ensureLegible(TextStyle base, {required Color background}) {
    final size = clampFontSize(base.fontSize ?? minReadableFontSize);
    final isLightBackground =
        background.computeLuminance() > _lightSurfaceLuminanceThreshold;
    final target = isLightBackground ? _darkInk : _lightInk;
    final baseColor = base.color ?? target;

    final adjustedColor = _ensureContrast(
      baseColor,
      background: background,
      target: target,
    );
    return base.copyWith(fontSize: size, color: adjustedColor);
  }

  static Color _ensureContrast(
    Color color, {
    required Color background,
    required Color target,
  }) {
    final initialRatio = _effectiveContrastRatio(color, background);
    if (initialRatio >= minWcagAaContrastRatio) {
      return color;
    }

    final targetRatio = _effectiveContrastRatio(target, background);
    if (targetRatio < minWcagAaContrastRatio) {
      return targetRatio >= initialRatio ? target : color;
    }

    // Coarse scan first handles non-monotonic paths when foreground and target
    // sit on opposite sides of background luminance (e.g. white on light bg).
    const coarseSteps = 20;
    double lowT = 0.0;
    double highT = 1.0;
    for (int i = 1; i <= coarseSteps; i++) {
      final t = i / coarseSteps;
      final candidate = Color.lerp(color, target, t) ?? target;
      if (_effectiveContrastRatio(candidate, background) >=
          minWcagAaContrastRatio) {
        lowT = (i - 1) / coarseSteps;
        highT = t;
        break;
      }
    }

    for (int i = 0; i < 10; i++) {
      final midT = (lowT + highT) * 0.5;
      final candidate = Color.lerp(color, target, midT) ?? target;
      if (_effectiveContrastRatio(candidate, background) >=
          minWcagAaContrastRatio) {
        highT = midT;
      } else {
        lowT = midT;
      }
    }

    final result = Color.lerp(color, target, highT) ?? target;
    if (_effectiveContrastRatio(result, background) >= minWcagAaContrastRatio) {
      return result;
    }
    return target;
  }

  static double _effectiveContrastRatio(Color fg, Color bg) {
    final effectiveFg = fg.a < 1.0 ? Color.alphaBlend(fg, bg) : fg;
    final l1 = effectiveFg.computeLuminance();
    final l2 = bg.computeLuminance();
    return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
  }
}
