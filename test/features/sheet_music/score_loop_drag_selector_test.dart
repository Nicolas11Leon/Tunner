import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/score_loop_drag_selector.dart';
import 'package:tunner/features/sheet_music/presentation/score_loop_drag_overlay.dart';

void main() {
  group('ScoreLoopDragSession (NOTATION-18)', () {
    test('normalizes forward and backward horizontal measure drags', () {
      final session = ScoreLoopDragSession();
      session.beginDrag(150, measureWidth: 50, measureCount: 8); // measure 3
      session.updateDrag(60, measureWidth: 50, measureCount: 8); // measure 1
      final range = session.endDrag();

      expect(range, isNotNull);
      expect(range!.startMeasureIndex, 1);
      expect(range.endMeasureIndex, 3);
      expect(range.measureCount, 3);
    });
  });

  group('ScoreLoopDragBar (NOTATION-18)', () {
    testWidgets('dragging across measures commits A-B loop range', (
      tester,
    ) async {
      int? loopStart;
      int? loopEnd;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: ScoreLoopDragBar(
                measureCount: 6,
                measureWidth: 50.0,
                onLoopSelected: (s, e) {
                  loopStart = s;
                  loopEnd = e;
                },
              ),
            ),
          ),
        ),
      );

      final surface = find.byKey(const ValueKey('score_loop_drag_surface'));
      final topLeft = tester.getTopLeft(surface);
      await tester.dragFrom(
        topLeft + const Offset(75, 16), // measure 1 (50..100)
        const Offset(150, 0), // -> x=225 => measure 4 (200..250)
      );
      await tester.pump();

      expect(loopStart, 1);
      expect(loopEnd, 4);
      expect(find.text('Bucle A-B: C.2 - C.5'), findsOneWidget);
    });

    testWidgets(
      'Invalidates loop range when measureCount shrinks or external range is cleared (TF-PT01)',
      (tester) async {
        var clearedCalls = 0;
        var currentMeasures = 6;
        ScoreMeasureLoopRange? currentRange = const ScoreMeasureLoopRange(
          startMeasureIndex: 1,
          endMeasureIndex: 4,
        );

        late StateSetter setHostState;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return ScoreLoopDragBar(
                    measureCount: currentMeasures,
                    initialRange: currentRange,
                    onLoopCleared: () => clearedCalls++,
                  );
                },
              ),
            ),
          ),
        );

        expect(find.text('Bucle A-B: C.2 - C.5'), findsOneWidget);

        // Shrink measure count to 2 -> range 2..5 is out of bounds and must clear
        setHostState(() => currentMeasures = 2);
        await tester.pumpAndSettle();

        expect(find.text('Bucle A-B: C.2 - C.5'), findsNothing);
        expect(
          find.text('Arrastra sobre los compases para Bucle A-B'),
          findsOneWidget,
        );
        expect(clearedCalls, 1);

        // External range set then cleared
        setHostState(() {
          currentMeasures = 6;
          currentRange = const ScoreMeasureLoopRange(
            startMeasureIndex: 0,
            endMeasureIndex: 2,
          );
        });
        await tester.pump();
        expect(find.text('Bucle A-B: C.1 - C.3'), findsOneWidget);

        setHostState(() => currentRange = null);
        await tester.pump();
        expect(find.text('Bucle A-B: C.1 - C.3'), findsNothing);
      },
    );
  });
}
