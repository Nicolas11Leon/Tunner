import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pdf_exporter.dart';
import 'package:tunner/features/universal_importer/domain/vector_omr_engine.dart';

/// Canvas bitmap sintetico en memoria para construir el corpus raster OMR de prueba.
class _SyntheticScoreCanvas {
  final int width;
  final int height;
  final Uint8List pixels;

  _SyntheticScoreCanvas(this.width, this.height)
    : pixels = Uint8List(width * height);

  void setPixel(int x, int y, [int value = 255]) {
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    pixels[y * width + x] = value;
  }

  void drawHLine(int x1, int x2, int y, {int thickness = 1}) {
    final lo = x1 < x2 ? x1 : x2;
    final hi = x1 < x2 ? x2 : x1;
    for (int t = 0; t < thickness; t++) {
      final yy = y + t - (thickness ~/ 2);
      for (int x = lo; x <= hi; x++) {
        setPixel(x, yy);
      }
    }
  }

  void drawVLine(int x, int y1, int y2, {int thickness = 1}) {
    final lo = y1 < y2 ? y1 : y2;
    final hi = y1 < y2 ? y2 : y1;
    for (int t = 0; t < thickness; t++) {
      final xx = x + t - (thickness ~/ 2);
      for (int y = lo; y <= hi; y++) {
        setPixel(xx, y);
      }
    }
  }

