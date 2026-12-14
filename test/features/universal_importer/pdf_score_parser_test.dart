import 'dart:convert';
import 'dart:typed_data';
import 'pdf_fixture_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';

void main() {
  group('PdfScoreParser Tests', () {
    const parser = PdfScoreParser();

    // Helper para generar PDFs de prueba válidos sintéticamente
    Uint8List generateTestPdf({
      required String streamContent,
      String? title,
      bool compressFlate = false,
    }) {
      return staffPdf(streamContent, title: title, compress: compressFlate);
    }

    test(
      'canParse correctly detects .pdf extension and magic byte signature',
      () {
        expect(parser.canParse('score.pdf', Uint8List(0)), isTrue);
        expect(parser.canParse('SCORE.PDF', Uint8List(0)), isTrue);
        expect(
          parser.canParse(
            'document.bin',
            Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D]),
          ),
          isTrue,
        );
        expect(
          parser.canParse(
            'song.mid',
            Uint8List.fromList([0x4D, 0x54, 0x68, 0x64]),
          ),
          isFalse,
        );
      },
    );

    test(
      'parseScoreData extracts uncompressed vector drawing streams and builds score',
      () async {
        const drawing = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
450 100 m 450 140 l S
96 96 8 8 re f
196 106 8 8 re f
296 116 8 8 re f
396 126 8 8 re f
''';

        final pdfBytes = generateTestPdf(
          streamContent: drawing,
          title: 'Estudio de Beethoven',
        );

        final result = await parser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'beethoven.pdf',
        );

        expect(result.format, equals('PDF (Vector OMR)'));
        expect(result.package.title, equals('Estudio de Beethoven'));
        expect(result.totalMeasures, greaterThanOrEqualTo(2));
        expect(result.totalNotes, greaterThan(0));
        expect(result.package.tracks, isNotEmpty);
        expect(result.package.tracks.first.title, equals('Partitura OMR'));
      },
    );

    test(
      'parseScoreData extracts and decompresses FlateDecode (zlib) streams',
      () async {
        const drawing = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
100 100 10 10 re f
300 120 10 10 re f
''';

        final pdfBytes = generateTestPdf(
          streamContent: drawing,
          title: 'Pieza Comprimida Flate',
          compressFlate: true,
        );

        final result = await parser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'flate_score.pdf',
        );

        expect(result.format, equals('PDF (Vector OMR)'));
        expect(result.package.title, equals('Pieza Comprimida Flate'));
        expect(result.totalMeasures, greaterThanOrEqualTo(1));
      },
    );

    test(
      'ignores PDF comments, strings, dictionaries, hex strings and arrays before OMR',
      () async {
        const drawing = r'''
% fake geometry in a comment must not reach OMR: 900 900 m 950 950 l S
(fake nested (geometry) and escaped \( delimiters\) \n\r\t) Tj
<< /Example << /Path (900 900 m 950 950 l S) >> >>
<39303020393030206D>
[900 900] /ResourceName
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
450 100 m 450 140 l S
96 96 8 8 re f
196 106 8 8 re f
296 116 8 8 re f
396 126 8 8 re f
''';

        final result = await parser.parseScoreData(
          bytes: generateTestPdf(streamContent: drawing),
          fileName: 'pdf_tokens.pdf',
        );

        expect(result.totalMeasures, greaterThanOrEqualTo(2));
        expect(result.totalNotes, greaterThan(0));
        expect(result.warnings, isEmpty);
      },
    );

    test(
      'graphics state and cubic path operators preserve a valid score',
      () async {
        const drawing = '''
q
1 0 0 1 0 0 cm
620 40 l S
620 50 630 50 640 50 c S
650 50 660 50 v S
670 50 680 50 y S
BT
/F1 12 Tf
14 TL
1 0 0 1 10 20 Tm
(Header) Tj
5 -5 Td (First line) '
0 -12 TD (Second line) "
[(Part) 20 (itura)] TJ
T* (Final line) Tj
ET
10 10 m 20 20 l S
30 30 m 35 35 40 35 45 30 c S
50 30 m 55 35 60 35 65 30 v S
70 30 m 75 35 80 30 85 30 y S
90 30 m 95 30 l h s
100 30 5 5 re B
0 0 m 10 0 l 10 10 l b*
0 0 m 12 0 l 12 12 l b
0 0 m 12 12 l n
Q
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
450 100 m 450 140 l S
96 96 8 8 re f
196 106 8 8 re f
296 116 8 8 re f
396 126 8 8 re f
700 20 m 705 25 l
''';

        final result = await parser.parseScoreData(
          bytes: generateTestPdf(streamContent: drawing),
          fileName: 'pdf_graphics_operators.pdf',
        );

        expect(result.totalMeasures, greaterThanOrEqualTo(2));
        expect(result.totalNotes, greaterThan(0));
      },
    );

    test(
      'Throws FormatException for empty bytes or invalid non-PDF stream',
      () async {
        expect(
          () =>
              parser.parseScoreData(bytes: Uint8List(0), fileName: 'empty.pdf'),
          throwsA(isA<FormatException>()),
        );

        final invalidBytes = Uint8List.fromList(
          utf8.encode('Hello World this is not a PDF'),
        );
        expect(
          () => parser.parseScoreData(
            bytes: invalidBytes,
            fileName: 'corrupt.pdf',
          ),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'UniversalScoreImporterService delegates PDF files seamlessly',
      () async {
        const importer = UniversalScoreImporterService();
        const drawing = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
100 100 8 8 re f
''';

        final pdfBytes = generateTestPdf(
          streamContent: drawing,
          title: 'Servicio Universal PDF',
        );

        expect(importer.canParse('test.pdf', pdfBytes), isTrue);

        final result = await importer.parseScoreData(
          bytes: pdfBytes,
          fileName: 'test.pdf',
        );

        expect(result.format, equals('PDF (Vector OMR)'));
        expect(result.package.title, equals('Servicio Universal PDF'));
      },
    );
  });
}
