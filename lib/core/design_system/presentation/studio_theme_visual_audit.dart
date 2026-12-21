import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/presentation/daylight_high_contrast_tokens.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

/// Pure WCAG contrast & theme completeness audit helper for visual regression
/// verification across all studio themes.
class StudioThemeVisualAudit {
  const StudioThemeVisualAudit._();

  static const List<StudioDesignTokens> coreThemes = <StudioDesignTokens>[
    StudioDesignTokens.studioOledMonochrome,
    StudioDesignTokens.studioDark,
    StudioDesignTokens.studioObsidian,
    StudioDesignTokens.studioLight,
    StudioDesignTokens.obsidianPro,
    StudioDesignTokens.neve88rs,
    StudioDesignTokens.cyberpunkSynth,
    StudioDesignTokens.nordCrimson,
    StudioDesignTokens.conservatoryIvory,
    DaylightHighContrastTokens.sunlightStudio,
  ];

  static double contrastRatio(Color fg, Color bg) {
    final l1 = fg.computeLuminance();
    final l2 = bg.computeLuminance();
    final hi = math.max(l1, l2);
    final lo = math.min(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
  }
}
