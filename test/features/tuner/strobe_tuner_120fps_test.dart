import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/tuner/presentation/strobe_tuner_widget.dart';

void main() {
  group('StrobePhaseMath (TUNER-03)', () {
    test(
      'advances phase continuously at 0.1 cent precision and 120 FPS dt',
      () {
        const dt120 = 1.0 / 120.0;
        double phase = 0.0;
        for (int i = 0; i < 120; i++) {
          phase = StrobePhaseMath.advancePhase(
            currentPhase: phase,
            smoothCents: 0.1,
            dtSeconds: dt120,
          );
        }
        const expected = 0.1 * StrobePhaseMath.cyclesPerSecondPerCent * 2 * pi;
        expect(phase, closeTo(expected, 1e-6));
      },
    );

    test('smooths active cents and decays inactive cents safely', () {
      final active = StrobePhaseMath.stepSmoothCents(
        currentCents: 0.0,
        targetCents: 10.0,
        dtSeconds: 1.0 / 120.0,
        isActive: true,
      );
      expect(active, greaterThan(0.0));
      expect(active, lessThan(10.0));

      final decayed = StrobePhaseMath.stepSmoothCents(
        currentCents: 10.0,
        targetCents: 10.0,
        dtSeconds: 0.1,
        isActive: false,
      );
      expect(decayed, closeTo(5.0, 1e-6));

      expect(
        StrobePhaseMath.advancePhase(
          currentPhase: double.nan,
          smoothCents: 5.0,
          dtSeconds: 0.01,
        ),
        closeTo(
          5.0 * StrobePhaseMath.cyclesPerSecondPerCent * 0.01 * 2 * pi,
          1e-6,
        ),
      );
      expect(
        StrobePhaseMath.advancePhase(
          currentPhase: double.nan,
          smoothCents: double.nan,
          dtSeconds: 0.01,
        ),
        0.0,
      );
    });
  });

  group('StrobeTunerWidget (TUNER-03)', () {
    testWidgets('isolates strobe CustomPaint inside RepaintBoundary', (
      tester,
    ) async {
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: const MaterialApp(
            home: Scaffold(
              body: StrobeTunerWidget(
                cents: 0.1,
                frequency: 440.0,
                noteName: 'A4',
                isRecording: true,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 8));

      final customPaints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(StrobeTunerWidget),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(customPaints, isNotEmpty);

      final strobePaintFinder = find.descendant(
        of: find.byType(StrobeTunerWidget),
        matching: find.byType(RepaintBoundary),
      );
      expect(strobePaintFinder, findsOneWidget);
      expect(find.text('+0.1 cents'), findsOneWidget);
    });
  });
}
