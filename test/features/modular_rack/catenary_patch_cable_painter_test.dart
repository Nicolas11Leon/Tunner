import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';
import 'package:tunner/features/modular_rack/presentation/catenary_patch_cable_painter.dart';

void main() {
  test(
    'CatenaryCableGeometry computes sagged control point below endpoints',
    () {
      final ctrl = CatenaryCableGeometry.controlPoint(
        const Offset(0, 10),
        const Offset(200, 30),
        0.2,
      );
      expect(ctrl.dx, closeTo(100, 1e-6));
      expect(ctrl.dy, greaterThan(30));

      final mid = CatenaryCableGeometry.pointAt(
        const Offset(0, 10),
        ctrl,
        const Offset(200, 30),
        0.5,
      );
      expect(mid.dx, closeTo(100, 1e-6));
    },
  );

  testWidgets('CatenaryPatchCableLayer renders inside RepaintBoundary', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 200,
            child: CatenaryPatchCableLayer(
              cables: [
                CatenaryCableSpec(
                  start: const Offset(20, 40),
                  end: const Offset(240, 80),
                  color: StudioDesignTokens.studioObsidian.accentPrimary,
                  signalPhase: 0.35,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(RepaintBoundary), findsWidgets);
    expect(find.byType(CatenaryPatchCableLayer), findsOneWidget);
  });
}