  void drawLine(int x0, int y0, int x1, int y1, {int thickness = 1}) {
    int dx = (x1 - x0).abs();
    int sx = x0 < x1 ? 1 : -1;
    int dy = -(y1 - y0).abs();
    int sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    int x = x0;
    int y = y0;
    while (true) {
      for (int ox = 0; ox < thickness; ox++) {
        for (int oy = 0; oy < thickness; oy++) {
          setPixel(x + ox - thickness ~/ 2, y + oy - thickness ~/ 2);
        }
      }
      if (x == x1 && y == y1) break;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y += sy;
      }
    }
  }

  void fillRect(int x, int y, int w, int h) {
    for (int yy = y; yy < y + h; yy++) {
      for (int xx = x; xx < x + w; xx++) {
        setPixel(xx, yy);
      }
    }
  }

  void strokeRect(int x, int y, int w, int h) {
    drawHLine(x, x + w - 1, y);
    drawHLine(x, x + w - 1, y + h - 1);
    drawVLine(x, y, y + h - 1);
    drawVLine(x + w - 1, y, y + h - 1);
  }

  /// Dibuja 5 lineas de pentagrama. En coordenadas de imagen (row 0 = arriba),
  /// [bottomLineRow] corresponde a la Linea 1 (grave) y sube hacia arriba (-row).
  List<int> drawStaff({
    required int startX,
    required int endX,
    required int bottomLineRow,
    required int staffSpace,
  }) {
    final rows = <int>[];
    for (int i = 0; i < 5; i++) {
      final row = bottomLineRow - (i * staffSpace);
      rows.add(row);
      drawHLine(startX, endX, row, thickness: 1);
    }
    drawVLine(startX, rows.last, rows.first, thickness: 2);
    return rows;
  }

  /// Dibuja Clave de Sol pixelada que supera el pentagrama por arriba y abajo.
  void drawTrebleClef(int x, int bottomLineRow, int sp) {
    final line2 = bottomLineRow - sp;
    final top = bottomLineRow - 4 * sp - (sp ~/ 2) - 4;
    final bot = bottomLineRow + (sp ~/ 2) + 4;
    drawVLine(x + 5, top, bot, thickness: 2);
    drawHLine(x + 5, x + 9, top);
    drawVLine(x + 9, top, top + 6);
    drawLine(x + 9, top + 6, x + 2, line2 - 4);
    strokeRect(x + 1, line2 - 5, 9, 10);
    fillRect(x + 2, bot - 3, 4, 4);
  }

  /// Dibuja Clave de Fa pixelada en Linea 4 con los dos puntos en espacios 3 y 4.
  void drawBassClef(int x, int bottomLineRow, int sp) {
    final line4 = bottomLineRow - 3 * sp;
    final space4 = line4 - (sp ~/ 2);
    final space3 = line4 + (sp ~/ 2);
    fillRect(x, line4 - 2, 5, 5);
    drawHLine(x + 2, x + 10, line4 - 6, thickness: 2);
    drawVLine(x + 10, line4 - 6, line4 + 4, thickness: 2);
    drawLine(x + 10, line4 + 4, x + 1, line4 + 14, thickness: 2);
    fillRect(x + 14, space4 - 1, 3, 3);
    fillRect(x + 14, space3 - 1, 3, 3);
  }

  /// Dibuja Clave de Do pixelada centrada en [centerRow] (Linea 3 = alto, Linea 4 = tenor).
  void drawCClef(int x, int centerRow, int sp) {
    final top = centerRow - 2 * sp;
    final bot = centerRow + 2 * sp;
    drawVLine(x, top, bot, thickness: 2);
    drawVLine(x + 4, top, bot, thickness: 2);
    drawHLine(x + 4, x + 12, top, thickness: 2);
    drawVLine(x + 12, top, centerRow - 2, thickness: 2);
    drawLine(x + 12, centerRow - 2, x + 6, centerRow);
    drawLine(x + 6, centerRow, x + 12, centerRow + 2);
    drawVLine(x + 12, centerRow + 2, bot, thickness: 2);
    drawHLine(x + 4, x + 12, bot, thickness: 2);
  }

  void drawSharp(int x, int centerRow, int sp) {
    final halfH = (sp * 0.95).round();
    drawVLine(x + 2, centerRow - halfH, centerRow + halfH, thickness: 1);
    drawVLine(x + 6, centerRow - halfH, centerRow + halfH, thickness: 1);
    drawHLine(x, x + 8, centerRow - (sp ~/ 4) - 1, thickness: 2);
    drawHLine(x, x + 8, centerRow + (sp ~/ 4) + 1, thickness: 2);
  }

  void drawFlat(int x, int centerRow, int sp) {
    final top = centerRow - (sp * 1.4).round();
    final bot = centerRow + (sp ~/ 2);
    drawVLine(x, top, bot, thickness: 1);
    strokeRect(x, centerRow - 3, 6, 7);
    fillRect(x + 1, centerRow - 2, 4, 5);
  }

  static const Map<int, List<String>> _digitBitmaps = {
    0: ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
    1: ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
    2: ['01110', '10001', '00001', '00110', '01000', '10000', '11111'],
    3: ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
    4: ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
    5: ['11111', '10000', '10000', '11110', '00001', '00001', '11110'],
    6: ['01110', '10000', '10000', '11110', '10001', '10001', '01110'],
    7: ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
    8: ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
    9: ['01110', '10001', '10001', '01111', '00001', '00001', '01110'],
  };

  void drawDigit(int digit, int x, int topRow, {int scale = 2}) {
    final pattern = _digitBitmaps[digit]!;
    for (int r = 0; r < pattern.length; r++) {
      for (int c = 0; c < pattern[r].length; c++) {
        if (pattern[r][c] == '1') {
          fillRect(x + c * scale, topRow + r * scale, scale, scale);
        }
      }
    }
  }

  void drawTimeSignature({
    required int x,
    required int bottomLineRow,
    required int sp,
    required int numerator,
    required int denominator,
  }) {
    final numTopRow = bottomLineRow - (4 * sp) + 2;
    final denTopRow = bottomLineRow - (2 * sp) + 2;
    drawDigit(numerator, x, numTopRow, scale: 2);
    drawDigit(denominator, x, denTopRow, scale: 2);
  }

  void drawNote({
    required int cx,
    required int cyRow,
    required int sp,
    bool isHollow = false,
    bool hasStem = true,
    bool stemUp = true,
  }) {
    final w = (sp * 0.9).round();
    final h = (sp * 0.7).round();
    final left = cx - (w ~/ 2);
    final top = cyRow - (h ~/ 2);
    if (isHollow) {
      strokeRect(left, top, w, h);
    } else {
      fillRect(left, top, w, h);
    }
    if (hasStem) {
      final stemLen = (sp * 2.8).round();
      if (stemUp) {
        drawVLine(left + w - 1, cyRow - stemLen, cyRow, thickness: 1);
      } else {
        drawVLine(left, cyRow, cyRow + stemLen, thickness: 1);
      }
    }
  }

  OmrBitmap toBitmap() =>
      OmrBitmap(width: width, height: height, pixels: pixels);
}

