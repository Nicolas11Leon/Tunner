import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_pdf_reader/dart_pdf_reader.dart' as pdf;
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';

import 'package:tunner/features/universal_importer/domain/pdf_import_options.dart';

import 'pdf_fixture_builder.dart';

const staffDrawing = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
100 100 10 10 re f
''';

/// ISO 32000-1 sections 7.5.7 and 7.5.8. Both the page and its parent
/// are stored inside a Flate-compressed object stream. No classic xref exists.
Uint8List _modernPdf({bool pngPredictor = false}) {
  final bytes = BytesBuilder()..add(ascii.encode('%PDF-1.7\n'));
  final offsets = <int, int>{};
  void object(int id, String body) {
    offsets[id] = bytes.length;
    bytes.add(latin1.encode('$id 0 obj\n$body\nendobj\n'));
  }

  object(1, '<< /Type /Catalog /Pages 2 0 R >>');
  const parent =
      '<< /Type /Pages /Kids [3 0 R] /Count 1 /Resources << /ProcSet [/PDF] >> /MediaBox [0 0 500 400] >>';
  const page = '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>';
  final prefix = '2 0 3 ${parent.length + 1} ';
  object(4, pdfStream(staffDrawing, compress: true));
  final objects = ZLibEncoder().encode(ascii.encode('$prefix$parent $page'));
  object(
    5,
    '<< /Type /ObjStm /N 2 /First ${prefix.length} /Filter /FlateDecode /Length ${objects.length} >>\nstream\n${latin1.decode(objects)}\nendstream',
  );
  final xref = bytes.length;
  offsets[6] = xref;
  final table = BytesBuilder();
  void entry(int type, int field2, int field3) {
    final fields = ByteData(7)
      ..setUint8(0, type)
      ..setUint32(1, field2)
      ..setUint16(5, field3);
    table.add(fields.buffer.asUint8List());
  }

  entry(0, 0, 65535);
  entry(1, offsets[1]!, 0);
  entry(2, 5, 0);
  entry(2, 5, 1);
  for (final id in [4, 5, 6]) {
    entry(1, offsets[id]!, 0);
  }
  final rows = table.takeBytes();
  final predictor = pngPredictor
      ? '/DecodeParms << /Predictor 12 /Columns 7 >>'
      : '';
  final index = ZLibEncoder().encode(
    pngPredictor
        ? [
            for (var i = 0; i < rows.length; i += 7) ...[
              0,
              ...rows.sublist(i, i + 7),
            ],
          ]
        : rows,
  );
  object(
    6,
    '<< /Type /XRef /Size 7 /Root 1 0 R /W [1 4 2] /Filter /FlateDecode $predictor /Length ${index.length} >>\nstream\n${latin1.decode(index)}\nendstream',
  );
  bytes.add(ascii.encode('startxref\n$xref\n%%EOF\n'));
  return bytes.takeBytes();
}

void main() {
  final perStream = throwsA(
    isA<FormatException>().having(
      (error) => error.message,
      'límite',
      contains('por stream'),
    ),
  );
  final aggregate = throwsA(
    isA<FormatException>().having(
      (error) => error.message,
      'límite',
      contains('Presupuesto acumulado'),
    ),
  );

  test('checks the xref quota before resolving the page catalog', () async {
    final bytes = pdf.ByteStream(
      _modernPdf(),
      budget: pdf.PdfReadBudget(maxStreamBytes: 48, maxTotalBytes: 4096),
    );
    await expectLater(pdf.PDFParser(bytes).parse(), perStream);
  });

  test(
    'checks ObjStm quota while resolving the compressed page tree',
    () async {
      final bytes = pdf.ByteStream(
        _modernPdf(),
        budget: pdf.PdfReadBudget(maxStreamBytes: 49, maxTotalBytes: 4096),
      );
      final document = await pdf.PDFParser(bytes).parse();
      final catalog = await document.catalog;
      await expectLater(catalog.getPages(), perStream);
    },
  );

  test(
    'the xref and object container consume the same document quota',
    () async {
      final bytes = pdf.ByteStream(
        _modernPdf(),
        budget: pdf.PdfReadBudget(maxStreamBytes: 1024, maxTotalBytes: 190),
      );
      final document = await pdf.PDFParser(bytes).parse();
      final catalog = await document.catalog;
      await expectLater(catalog.getPages(), aggregate);
    },
  );

  test('the index rejects more entries than its object budget', () async {
    final bytes = pdf.ByteStream(
      _modernPdf(),
      budget: pdf.PdfReadBudget(
        maxStreamBytes: 1024,
        maxTotalBytes: 4096,
        maxObjects: 6,
      ),
    );
    await expectLater(
      pdf.PDFParser(bytes).parse(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'límite',
          contains('entradas'),
        ),
      ),
    );
  });

  test('reads PNG-predicted cross references', () async {
    final result = await const PdfScoreParser().parseScoreData(
      bytes: _modernPdf(pngPredictor: true),
      fileName: 'score.pdf',
    );
    expect(result.totalNotes, 1);
  });

  test('enforces a structural depth limit on a valid page tree', () async {
    final data = classicPdf([
      '<< /Type /Catalog /Pages 2 0 R >>',
      for (var id = 2; id <= 7; id++)
        '<< /Type /Pages /Kids [${id + 1} 0 R] /Count 1 >>',
      '<< /Type /Page /Parent 7 0 R >>',
    ]);
    final bytes = pdf.ByteStream(
      data,
      budget: pdf.PdfReadBudget(
        maxStreamBytes: 1024,
        maxTotalBytes: 4096,
        maxDepth: 5,
      ),
    );
    final catalog = await (await pdf.PDFParser(bytes).parse()).catalog;
    await expectLater(
      catalog.getPages(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'límite',
          contains('páginas PDF demasiado profundo'),
        ),
      ),
    );
  });

  test(
    'preserves and expands printed repeat signs on their original page',
    () async {
      const signs = '''
