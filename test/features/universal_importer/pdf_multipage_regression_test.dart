import 'pdf_fixture_builder.dart';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/pdf_import_options.dart';
import 'package:tunner/features/universal_importer/domain/pdf_repeat_expander.dart';
import 'package:tunner/features/universal_importer/domain/omr_models.dart';
import 'package:tunner/features/universal_importer/domain/omr_repeat_detector.dart';

void main() {
  const staff = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
100 100 10 10 re f
300 120 10 10 re f
''';

  Uint8List buildPdf() => classicPdf([
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [5 0 R 3 0 R 4 0 R] /Count 3 /Resources << >> /MediaBox [0 0 500 400] >>',
    '<< /Type /Page /Parent 2 0 R /Contents [6 0 R 7 0 R] >>',
    '<< /Type /Page /Parent 2 0 R /Contents 8 0 R >>',
    '<< /Type /Page /Parent 2 0 R >>',
    pdfStream(staff.substring(0, staff.lastIndexOf('100 100 10 10'))),
    pdfStream(staff.substring(staff.lastIndexOf('100 100 10 10'))),
    pdfStream(staff.replaceFirst('100 100 10 10', '100 135 10 10')),
  ]);

  test(
    'conserva el orden del árbol, une Contents y omite la portada',
    () async {
      const parser = PdfScoreParser();
      final full = await parser.parseScoreData(
        bytes: buildPdf(),
        fileName: 'score.pdf',
      );
      expect(full.warnings, contains(contains('Página 1')));
      final second = await parser.parseScoreData(
        bytes: buildPdf(),
        fileName: 'score.pdf',
        options: const PdfImportOptions(firstPage: 2, lastPage: 2),
      );
      final third = await parser.parseScoreData(
        bytes: buildPdf(),
        fileName: 'score.pdf',
        options: const PdfImportOptions(firstPage: 3, lastPage: 3),
      );
      List<String> names(HierarchicalScore score) => [
        for (final m in score.measures)
          for (final n in m.notes)
            if (!n.isRest) n.noteName,
      ];
      final firstNotes = names(second.package.score);
      final lastNotes = names(third.package.score);
      expect(firstNotes, hasLength(2));
      expect(firstNotes.first, isNot(lastNotes.first));
      expect(names(full.package.score), [...firstNotes, ...lastNotes]);
    },
  );

  test('selecciona un rango inclusivo de páginas en el parser PDF', () async {
    const parser = PdfScoreParser();
    final result = await parser.parseScoreData(
      bytes: buildPdf(),
      fileName: 'multipagina.pdf',
      options: const PdfImportOptions(firstPage: 2, lastPage: 2),
    );

    expect(result.format, 'PDF (Vector OMR)');
    expect(result.totalMeasures, greaterThan(0));
  });

  test('rechaza un rango fuera del documento como FormatException', () async {
    const parser = PdfScoreParser();
    expect(
      () => parser.parseScoreData(
        bytes: buildPdf(),
        fileName: 'multipagina.pdf',
        options: const PdfImportOptions(firstPage: 4),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('valida límites de páginas 1-based e inclusivos', () {
    const options = PdfImportOptions(firstPage: 2, lastPage: 3);
    expect(() => options.validate(3), returnsNormally);
    expect(
      () => const PdfImportOptions(firstPage: 0).validate(3),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => const PdfImportOptions(firstPage: 3, lastPage: 2).validate(3),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => const PdfImportOptions(lastPage: 4).validate(3),
      throwsA(isA<FormatException>()),
    );
  });

  MeasureEntity measure(
    int index, {
    bool repeatStart = false,
    bool repeatEnd = false,
  }) => MeasureEntity(
    index: index,
    repeatStart: repeatStart,
    repeatEnd: repeatEnd,
    timeSignature: TimeSignature.commonTime44,
    notes: const [],
  );

  test('expande una repetición simple y renumera compases', () {
    final expanded = expandPdfRepeats([
      measure(0, repeatStart: true),
      measure(1, repeatEnd: true),
    ]);

    expect(expanded, hasLength(4));
    expect(expanded.map((m) => m.index), [0, 1, 2, 3]);
    expect(expanded.every((m) => !m.repeatStart && !m.repeatEnd), isTrue);
  });

  test('dos cierres implícitos repiten cada sección una vez', () {
    final score = expandPdfRepeats([
      measure(0),
      measure(1, repeatEnd: true),
      measure(2, repeatEnd: true),
    ]);
    expect(score, hasLength(6));
  });

  test('rechaza repeticiones anidadas o sin cierre', () {
    expect(
      () => expandPdfRepeats([
        measure(0, repeatStart: true),
        measure(1, repeatStart: true, repeatEnd: true),
      ]),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => expandPdfRepeats([measure(0, repeatStart: true)]),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'rechaza una referencia de página ausente o un documento cifrado',
    () async {
      for (final doc in [
        classicPdf(['<< /Type /Catalog /Pages 99 0 R >>']),
        classicPdf([
          '<< /Type /Catalog /Pages 99 0 R >>',
        ], trailerEntries: '/Encrypt 2 0 R'),
      ]) {
        await expectLater(
          const PdfScoreParser().parseScoreData(
            bytes: doc,
            fileName: 'error.pdf',
          ),
          throwsFormatException,
        );
      }
    },
  );

  const staffSystem = StaffSystem(
    lineY: [100, 110, 120, 130, 140],
    staffSpace: 10,
    startX: 50,
    endX: 450,
  );

  List<OmrLine> repeatBars(double left) => [
    OmrLine(x1: left, y1: 100, x2: left, y2: 140),
    OmrLine(x1: left + 10, y1: 100, x2: left + 10, y2: 140),
  ];

  List<OmrRect> repeatDots(double x, {bool filled = true}) => [
    OmrRect(x: x, y: 113, width: 4, height: 4, isFilled: filled),
    OmrRect(x: x, y: 123, width: 4, height: 4, isFilled: filled),
  ];

  test(
    'detecta una barra de repetición hacia adelante por puntos derechos',
    () {
      final marks = const OmrRepeatDetector().detect(
        staffSystem,
        repeatBars(200),
        repeatDots(220),
      );

      expect(marks, hasLength(1));
      expect(marks.single.forward, isTrue);
    },
  );

  test('detecta una barra de repetición hacia atrás por puntos izquierdos', () {
    final marks = const OmrRepeatDetector().detect(
      staffSystem,
      repeatBars(300),
      repeatDots(284),
    );

    expect(marks, hasLength(1));
    expect(marks.single.forward, isFalse);
  });

  test('ignora una sola barra y puntos huecos como repetición', () {
    final detector = const OmrRepeatDetector();
    final oneBar = detector.detect(staffSystem, [
      const OmrLine(x1: 200, y1: 100, x2: 200, y2: 140),
    ], repeatDots(220));
    final hollowDots = detector.detect(
      staffSystem,
      repeatBars(200),
      repeatDots(220, filled: false),
    );

    expect(oneBar, isEmpty);
    expect(hollowDots, isEmpty);
  });
}