/// Genera segmentos de trazo geometrico (7 segmentos) para un digito en coordenadas vectoriales.
List<OmrLine> _vectorDigitLines(
  int digit, {
  required double x,
  required double bottomY,
  required double width,
  required double height,
}) {
  final left = x;
  final right = x + width;
  final bot = bottomY;
  final mid = bottomY + height / 2.0;
  final top = bottomY + height;

  // Segmentos a..g:
  // a: top, b: top-right, c: bot-right, d: bot, e: bot-left, f: top-left, g: mid
  final a = OmrLine(x1: left, y1: top, x2: right, y2: top);
  final b = OmrLine(x1: right, y1: mid, x2: right, y2: top);
  final c = OmrLine(x1: right, y1: bot, x2: right, y2: mid);
  final d = OmrLine(x1: left, y1: bot, x2: right, y2: bot);
  final e = OmrLine(x1: left, y1: bot, x2: left, y2: mid);
  final f = OmrLine(x1: left, y1: mid, x2: left, y2: top);
  final g = OmrLine(x1: left, y1: mid, x2: right, y2: mid);

  return switch (digit) {
    0 => [a, b, c, d, e, f],
    1 => [b, c],
    2 => [a, b, g, e, d],
    3 => [a, b, g, c, d],
    4 => [f, g, b, c],
    5 => [a, f, g, c, d],
    6 => [a, f, e, d, c, g],
    7 => [a, b, c],
    8 => [a, b, c, d, e, f, g],
    9 => [a, b, c, d, f, g],
    _ => const [],
  };
}

/// Construye primitivas vectoriales para un sostenido canonico en `(x, y)`.
List<OmrLine> _vectorSharpLines(double x, double y, double sp) {
  return [
    OmrLine(x1: x - 2.0, y1: y - sp, x2: x - 2.0, y2: y + sp),
    OmrLine(x1: x + 2.0, y1: y - sp * 0.9, x2: x + 2.0, y2: y + sp * 1.1),
    OmrLine(x1: x - 4.0, y1: y - sp * 0.25, x2: x + 4.0, y2: y - sp * 0.1),
    OmrLine(x1: x - 4.0, y1: y + sp * 0.25, x2: x + 4.0, y2: y + sp * 0.4),
  ];
}

/// Construye primitivas vectoriales (plica + bucle inferior) para un bemol en `(x, y)`.
({OmrLine stem, OmrRect loop}) _vectorFlatPrimitives(
  double x,
  double y,
  double sp,
) {
  return (
    stem: OmrLine(
      x1: x - 2.0,
      y1: y - sp * 0.5,
      x2: x - 2.0,
      y2: y + sp * 1.25,
    ),
    loop: OmrRect(
      x: x - 2.0,
      y: y - sp * 0.5,
      width: sp * 0.55,
      height: sp * 0.75,
      isFilled: true,
    ),
  );
}

