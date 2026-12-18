import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

/// High-contrast daylight studio theme tuned for direct sunlight visibility
/// while preserving WCAG AA/AAA text contrast ratios.
class DaylightHighContrastTokens {
  const DaylightHighContrastTokens._();

  static const StudioDesignTokens sunlightStudio = StudioDesignTokens(
    id: 'sunlight_high_contrast',
    displayName: 'Sunlight Studio (HC)',
    brightness: Brightness.light,
    canvasBackground: Color(0xFFF6F7F9),
    panelBackground: Color(0xFFFFFFFF),
    panelHeaderBackground: Color(0xFFE9EDF2),
    elevatedSurface: Color(0xFFFDFEFE),
    inputSurface: Color(0xFFE2E8F0),
    hoverSurface: Color(0xFFD8E0EA),
    borderHairline: Color(0xFF64748B),
    borderSubtle: Color(0xFF94A3B8),
    borderFocus: Color(0xFF0052CC),
    accentPrimary: Color(0xFF0052CC),
    accentSecondary: Color(0xFF0F766E),
    accentSuccess: Color(0xFF15803D),
    accentWarning: Color(0xFFB45309),
    accentDanger: Color(0xFFB91C1C),
    textPrimary: Color(0xFF0A0F1A),
    textSecondary: Color(0xFF1E293B),
    textMuted: Color(0xFF334155),
    textOnAccent: Color(0xFFFFFFFF),
    radiusSmall: 4.0,
    radiusMedium: 8.0,
    borderWidth: 1.0,
    toolbarHeight: 44.0,
  );
}