180 100 m 180 140 l S
185 100 m 185 140 l S
191 113 4 4 re f
191 123 4 4 re f
350 100 m 350 140 l S
355 100 m 355 140 l S
338 113 4 4 re f
338 123 4 4 re f
240 105 10 10 re f
''';
      final data = staffPdf(staffDrawing + signs);
      const parser = PdfScoreParser();
      final original = (await parser.parseScoreData(
        bytes: data,
        fileName: 'signs.pdf',
      )).package.score.measures;
      final marked = original.singleWhere((m) => m.repeatStart);
      expect(marked.repeatEnd, isTrue);
      expect(marked.sourcePdfPage, 1);
      final expanded = (await parser.parseScoreData(
        bytes: data,
        fileName: 'signs.pdf',
        options: const PdfImportOptions(repeatPolicy: PdfRepeatPolicy.expand),
      )).package.score.measures;
      expect(expanded.length, original.length + 1);
      expect(
        expanded.every(
          (m) => !m.repeatStart && !m.repeatEnd && m.sourcePdfPage == 1,
        ),
        isTrue,
      );
    },
  );

  test(
    'imports page dictionaries from an object stream via a compressed cross-reference stream',
    () async {
      final result = await const PdfScoreParser().parseScoreData(
        bytes: _modernPdf(),
        fileName: 'music.pdf',
      );
      expect(result.totalNotes, 1);
      expect(result.totalMeasures, greaterThan(0));
    },
  );

  test(
    'resolves a classic revision replacing a compressed page dictionary',
    () async {
      final original = _modernPdf();
      final prev = RegExp(
        r'startxref\s+(\d+)',
      ).firstMatch(latin1.decode(original))![1]!;
      // The latest page /Rotate must win when resolving the old parent also
      // reads the ObjStm that contained the original page.
      const revision =
          '3 0 obj\n<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Rotate 90 >>\nendobj\n';
      final offset = original.length;
      final bytes = Uint8List.fromList([
        ...original,
        ...ascii.encode(
          '${revision}xref\n3 1\n${offset.toString().padLeft(10, "0")} 00000 n \ntrailer\n<< /Size 7 /Root 1 0 R /Prev $prev >>\nstartxref\n${offset + revision.length}\n%%EOF\n',
        ),
      ]);
      final doc = await pdf.PDFParser(
        pdf.ByteStream(
          bytes,
          budget: pdf.PdfReadBudget(maxStreamBytes: 512, maxTotalBytes: 1024),
        ),
      ).parse();
      final pages = await (await doc.catalog).getPages();
      expect(
        pages.getPageAtIndex(0).dictionary[const pdf.PDFName('Rotate')],
        const pdf.PDFNumber(90),
      );
    },
  );

  test(
    'selects the current page program after an incremental revision',
    () async {
      final original = staffPdf('q Q');
      final previous = RegExp(
        r'startxref\s+(\d+)',
      ).firstMatch(latin1.decode(original))![1]!;
      final revision = '4 0 obj\n${pdfStream(staffDrawing)}\nendobj\n';
      final offset = original.length;
      final xref = offset + revision.length;
      final document = Uint8List.fromList([
        ...original,
        ...latin1.encode(
          '${revision}xref\n4 1\n${offset.toString().padLeft(10, "0")} 00000 n \ntrailer\n<< /Size 5 /Root 1 0 R /Prev $previous >>\nstartxref\n$xref\n%%EOF\n',
        ),
      ]);
      final result = await const PdfScoreParser().parseScoreData(
        bytes: document,
        fileName: 'updated.pdf',
      );
      expect(result.totalNotes, 1);
    },
  );

  test(
    'imports a staff in a Form XObject bound in inherited page resources',
    () async {
      final data = classicPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 500 400] /Resources << /XObject << /Staff 5 0 R >> >> >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        pdfStream('/Staff Do'),
        pdfStream(staffDrawing).replaceFirst(
          '<<',
          '<< /Type /XObject /Subtype /Form /BBox [0 0 500 400] /Matrix [1 0 0 1 0 0]',
        ),
      ]);
      final result = await const PdfScoreParser().parseScoreData(
        bytes: data,
        fileName: 'forms.pdf',
      );
      expect(result.totalNotes, 1);
      expect(result.package.score.measures.first.sourcePdfPage, 1);
    },
  );

  test('applies the per-stream limit while inflating page content', () async {
    const parser = PdfScoreParser(maxStreamDecompressedBytes: 32);
    await expectLater(
      parser.parseScoreData(
        bytes: staffPdf(staffDrawing, compress: true),
        fileName: 'score.pdf',
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'diagnóstico',
          contains('por stream'),
        ),
      ),
    );
  });
}
