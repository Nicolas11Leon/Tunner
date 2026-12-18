import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/studio_theme_visual_audit.dart';

void main() {
  test(
    'All core StudioDesignTokens themes meet primary text WCAG AA contrast',
    () {
      for (final theme in StudioThemeVisualAudit.coreThemes) {
        final ratio = StudioThemeVisualAudit.contrastRatio(
          theme.textPrimary,
          theme.panelBackground,
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: 'Theme ${theme.id} failed WCAG AA primary contrast ($ratio)',
        );
      }
    },
  );

  testWidgets('Core themes render surface cards cleanly on desktop & mobile', (
    tester,
  ) async {
    for (final size in const [Size(1280, 720), Size(390, 844)]) {
      await tester.binding.setSurfaceSize(size);
      for (final theme in StudioThemeVisualAudit.coreThemes.take(3)) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: theme.canvasBackground,
              body: Container(
                padding: const EdgeInsets.all(12),
                color: theme.panelBackground,
                child: Text(
                  theme.displayName,
                  style: TextStyle(color: theme.textPrimary),
                ),
              ),
            ),
          ),
        );
        expect(find.text(theme.displayName), findsOneWidget);
      }
    }
    await tester.binding.setSurfaceSize(null);
  });
}
