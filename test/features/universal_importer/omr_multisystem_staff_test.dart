import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/vector_omr_engine.dart';

import 'pdf_fixture_builder.dart';

void main() {
  group('AUD-060 multi-system OMR local staff normalization', () {
    const engine = VectorOmrEngine();
    const parser = PdfScoreParser();

    List<OmrLine> staffLines(
      double bottomY, {
      double startX = 50,
      double endX = 450,
    }) => [
      for (var i = 0; i < 5; i++)
        OmrLine(
          x1: startX,
          y1: bottomY + i * 10.0,
          x2: endX,
          y2: bottomY + i * 10.0,
        ),
    ];

    String pdfStaffLines(
      double bottomY, {
      double startX = 50,
      double endX = 450,
    }) {
      final buffer = StringBuffer();
      for (var i = 0; i < 5; i++) {
        final y = bottomY + i * 10.0;
        buffer.writeln('$startX $y m $endX $y l S');
      }
      return buffer.toString();
    }

    test(
      'VectorOmrEngine keeps staff == 1 and staffCount == 1 across vertical single-staff systems',
      () {
        // System 1 (top, higher Y in PDF coordinates): y = 300..340
        // System 2 (bottom, lower Y in PDF coordinates): y = 100..140
        final lines = <OmrLine>[
          ...staffLines(300),
          const OmrLine(x1: 250, y1: 300, x2: 250, y2: 340),
          const OmrLine(x1: 450, y1: 300, x2: 450, y2: 340),
          ...staffLines(100),
          const OmrLine(x1: 250, y1: 100, x2: 250, y2: 140),
          const OmrLine(x1: 450, y1: 100, x2: 450, y2: 140),
        ];
        const rects = <OmrRect>[
          // System 1 notes
          OmrRect(x: 110, y: 306, width: 8, height: 8),
          OmrRect(x: 310, y: 316, width: 8, height: 8),
          // System 2 notes
          OmrRect(x: 110, y: 106, width: 8, height: 8),
          OmrRect(x: 310, y: 116, width: 8, height: 8),
        ];

        final result = engine.analyzeGeometricElements(
          lines: lines,
          rects: rects,
          title: 'Multi-system Single Staff',
        );
        final score = result.score;

        expect(score.staffCount, equals(1));
        expect(score.measures, hasLength(4));

        for (final measure in score.measures) {
          expect(measure.staffClefs.keys, equals([1]));
          for (final note in measure.notes) {
            expect(note.staff, equals(1));
          }
        }

        final sounding = score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();
        expect(sounding, hasLength(4));
        expect(sounding.every((n) => n.staff == 1), isTrue);
      },
    );

    test(
      'VectorOmrEngine normalizes staff to 1..2 and staffCount == 2 across vertical grand-staff systems',
      () {
        // System 1 (top grand staff): upper y = 370..410, lower y = 300..340, connected at x=50 and x=250 and x=450
        // System 2 (bottom grand staff): upper y = 170..210, lower y = 100..140, connected at x=50 and x=250 and x=450
        final lines = <OmrLine>[
          ...staffLines(370),
          ...staffLines(300),
          const OmrLine(x1: 50, y1: 300, x2: 50, y2: 410),
          const OmrLine(x1: 250, y1: 300, x2: 250, y2: 410),
          const OmrLine(x1: 450, y1: 300, x2: 450, y2: 410),
          ...staffLines(170),
          ...staffLines(100),
          const OmrLine(x1: 50, y1: 100, x2: 50, y2: 210),
          const OmrLine(x1: 250, y1: 100, x2: 250, y2: 210),
          const OmrLine(x1: 450, y1: 100, x2: 450, y2: 210),
        ];
        const rects = <OmrRect>[
          // System 1, measure 1 (upper & lower)
          OmrRect(x: 110, y: 376, width: 8, height: 8),
          OmrRect(x: 110, y: 306, width: 8, height: 8),
          // System 1, measure 2 (upper & lower)
          OmrRect(x: 310, y: 386, width: 8, height: 8),
          OmrRect(x: 310, y: 316, width: 8, height: 8),
          // System 2, measure 3 (upper & lower)
          OmrRect(x: 110, y: 176, width: 8, height: 8),
          OmrRect(x: 110, y: 106, width: 8, height: 8),
          // System 2, measure 4 (upper & lower)
          OmrRect(x: 310, y: 186, width: 8, height: 8),
          OmrRect(x: 310, y: 116, width: 8, height: 8),
        ];

        final result = engine.analyzeGeometricElements(
          lines: lines,
          rects: rects,
          title: 'Multi-system Grand Staff',
        );
        final score = result.score;

        expect(score.staffCount, equals(2));
        expect(score.measures, hasLength(4));

        for (final measure in score.measures) {
          expect(measure.staffClefs.keys.toSet(), equals({1, 2}));
          final sounding = measure.notes.where((n) => !n.isRest).toList();
          expect(sounding.map((n) => n.staff).toSet(), equals({1, 2}));
          for (final note in measure.notes) {
            expect(note.staff, inInclusiveRange(1, score.staffCount));
          }
        }
      },
    );

    test(
      'PdfScoreParser preserves staff == 1 and staffCount == 1 for multi-system single-staff PDF',
      () async {
        final drawing = StringBuffer()
          ..write(pdfStaffLines(300))
          ..writeln('250 300 m 250 340 l S')
          ..writeln('450 300 m 450 340 l S')
          ..writeln('110 306 8 8 re f')
          ..writeln('310 316 8 8 re f')
          ..write(pdfStaffLines(100))
          ..writeln('250 100 m 250 140 l S')
          ..writeln('450 100 m 450 140 l S')
          ..writeln('110 106 8 8 re f')
          ..writeln('310 116 8 8 re f');

        final result = await parser.parseScoreData(
          bytes: staffPdf(drawing.toString(), title: 'PDF Single Staff'),
          fileName: 'single_multisystem.pdf',
        );
        final score = result.package.score;

        expect(score.staffCount, equals(1));
        expect(score.measures, hasLength(4));
        for (final measure in score.measures) {
          expect(measure.staffClefs.keys, equals([1]));
          for (final note in measure.notes) {
            expect(note.staff, inInclusiveRange(1, score.staffCount));
          }
        }
      },
    );

    test(
      'PdfScoreParser propagates staffCount == 2 and local staff 1..2 for multi-system grand-staff PDF',
      () async {
        final drawing = StringBuffer()
          ..write(pdfStaffLines(370))
          ..write(pdfStaffLines(300))
          ..writeln('50 300 m 50 410 l S')
          ..writeln('250 300 m 250 410 l S')
          ..writeln('450 300 m 450 410 l S')
          ..writeln('110 376 8 8 re f')
          ..writeln('110 306 8 8 re f')
          ..writeln('310 386 8 8 re f')
          ..writeln('310 316 8 8 re f')
          ..write(pdfStaffLines(170))
          ..write(pdfStaffLines(100))
          ..writeln('50 100 m 50 210 l S')
          ..writeln('250 100 m 250 210 l S')
          ..writeln('450 100 m 450 210 l S')
          ..writeln('110 176 8 8 re f')
          ..writeln('110 106 8 8 re f')
          ..writeln('310 186 8 8 re f')
          ..writeln('310 116 8 8 re f');

        final result = await parser.parseScoreData(
          bytes: staffPdf(drawing.toString(), title: 'PDF Grand Staff'),
          fileName: 'grand_multisystem.pdf',
        );
        final score = result.package.score;

        expect(score.staffCount, equals(2));
        expect(score.measures, hasLength(4));
        for (final measure in score.measures) {
          expect(measure.staffClefs.keys.toSet(), equals({1, 2}));
          final sounding = measure.notes.where((n) => !n.isRest).toList();
          expect(sounding.map((n) => n.staff).toSet(), equals({1, 2}));
          for (final note in measure.notes) {
            expect(note.staff, inInclusiveRange(1, score.staffCount));
          }
        }
      },
    );
  });
}
