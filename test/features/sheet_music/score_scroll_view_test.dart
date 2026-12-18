import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/score_scroll_view_layout.dart';
import 'package:tunner/features/sheet_music/presentation/score_continuous_scroll_bar.dart';

void main() {
  group('ScoreScrollViewLayout (NOTATION-06)', () {
    test('computes continuous playhead X and auto-follow scroll offset', () {
      final layout = ScoreScrollViewLayout.compute(
        measureCount: 16,
        mode: ScoreViewMode.continuousScrollView,
        measureWidth: 180.0,
        leadingClefMargin: 48.0,
      );

      expect(layout.spans.length, 16);
      expect(layout.playheadX(measureIndex: 0, measureFraction: 0.0), 48.0);
      expect(layout.playheadX(measureIndex: 1, measureFraction: 0.5), 318.0);

      final offset = layout.targetScrollOffset(
        measureIndex: 6,
        measureFraction: 0.0,
        viewportWidth: 600.0,
      );
      // Measure 6 starts at 48 + 6*180 = 1128; 1128 - 600*0.30 = 948
      expect(offset, closeTo(948.0, 1e-6));
    });
  });

  group('ScoreContinuousScrollView (NOTATION-06)', () {
    testWidgets('switches between Scroll View and Page View', (tester) async {
      ScoreViewMode? lastMode;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: ScoreContinuousScrollView(
                measureCount: 8,
                activeMeasureIndex: 2,
                onModeChanged: (m) => lastMode = m,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Vista Continua (Scroll View)'), findsOneWidget);
      await tester.tap(find.text('Página'));
      await tester.pump();
      expect(lastMode, ScoreViewMode.pageView);
      expect(find.text('Vista por Páginas (Page View)'), findsOneWidget);
    });
  });
}