void main() {
  group('A2-US-5.8 OMR Clef, Key Signature & Meter Detection (10-Score Corpus)', () {
    const pdfExporter = CanonicalPdfExporter();
    const pdfParser = PdfScoreParser();
    const engine = VectorOmrEngine();

    test(
      'Score 01 (PDF Vector): Treble clef, G major (+1 sharp), 3/4 meter',
      () async {
        final original = HierarchicalScore(
          title: 'Corpus 01 Treble G Major 3-4',
          baseBpm: 108,
          measures: [
            MeasureEntity(
              index: 0,
              clef: theory.ClefType.treble,
              keySignatureFifths: 1,
              timeSignature: TimeSignature.waltzTime34,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Sol4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Fa#5',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Si4',
                ),
              ],
            ),
          ],
        );

        final pdfBytes = pdfExporter.exportScore(
          score: original,
          title: original.title,
        );
        final parsed = await pdfParser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'corpus_01.pdf',
        );
        final m0 = parsed.package.score.measures.first;

        expect(m0.clef, equals(theory.ClefType.treble));
        expect(m0.keySignatureFifths, equals(1));
        expect(m0.timeSignature, equals(const TimeSignature(3, 4)));
        expect(parsed.package.score.keyMap?.fifthsAtTick(0), equals(1));

        final notes = m0.notes.where((n) => !n.isRest).toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Sol4', 'Fa#5', 'Si4']),
        );
        expect(notes.map((n) => n.durationTicks).toList(), equals([4, 4, 4]));
        expect(m0.isValidMeasure, isTrue);
      },
    );

    test(
      'Score 02 (PDF Vector): Bass clef, F major (-1 flat), 6/8 meter',
      () async {
        final original = HierarchicalScore(
          title: 'Corpus 02 Bass F Major 6-8',
          baseBpm: 92,
          measures: [
            MeasureEntity(
              index: 0,
              clef: theory.ClefType.bass,
              keySignatureFifths: -1,
              timeSignature: TimeSignature.compoundTime68,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Fa3',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 2,
                  noteName: 'Sib2',
                ),
                HierarchicalNote.note(
                  startTick: 6,
                  durationTicks: 4,
                  noteName: 'Do3',
                ),
                HierarchicalNote.note(
                  startTick: 10,
                  durationTicks: 2,
                  noteName: 'Re3',
                ),
              ],
            ),
          ],
        );

        final pdfBytes = pdfExporter.exportScore(
          score: original,
          title: original.title,
        );
        final parsed = await pdfParser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'corpus_02.pdf',
        );
        final m0 = parsed.package.score.measures.first;

        expect(m0.clef, equals(theory.ClefType.bass));
        expect(m0.keySignatureFifths, equals(-1));
        expect(m0.timeSignature, equals(const TimeSignature(6, 8)));

        final notes = m0.notes.where((n) => !n.isRest).toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Fa3', 'Sib2', 'Do3', 'Re3']),
        );
        expect(m0.isValidMeasure, isTrue);
      },
    );

    test(
      'Score 03 (PDF Vector): Alto clef (C line 3), D major (+2 sharps), 2/4 meter',
      () async {
        final original = HierarchicalScore(
          title: 'Corpus 03 Alto D Major 2-4',
          baseBpm: 116,
          measures: [
            MeasureEntity(
              index: 0,
              clef: theory.ClefType.alto,
              keySignatureFifths: 2,
              timeSignature: TimeSignature.marchTime24,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 2,
                  noteName: 'Fa#4',
                ),
                HierarchicalNote.note(
                  startTick: 6,
                  durationTicks: 2,
                  noteName: 'Do#4',
                ),
              ],
            ),
          ],
        );

        final pdfBytes = pdfExporter.exportScore(
          score: original,
          title: original.title,
        );
        final parsed = await pdfParser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'corpus_03.pdf',
        );
        final m0 = parsed.package.score.measures.first;

        expect(m0.clef, equals(theory.ClefType.alto));
        expect(m0.keySignatureFifths, equals(2));
        expect(m0.timeSignature, equals(const TimeSignature(2, 4)));

        final notes = m0.notes.where((n) => !n.isRest).toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Do4', 'Fa#4', 'Do#4']),
        );
        expect(m0.isValidMeasure, isTrue);
      },
    );

    test(
      'Score 04 (PDF Vector): Tenor clef (C line 4), Bb major (-2 flats), 5/4 meter',
      () async {
        final original = HierarchicalScore(
          title: 'Corpus 04 Tenor Bb Major 5-4',
          baseBpm: 88,
          measures: [
            MeasureEntity(
              index: 0,
              clef: theory.ClefType.tenor,
              keySignatureFifths: -2,
              timeSignature: TimeSignature.complexTime54,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 8,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Sib3',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Mib4',
                ),
                HierarchicalNote.note(
                  startTick: 16,
                  durationTicks: 4,
                  noteName: 'Fa3',
                ),
              ],
            ),
          ],
        );

        final pdfBytes = pdfExporter.exportScore(
          score: original,
          title: original.title,
        );
        final parsed = await pdfParser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'corpus_04.pdf',
        );
        final m0 = parsed.package.score.measures.first;

        expect(m0.clef, equals(theory.ClefType.tenor));
        expect(m0.keySignatureFifths, equals(-2));
        expect(m0.timeSignature, equals(const TimeSignature(5, 4)));

        final notes = m0.notes.where((n) => !n.isRest).toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Do4', 'Sib3', 'Mib4', 'Fa3']),
        );
        expect(m0.isValidMeasure, isTrue);
      },
    );

    test(
      'Score 05 (Pure Vector Geometry, Stroke Digits): Treble, A major (+3 sharps), 4/4',
      () {
        const sp = 10.0;
        const bottomY = 100.0;
        // Treble sharps canonical half-steps: [8 (F#5), 5 (C#5), 9 (G#5)]
        final lines = <OmrLine>[
          const OmrLine(x1: 40, y1: 100, x2: 460, y2: 100),
          const OmrLine(x1: 40, y1: 110, x2: 460, y2: 110),
          const OmrLine(x1: 40, y1: 120, x2: 460, y2: 120),
          const OmrLine(x1: 40, y1: 130, x2: 460, y2: 130),
          const OmrLine(x1: 40, y1: 140, x2: 460, y2: 140),
          // Clef vertical spine extending below bottomY and above topY
          const OmrLine(x1: 56, y1: 92, x2: 56, y2: 152),
          // 3 sharps in canonical treble positions
          ..._vectorSharpLines(80, bottomY + 8 * (sp / 2), sp),
          ..._vectorSharpLines(94, bottomY + 5 * (sp / 2), sp),
          ..._vectorSharpLines(108, bottomY + 9 * (sp / 2), sp),
          // Stroke-drawn 4/4 time signature (no OmrTextElement!)
          ..._vectorDigitLines(
            4,
            x: 128,
            bottomY: bottomY + 21,
            width: 10,
            height: 17,
          ),
          ..._vectorDigitLines(
            4,
            x: 128,
            bottomY: bottomY + 2,
            width: 10,
            height: 17,
          ),
          // Barlines
          const OmrLine(x1: 460, y1: 100, x2: 460, y2: 140),
          // Stems for 4 quarter notes
          const OmrLine(x1: 204.5, y1: 125, x2: 204.5, y2: 155),
          const OmrLine(x1: 264.5, y1: 140, x2: 264.5, y2: 110),
          const OmrLine(x1: 324.5, y1: 145, x2: 324.5, y2: 115),
          const OmrLine(x1: 384.5, y1: 115, x2: 384.5, y2: 145),
        ];

        final glyphs = <OmrGlyphPrimitive>[
          const OmrGlyphPrimitive(
            x: 49,
            y: 92,
            width: 14,
            height: 60,
            isFilled: false,
            isClosed: false,
            hasCurve: true,
          ),
        ];

        final rects = <OmrRect>[
          // Treble bottom dot
          const OmrRect(x: 54, y: 92, width: 3.5, height: 3.5, isFilled: true),
          // Notes: C#5 (step 5 -> y=125), F#5 (step 8 -> y=140), G#5 (step 9 -> y=145), A4 (step 3 -> y=115)
          const OmrRect(x: 196, y: 121.5, width: 9, height: 7, isFilled: true),
          const OmrRect(x: 256, y: 136.5, width: 9, height: 7, isFilled: true),
          const OmrRect(x: 316, y: 141.5, width: 9, height: 7, isFilled: true),
          const OmrRect(x: 376, y: 111.5, width: 9, height: 7, isFilled: true),
        ];

        final analysis = engine.analyzeGeometricElements(
          lines: lines,
          rects: rects,
          glyphs: glyphs,
          title: 'Corpus 05 Vector Stroke 4-4',
        );

        expect(analysis.detectedClef, equals(theory.ClefType.treble));
        expect(analysis.detectedKeySignatureFifths, equals(3));
        expect(
          analysis.detectedTimeSignature,
          equals(const TimeSignature(4, 4)),
        );

        final notes = analysis.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Do#5', 'Fa#5', 'Sol#5', 'La4']),
        );
      },
    );

    test(
      'Score 06 (Pure Vector Geometry, Stroke Digits): Bass, Ab major (-4 flats), 3/4',
      () {
        const sp = 10.0;
        const bottomY = 100.0;
        // Bass flats canonical half-steps: [2 (Bb2), 5 (Eb3), 1 (Ab2), 4 (Db3)]
        final flat1 = _vectorFlatPrimitives(86, bottomY + 2 * (sp / 2), sp);
        final flat2 = _vectorFlatPrimitives(100, bottomY + 5 * (sp / 2), sp);
        final flat3 = _vectorFlatPrimitives(114, bottomY + 1 * (sp / 2), sp);
        final flat4 = _vectorFlatPrimitives(128, bottomY + 4 * (sp / 2), sp);

        final lines = <OmrLine>[
          const OmrLine(x1: 40, y1: 100, x2: 460, y2: 100),
          const OmrLine(x1: 40, y1: 110, x2: 460, y2: 110),
          const OmrLine(x1: 40, y1: 120, x2: 460, y2: 120),
          const OmrLine(x1: 40, y1: 130, x2: 460, y2: 130),
          const OmrLine(x1: 40, y1: 140, x2: 460, y2: 140),
          flat1.stem,
          flat2.stem,
          flat3.stem,
          flat4.stem,
          // Stroke-drawn 3/4 meter
          ..._vectorDigitLines(
            3,
            x: 148,
            bottomY: bottomY + 21,
            width: 10,
            height: 17,
          ),
          ..._vectorDigitLines(
            4,
            x: 148,
            bottomY: bottomY + 2,
            width: 10,
            height: 17,
          ),
          const OmrLine(x1: 460, y1: 100, x2: 460, y2: 140),
          // Stems for 3 quarter notes
          const OmrLine(x1: 234.5, y1: 105, x2: 234.5, y2: 135),
          const OmrLine(x1: 304.5, y1: 110, x2: 304.5, y2: 140),
          const OmrLine(x1: 374.5, y1: 120, x2: 374.5, y2: 90),
        ];

        final glyphs = <OmrGlyphPrimitive>[
          const OmrGlyphPrimitive(
            x: 50,
            y: 110,
            width: 12,
            height: 28,
            isFilled: false,
            isClosed: false,
            hasCurve: true,
          ),
        ];

        final rects = <OmrRect>[
          // Bass clef anchor on line 4 (y=130) + twin dots straddling line 4
          const OmrRect(x: 49, y: 128, width: 4, height: 4, isFilled: true),
          const OmrRect(x: 65, y: 133.5, width: 3, height: 3, isFilled: true),
          const OmrRect(x: 65, y: 123.5, width: 3, height: 3, isFilled: true),
          // Flat bellies (must NOT become noteheads!)
          flat1.loop,
          flat2.loop,
          flat3.loop,
          flat4.loop,
          // Notes: Ab2 (step 1 -> y=105), Bb2 (step 2 -> y=110), Db3 (step 4 -> y=120)
          const OmrRect(x: 226, y: 101.5, width: 9, height: 7, isFilled: true),
          const OmrRect(x: 296, y: 106.5, width: 9, height: 7, isFilled: true),
          const OmrRect(x: 366, y: 116.5, width: 9, height: 7, isFilled: true),
        ];

        final analysis = engine.analyzeGeometricElements(
          lines: lines,
          rects: rects,
          glyphs: glyphs,
          title: 'Corpus 06 Bass Ab Major 3-4',
        );

        expect(analysis.detectedClef, equals(theory.ClefType.bass));
        expect(analysis.detectedKeySignatureFifths, equals(-4));
        expect(
          analysis.detectedTimeSignature,
          equals(const TimeSignature(3, 4)),
        );

        final notes = analysis.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Lab2', 'Sib2', 'Reb3']),
        );
        expect(notes.length, equals(3));
      },
    );

    test('Score 07 (Bitmap): Treble clef, E major (+4 sharps), 2/4 meter', () {
      const sp = 10;
      const botRow = 95;
      final canvas = _SyntheticScoreCanvas(420, 140);
      canvas.drawStaff(
        startX: 20,
        endX: 400,
        bottomLineRow: botRow,
        staffSpace: sp,
      );
      canvas.drawTrebleClef(32, botRow, sp);
      // 4 sharps in treble canonical offsets: [8, 5, 9, 6]
      canvas.drawSharp(56, botRow - 8 * (sp ~/ 2), sp);
      canvas.drawSharp(70, botRow - 5 * (sp ~/ 2), sp);
      canvas.drawSharp(84, botRow - 9 * (sp ~/ 2), sp);
      canvas.drawSharp(98, botRow - 6 * (sp ~/ 2), sp);
      canvas.drawTimeSignature(
        x: 118,
        bottomLineRow: botRow,
        sp: sp,
        numerator: 2,
        denominator: 4,
      );
      // End barline
      canvas.drawVLine(398, botRow - 4 * sp, botRow, thickness: 2);
      // 2 quarter notes: Mi4 (line 1 = botRow) and Fa#5 (line 5 = botRow - 4*sp)
      canvas.drawNote(cx: 190, cyRow: botRow, sp: sp, stemUp: true);
      canvas.drawNote(cx: 280, cyRow: botRow - 4 * sp, sp: sp, stemUp: false);

      final analysis = engine.analyzeBitmap(
        canvas.toBitmap(),
        title: 'Corpus 07 Bitmap Treble',
      );

      expect(analysis.detectedClef, equals(theory.ClefType.treble));
      expect(analysis.detectedKeySignatureFifths, equals(4));
      expect(analysis.detectedTimeSignature, equals(const TimeSignature(2, 4)));

      final notes = analysis.score.measures.first.notes
          .where((n) => !n.isRest)
          .toList();
      expect(notes.map((n) => n.noteName).toList(), equals(['Mi4', 'Fa#5']));
      expect(notes.map((n) => n.durationTicks).toList(), equals([4, 4]));
    });

    test('Score 08 (Bitmap): Bass clef, Eb major (-3 flats), 6/8 meter', () {
      const sp = 10;
      const botRow = 95;
      final canvas = _SyntheticScoreCanvas(420, 140);
      canvas.drawStaff(
        startX: 20,
        endX: 400,
        bottomLineRow: botRow,
        staffSpace: sp,
      );
      canvas.drawBassClef(32, botRow, sp);
      // 3 flats in bass canonical offsets: [2, 5, 1]
      canvas.drawFlat(60, botRow - 2 * (sp ~/ 2), sp);
      canvas.drawFlat(74, botRow - 5 * (sp ~/ 2), sp);
      canvas.drawFlat(88, botRow - 1 * (sp ~/ 2), sp);
      canvas.drawTimeSignature(
        x: 108,
        bottomLineRow: botRow,
        sp: sp,
        numerator: 6,
        denominator: 8,
      );
      canvas.drawVLine(398, botRow - 4 * sp, botRow, thickness: 2);
      // Notes: Bb2 (step 2 -> botRow - 10), Eb3 (step 5 -> botRow - 25), G2 (step 0 -> botRow)
      canvas.drawNote(cx: 170, cyRow: botRow - 10, sp: sp, stemUp: true);
      canvas.drawNote(cx: 245, cyRow: botRow - 25, sp: sp, stemUp: false);
      canvas.drawNote(cx: 320, cyRow: botRow, sp: sp, stemUp: true);

      final analysis = engine.analyzeBitmap(
        canvas.toBitmap(),
        title: 'Corpus 08 Bitmap Bass',
      );

      expect(analysis.detectedClef, equals(theory.ClefType.bass));
      expect(analysis.detectedKeySignatureFifths, equals(-3));
      expect(analysis.detectedTimeSignature, equals(const TimeSignature(6, 8)));

      final notes = analysis.score.measures.first.notes
          .where((n) => !n.isRest)
          .toList();
      expect(
        notes.map((n) => n.noteName).toList(),
        equals(['Sib2', 'Mib3', 'Sol2']),
      );
    });

    test(
      'Score 09 (Bitmap): Alto clef (line 3), G major (+1 sharp), 5/4 meter',
      () {
        const sp = 10;
        const botRow = 95;
        final canvas = _SyntheticScoreCanvas(460, 140);
        canvas.drawStaff(
          startX: 20,
          endX: 440,
          bottomLineRow: botRow,
          staffSpace: sp,
        );
        // Alto clef centered on Line 3 = botRow - 2*sp
        canvas.drawCClef(32, botRow - 2 * sp, sp);
        // 1 sharp in alto canonical offset: [7] (F#4)
        canvas.drawSharp(60, botRow - 7 * (sp ~/ 2), sp);
        canvas.drawTimeSignature(
          x: 84,
          bottomLineRow: botRow,
          sp: sp,
          numerator: 5,
          denominator: 4,
        );
        canvas.drawVLine(438, botRow - 4 * sp, botRow, thickness: 2);
        // Notes: C4 (line 3 = botRow - 20), F#4 (space 4 = botRow - 35), A3 (line 2 = botRow - 10)
        canvas.drawNote(
          cx: 160,
          cyRow: botRow - 20,
          sp: sp,
          isHollow: true,
          stemUp: false,
        );
        canvas.drawNote(cx: 250, cyRow: botRow - 35, sp: sp, stemUp: false);
        canvas.drawNote(cx: 330, cyRow: botRow - 10, sp: sp, stemUp: true);

        final analysis = engine.analyzeBitmap(
          canvas.toBitmap(),
          title: 'Corpus 09 Bitmap Alto',
        );

        expect(analysis.detectedClef, equals(theory.ClefType.alto));
        expect(analysis.detectedKeySignatureFifths, equals(1));
        expect(
          analysis.detectedTimeSignature,
          equals(const TimeSignature(5, 4)),
        );

        final notes = analysis.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(
          notes.map((n) => n.noteName).toList(),
          equals(['Do4', 'Fa#4', 'La3']),
        );
        expect(notes.map((n) => n.durationTicks).toList(), equals([8, 4, 4]));
      },
    );

    test(
      'Score 10 (Bitmap): Tenor clef (line 4), F major (-1 flat), 9/8 meter',
      () {
        const sp = 10;
        const botRow = 100;
        final canvas = _SyntheticScoreCanvas(460, 150);
        canvas.drawStaff(
          startX: 20,
          endX: 440,
          bottomLineRow: botRow,
          staffSpace: sp,
        );
        // Tenor clef centered on Line 4 = botRow - 3*sp
        canvas.drawCClef(32, botRow - 3 * sp, sp);
        // 1 flat in tenor canonical offset: [5] (Bb3)
        canvas.drawFlat(60, botRow - 5 * (sp ~/ 2), sp);
        canvas.drawTimeSignature(
          x: 84,
          bottomLineRow: botRow,
          sp: sp,
          numerator: 9,
          denominator: 8,
        );
        canvas.drawVLine(265, botRow - 4 * sp, botRow, thickness: 2);
        canvas.drawVLine(438, botRow - 4 * sp, botRow, thickness: 2);
        // Measure 1: C4 (line 4 = botRow - 30), Bb3 (space 3 = botRow - 25)
        canvas.drawNote(cx: 150, cyRow: botRow - 30, sp: sp, stemUp: false);
        canvas.drawNote(cx: 210, cyRow: botRow - 25, sp: sp, stemUp: false);
        // Measure 2: D3 (line 1 = botRow), G3 (space 2 = botRow - 15)
        canvas.drawNote(cx: 310, cyRow: botRow, sp: sp, stemUp: true);
        canvas.drawNote(cx: 375, cyRow: botRow - 15, sp: sp, stemUp: true);

        final analysis = engine.analyzeBitmap(
          canvas.toBitmap(),
          title: 'Corpus 10 Bitmap Tenor',
        );

        expect(analysis.detectedClef, equals(theory.ClefType.tenor));
        expect(analysis.detectedKeySignatureFifths, equals(-1));
        expect(
          analysis.detectedTimeSignature,
          equals(const TimeSignature(9, 8)),
        );
        expect(analysis.score.measures.length, equals(2));

        final m0Notes = analysis.score.measures[0].notes
            .where((n) => !n.isRest)
            .toList();
        final m1Notes = analysis.score.measures[1].notes
            .where((n) => !n.isRest)
            .toList();
        expect(
          m0Notes.map((n) => n.noteName).toList(),
          equals(['Do4', 'Sib3']),
        );
        expect(
          m1Notes.map((n) => n.noteName).toList(),
          equals(['Re3', 'Sol3']),
        );
      },
    );

    test(
      'Supports two-digit meter (12/8), inline accidentals overriding key signature, and invalid bitmap guard',
      () async {
        // 12/8 PDF round-trip
        final compound128 = HierarchicalScore(
          title: 'Meter 12-8 Check',
          baseBpm: 96,
          measures: [
            MeasureEntity(
              index: 0,
              clef: theory.ClefType.treble,
              keySignatureFifths: 1, // G major (F#)
              timeSignature: TimeSignature.compoundTime128,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Fa#4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Sol4',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Do#5',
                ),
                HierarchicalNote.note(
                  startTick: 16,
                  durationTicks: 8,
                  noteName: 'Re5',
                ),
              ],
            ),
          ],
        );

        final pdfBytes = pdfExporter.exportScore(
          score: compound128,
          title: compound128.title,
        );
        final parsed = await pdfParser.parseScoreData(
          bytes: pdfBytes,
          fileName: 'meter128.pdf',
        );
        final m0 = parsed.package.score.measures.first;
        expect(m0.timeSignature, equals(const TimeSignature(12, 8)));
        expect(m0.keySignatureFifths, equals(1));
        final notes = m0.notes.where((n) => !n.isRest).toList();
        expect(notes[0].noteName, equals('Fa#4'));
        expect(notes[1].noteName, equals('Fa4')); // natural cancels F#
        expect(notes[2].noteName, equals('Sol4'));
        expect(notes[3].noteName, equals('Do#5')); // inline sharp
        expect(notes[4].noteName, equals('Re5'));

        // Empty/invalid bitmap throws FormatException
        final blank = OmrBitmap(
          width: 100,
          height: 60,
          pixels: Uint8List(100 * 60),
        );
        expect(
          () => engine.analyzeBitmap(blank),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });
}
