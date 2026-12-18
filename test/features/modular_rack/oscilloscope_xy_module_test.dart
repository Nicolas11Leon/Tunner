import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/presentation/oscilloscope_xy_module.dart';

void main() {
  group('OscilloscopeXyModule (MODULAR-08)', () {
    test(
      'computes stereo correlation +1 in-phase, -1 out-of-phase, 0 orthogonal',
      () {
        const a = [1.0, 0.0, -1.0, 0.0];
        const negA = [-1.0, 0.0, 1.0, 0.0];
        const b = [0.0, 1.0, 0.0, -1.0];

        expect(
          OscilloscopeXyMath.computeStereoCorrelation(a, a),
          closeTo(1.0, 1e-6),
        );
        expect(
          OscilloscopeXyMath.computeStereoCorrelation(a, negA),
          closeTo(-1.0, 1e-6),
        );
        expect(
          OscilloscopeXyMath.computeStereoCorrelation(a, b),
          closeTo(0.0, 1e-6),
        );
      },
    );

    testWidgets(
      'OscilloscopeXyPainter paints waveform and XY Lissajous cleanly',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: CustomPaint(
                size: Size(240, 100),
                painter: OscilloscopeXyPainter(
                  leftSamples: [0.0, 0.5, 1.0, 0.5, 0.0, -0.5, -1.0],
                  rightSamples: [0.0, 0.4, 0.8, 0.4, 0.0, -0.4, -0.8],
                  waveColor: Colors.cyan,
                  xyColor: Colors.green,
                  gridColor: Colors.white24,
                ),
              ),
            ),
          ),
        );
        expect(find.byType(CustomPaint), findsWidgets);
      },
    );
  });
}
