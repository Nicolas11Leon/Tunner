import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/presentation/adsr_envelope_module.dart';

void main() {
  group('AdsrEnvelopeModule (MODULAR-02)', () {
    test(
      'transitions through Attack -> Decay -> Sustain -> Release -> Idle',
      () {
        final env = AdsrEnvelopeModule(
          attackSeconds: 0.1,
          decaySeconds: 0.2,
          sustainLevel: 0.5,
          releaseSeconds: 0.1,
        );

        expect(env.stage, AdsrStage.idle);
        env.noteOn();
        expect(env.step(0.05), closeTo(0.5, 1e-6));
        expect(env.step(0.06), 1.0);
        expect(env.stage, AdsrStage.decay);

        expect(env.step(0.25), 0.5);
        expect(env.stage, AdsrStage.sustain);

        env.noteOff();
        expect(env.step(0.15), 0.0);
        expect(env.stage, AdsrStage.idle);
      },
    );

    testWidgets('AdsrCurvePainter renders envelope curve cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: Size(200, 80),
              painter: AdsrCurvePainter(
                attackSeconds: 0.1,
                decaySeconds: 0.2,
                sustainLevel: 0.6,
                releaseSeconds: 0.3,
                lineColor: Colors.cyan,
                fillColor: Colors.black12,
              ),
            ),
          ),
        ),
      );
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
