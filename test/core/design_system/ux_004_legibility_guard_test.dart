import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/daylight_high_contrast_tokens.dart';
import 'package:tunner/core/design_system/presentation/studio_theme_visual_audit.dart';
import 'package:tunner/core/design_system/presentation/studio_typography_legibility_guard.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

void main() {
  group('UX-004 StudioTypographyLegibilityGuard', () {
    test('minReadableFontSize is >= 10.0 and clampFontSize enforces floor', () {
      expect(
        StudioTypographyLegibilityGuard.minReadableFontSize,
        greaterThanOrEqualTo(10.0),
      );
      expect(StudioTypographyLegibilityGuard.clampFontSize(7.5), 10.0);
      expect(StudioTypographyLegibilityGuard.clampFontSize(9.5), 10.0);
      expect(StudioTypographyLegibilityGuard.clampFontSize(10.0), 10.0);
      expect(StudioTypographyLegibilityGuard.clampFontSize(14.0), 14.0);
      expect(StudioTypographyLegibilityGuard.clampFontSize(-4.0), 10.0);
      expect(StudioTypographyLegibilityGuard.clampFontSize(double.nan), 10.0);
      expect(
        StudioTypographyLegibilityGuard.clampFontSize(double.infinity),
        10.0,
      );
    });

    test('ensureLegible lightens low-contrast text on dark backgrounds', () {
      const darkSurfaces = <Color>[
        Color(0xFF000000),
        Color(0xFF101014),
        Color(0xFF202224),
      ];
      for (final bg in darkSurfaces) {
        const lowContrast = Color(0xFF3A3A40);
        final fixed = StudioTypographyLegibilityGuard.ensureLegible(
          const TextStyle(fontSize: 8.5, color: lowContrast),
          background: bg,
        );
        expect(fixed.fontSize, greaterThanOrEqualTo(10.0));
        expect(
          fixed.color!.computeLuminance(),
          greaterThan(lowContrast.computeLuminance()),
        );
        expect(
          StudioThemeVisualAudit.contrastRatio(fixed.color!, bg),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('ensureLegible darkens low-contrast and white text on light themes', () {
      final lightThemes = <StudioDesignTokens>[
        DaylightHighContrastTokens.sunlightStudio,
        StudioDesignTokens.studioLight,
        StudioDesignTokens.conservatoryIvory,
      ];
      const lowContrastInputs = <Color>[
        Color(0xFFD0D5DD),
        Color(0xFFE5E7EB),
        Colors.white,
      ];

      for (final theme in lightThemes) {
        final surfaces = <Color>[
          theme.panelBackground,
          theme.canvasBackground,
          theme.elevatedSurface,
        ];
        for (final bg in surfaces) {
          expect(bg.computeLuminance(), greaterThan(0.5));
          for (final fg in lowContrastInputs) {
            final fixed = StudioTypographyLegibilityGuard.ensureLegible(
              TextStyle(fontSize: 9.0, color: fg),
              background: bg,
            );
            expect(fixed.fontSize, greaterThanOrEqualTo(10.0));
            expect(
              fixed.color!.computeLuminance(),
              lessThan(fg.computeLuminance()),
              reason:
                  'Theme ${theme.id} should darken $fg instead of lerping toward white',
            );
            expect(
              StudioThemeVisualAudit.contrastRatio(fixed.color!, bg),
              greaterThanOrEqualTo(4.5),
              reason: 'Theme ${theme.id} failed WCAG AA on $bg',
            );
          }
        }
      }
    });

    test(
      'ensureLegible handles null color, translucent fg, and preserves legible text',
      () {
        final sunlightBg =
            DaylightHighContrastTokens.sunlightStudio.panelBackground;
        final darkBg = StudioDesignTokens.studioOledMonochrome.panelBackground;

        final nullOnLight = StudioTypographyLegibilityGuard.ensureLegible(
          const TextStyle(fontSize: 8.0),
          background: sunlightBg,
        );
        expect(nullOnLight.fontSize, 10.0);
        expect(
          StudioThemeVisualAudit.contrastRatio(nullOnLight.color!, sunlightBg),
          greaterThanOrEqualTo(4.5),
        );

        final nullOnDark = StudioTypographyLegibilityGuard.ensureLegible(
          const TextStyle(fontSize: 8.0),
          background: darkBg,
        );
        expect(nullOnDark.fontSize, 10.0);
        expect(
          StudioThemeVisualAudit.contrastRatio(nullOnDark.color!, darkBg),
          greaterThanOrEqualTo(4.5),
        );

        final translucentOnLight =
            StudioTypographyLegibilityGuard.ensureLegible(
              TextStyle(
                fontSize: 9.5,
                color: Colors.black.withValues(alpha: 0.15),
              ),
              background: sunlightBg,
            );
        final composited = Color.alphaBlend(
          translucentOnLight.color!,
          sunlightBg,
        );
        expect(
          StudioThemeVisualAudit.contrastRatio(composited, sunlightBg),
          greaterThanOrEqualTo(4.5),
        );

        final alreadyLegible = StudioTypographyLegibilityGuard.ensureLegible(
          TextStyle(
            fontSize: 12.0,
            color: DaylightHighContrastTokens.sunlightStudio.accentPrimary,
          ),
          background: sunlightBg,
        );
        expect(alreadyLegible.fontSize, 12.0);
        expect(
          alreadyLegible.color,
          DaylightHighContrastTokens.sunlightStudio.accentPrimary,
        );
      },
    );

    test(
      'ensureLegible returns closest achievable color when 4.5:1 is unreachable toward target',
      () {
        const midTone = Color(0xFF808080); // luminance ~0.216 <= 0.5
        final fixed = StudioTypographyLegibilityGuard.ensureLegible(
          const TextStyle(fontSize: 9.0, color: Color(0xFF888888)),
          background: midTone,
        );
        expect(fixed.fontSize, 10.0);
        expect(fixed.color, Colors.white);
      },
    );
  });

  group('UX-004 StudioThemeVisualAudit.coreThemes', () {
    test(
      'includes DaylightHighContrastTokens.sunlightStudio and all core themes pass WCAG AA',
      () {
        expect(
          StudioThemeVisualAudit.coreThemes,
          contains(DaylightHighContrastTokens.sunlightStudio),
        );

        for (final theme in StudioThemeVisualAudit.coreThemes) {
          for (final bg in <Color>[
            theme.panelBackground,
            theme.canvasBackground,
            theme.elevatedSurface,
          ]) {
            final primaryRatio = StudioThemeVisualAudit.contrastRatio(
              theme.textPrimary,
              bg,
            );
            final secondaryRatio = StudioThemeVisualAudit.contrastRatio(
              theme.textSecondary,
              bg,
            );
            expect(
              primaryRatio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${theme.id} textPrimary failed WCAG AA on $bg ($primaryRatio)',
            );
            expect(
              secondaryRatio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${theme.id} textSecondary failed WCAG AA on $bg ($secondaryRatio)',
            );

            final guardedMuted = StudioTypographyLegibilityGuard.ensureLegible(
              TextStyle(fontSize: 9.0, color: theme.textMuted),
              background: bg,
            );
            expect(guardedMuted.fontSize, greaterThanOrEqualTo(10.0));
            expect(
              StudioThemeVisualAudit.contrastRatio(guardedMuted.color!, bg),
              greaterThanOrEqualTo(4.5),
              reason: '${theme.id} guarded textMuted failed WCAG AA on $bg',
            );
          }
        }
      },
    );

    test('sunlightStudio achieves WCAG AAA contrast for primary text', () {
      const t = DaylightHighContrastTokens.sunlightStudio;
      expect(
        StudioThemeVisualAudit.contrastRatio(t.textPrimary, t.panelBackground),
        greaterThanOrEqualTo(7.0),
      );
      expect(
        StudioThemeVisualAudit.contrastRatio(t.textPrimary, t.canvasBackground),
        greaterThanOrEqualTo(7.0),
      );
    });
  });
}
