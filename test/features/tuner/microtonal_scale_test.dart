import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/tuner/domain/microtonal_scale_entity.dart';
import 'package:tunner/features/tuner/presentation/modals/microtonal_scale_modal.dart';

void main() {
  group('MicrotonalScale (TUNER-05)', () {
    test('builds 12+ division scales and round-trips through JSON', () {
      final scale = MicrotonalScale.equalDivisions(
        id: '24_edo_custom',
        name: '24-EDO Maqam',
        divisions: 24,
      );
      expect(scale.divisionsPerOctave, 24);
      expect(scale.isValid, isTrue);
      expect(scale.degrees[1].centsFromRoot, closeTo(50.0, 1e-6));

      final edited = scale.withDegreeCents(1, 42.5);
      final encoded = edited.toJsonString();
      final decoded = MicrotonalScale.fromJsonString(encoded);
      expect(decoded.id, '24_edo_custom');
      expect(decoded.divisionsPerOctave, 24);
      expect(decoded.degrees[1].centsFromRoot, closeTo(42.5, 1e-6));
    });

    test('matches quarter-tone frequency to nearest 24-EDO degree', () {
      final scale = MicrotonalScaleCatalog.edo24;
      final rootHz = MicrotonalPitchMatcher.c4FromA4(440.0);
      final targetQuarterToneHz = MicrotonalPitchMatcher.frequencyForCents(
        centsFromRoot: 50.0,
        octaveOffset: 0,
        periodCents: 1200.0,
        rootHz: rootHz,
      );

      final match = MicrotonalPitchMatcher.matchFrequency(
        measuredHz: targetQuarterToneHz * 1.001,
        scale: scale,
        rootHz: rootHz,
      );
      expect(match.degree.index, 1);
      expect(match.degree.centsFromRoot, closeTo(50.0, 1e-6));
      expect(match.centsDeviation.abs(), lessThan(2.5));
    });

    test('rejects invalid JSON with fewer than 12 divisions', () {
      expect(
        () => MicrotonalScale.fromJsonString(
          '{"id":"bad","name":"Bad","degrees":[{"index":0,"label":"D1","centsFromRoot":0}]}',
        ),
        throwsFormatException,
      );
    });
  });

  group('MicrotonalScaleModal (TUNER-05)', () {
    testWidgets('renders presets and applies updated custom scale', (
      tester,
    ) async {
      MicrotonalScale? applied;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: MicrotonalScaleModal(
                initialScale: MicrotonalScaleCatalog.edo19,
                onScaleApplied: (s) => applied = s,
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('19 div/oct'), findsOneWidget);
      await tester.tap(find.text('24-EDO'));
      await tester.pump();
      expect(find.textContaining('24 div/oct'), findsOneWidget);

      await tester.tap(find.text('Aplicar Escala'));
      await tester.pump();
      expect(applied?.divisionsPerOctave, 24);
    });
  });
}
