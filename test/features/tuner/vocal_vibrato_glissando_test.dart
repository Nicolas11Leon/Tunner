import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/tuner/domain/vocal_vibrato_glissando_analyzer.dart';
import 'package:tunner/features/tuner/presentation/widgets/vocal_vibrato_practice_card.dart';

void main() {
  group('VocalVibratoGlissandoAnalyzer (TUNER-13)', () {
    test('measures vibrato rate in Hz and extent in cents', () {
      const rateHz = 6.0;
      const depthCents = 45.0;
      final samples = List<VocalPitchSample>.generate(90, (i) {
        final ms = i * 16;
        final t = ms / 1000.0;
        final cents = depthCents * math.sin(2 * math.pi * rateHz * t);
        final hz = 440.0 * math.pow(2.0, cents / 1200.0);
        return VocalPitchSample(timestampMs: ms, frequencyHz: hz);
      });

      final result = VocalVibratoGlissandoAnalyzer.analyze(samples);
      expect(result.isVibratoDetected, isTrue);
      expect(result.vibratoRateHz, closeTo(6.0, 0.6));
      expect(result.vibratoExtentCents, closeTo(45.0, 5.0));
      expect(result.isGlissandoDetected, isFalse);
    });

    test('detects melodic glissando slope in cents/sec', () {
      final samples = List<VocalPitchSample>.generate(50, (i) {
        final ms = i * 20;
        final t = ms / 1000.0;
        final cents = 400.0 * t;
        final hz = 440.0 * math.pow(2.0, cents / 1200.0);
        return VocalPitchSample(timestampMs: ms, frequencyHz: hz);
      });

      final result = VocalVibratoGlissandoAnalyzer.analyze(samples);
      expect(result.isGlissandoDetected, isTrue);
      expect(result.glissandoSlopeCentsPerSec, closeTo(400.0, 10.0));
    });
  });

  group('VocalVibratoPracticeCard (TUNER-13)', () {
    testWidgets('renders vibrato rate, extent, and glissando metrics', (
      tester,
    ) async {
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: const MaterialApp(
            home: Scaffold(
              body: VocalVibratoPracticeCard(
                analysis: VibratoAnalysisResult(
                  vibratoRateHz: 5.8,
                  vibratoExtentCents: 38.0,
                  isVibratoDetected: true,
                  glissandoSlopeCentsPerSec: 250.0,
                  isGlissandoDetected: true,
                  meanCentsFromA4: 0.0,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('5.8 Hz'), findsOneWidget);
      expect(find.text('±38 c'), findsOneWidget);
      expect(find.text('+250 c/s'), findsOneWidget);
    });
  });
}
