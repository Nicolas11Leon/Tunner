import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/slur_tie_bezier_solver.dart';
import 'package:tunner/features/sheet_music/presentation/slur_tie_bezier_painter.dart';

void main() {
  group('SlurTieBezierSolver (NOTATION-05)', () {
    test('places ties on the notehead side opposite the stem', () {
      const n1 = SlurNoteAnchor(
        x: 60,
        noteheadY: 100,
        stemUp: true,
        stemTipY: 65,
      );
      const n2 = SlurNoteAnchor(
        x: 110,
        noteheadY: 100,
        stemUp: true,
        stemTipY: 65,
      );

      final tie = SlurTieBezierSolver.solveTie(start: n1, end: n2);
      expect(tie.placedAbove, isFalse);
      expect(tie.evaluateOuter(0.5).dy, greaterThan(100));
    });

    test(
      'lifts slur Bézier curve to avoid intermediate stem/notehead collisions',
      () {
        const start = SlurNoteAnchor(
          x: 40,
          noteheadY: 100,
          stemUp: false,
          stemTipY: 135,
        );
        const end = SlurNoteAnchor(
          x: 200,
          noteheadY: 100,
          stemUp: false,
          stemTipY: 135,
        );
        const tallMidObstacle = SlurObstacleBox(x: 120, minY: 50, maxY: 100);

        final slur = SlurTieBezierSolver.solveSlur(
          start: start,
          end: end,
          obstacles: const [tallMidObstacle],
        );

        expect(slur.placedAbove, isTrue);
        // Midpoint must clear minY (50) above the obstacle.
        expect(slur.evaluateOuter(0.5).dy, lessThan(50.0));
      },
    );

    testWidgets('SlurTieBezierPainter paints tapered ribbon paths cleanly', (
      tester,
    ) async {
      final slur = SlurTieBezierSolver.solveSlur(
        start: const SlurNoteAnchor(
          x: 20,
          noteheadY: 80,
          stemUp: false,
          stemTipY: 115,
        ),
        end: const SlurNoteAnchor(
          x: 160,
          noteheadY: 80,
          stemUp: false,
          stemTipY: 115,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(200, 140),
              painter: SlurTieBezierPainter(
                curves: [slur],
                color: Colors.white,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
