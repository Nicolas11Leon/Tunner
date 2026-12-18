import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/print_preview_config.dart';
import 'package:tunner/features/sheet_music/presentation/modals/score_print_preview_modal.dart';

void main() {
  group('PrintPreviewLayoutCalculator (NOTATION-19)', () {
    test(
      'recomputes pages when changing paper size and rastral staff scale',
      () {
        final compactA4 = PrintPreviewLayoutCalculator.compute(
          measureCount: 64,
          paperSize: PrintPaperSize.a4,
          staffSpacePt: 6.0,
        );
        final largeLetter = PrintPreviewLayoutCalculator.compute(
          measureCount: 64,
          paperSize: PrintPaperSize.letter,
          staffSpacePt: 10.5,
        );

        expect(largeLetter.totalPages, greaterThan(compactA4.totalPages));
        expect(
          compactA4.measuresPerSystem,
          greaterThanOrEqualTo(largeLetter.measuresPerSystem),
        );
      },
    );
  });

  group('ScorePrintPreviewModal (NOTATION-19)', () {
    testWidgets('switches paper size and confirms print summary', (
      tester,
    ) async {
      PrintPreviewSummary? confirmed;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: ScorePrintPreviewModal(
                title: 'Estudio Op. 10',
                measureCount: 48,
                onConfirmPrint: (s) => confirmed = s,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text(PrintPaperSize.letter.label));
      await tester.pump();
      await tester.tap(find.text('Exportar PDF'));
      await tester.pump();

      expect(confirmed, isNotNull);
      expect(confirmed!.paperSize, PrintPaperSize.letter);
    });
  });
}
