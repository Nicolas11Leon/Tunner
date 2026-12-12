part of 'pdf_score_parser.dart';

extension _PdfOperators on PdfScoreParser {
  void _parseGraphicOperators(
    List<_PdfToken> tokens,
    List<OmrLine> lines,
    List<OmrRect> rects, {
    List<OmrTextElement>? texts,
    List<OmrGlyphPrimitive>? glyphs,
  }) {
    final numStack = <double>[];
    final matrixStack = <_PdfMatrix>[];
    _PdfMatrix ctm = _PdfMatrix.identity;

    final subpaths = <_PdfSubpath>[];
    _PdfSubpath? currentSubpath;
    bool inTextObject = false;
    _PdfMatrix textMatrix = _PdfMatrix.identity;
    _PdfMatrix textLineMatrix = _PdfMatrix.identity;
    double textFontSize = 12.0;
    double textLeading = 0.0;
    final textStrings = <String>[];

    for (final tok in tokens) {
      if (tok.isStringLiteral) {
        if (inTextObject) {
          textStrings.add(tok.value);
        }
        continue;
      }

      final token = tok.value;
      if (token.isEmpty) continue;

      if (token == 'BT') {
        inTextObject = true;
        textMatrix = _PdfMatrix.identity;
        textLineMatrix = _PdfMatrix.identity;
        textStrings.clear();
        numStack.clear();
        continue;
      }
      if (token == 'ET') {
        inTextObject = false;
        textStrings.clear();
        numStack.clear();
        continue;
      }
      if (inTextObject) {
        final numVal = double.tryParse(token);
        if (numVal != null) {
          numStack.add(numVal);
          continue;
        }
        switch (token) {
          case 'Tf':
            if (numStack.isNotEmpty) {
              textFontSize = numStack.removeLast().abs();
            }
            numStack.clear();
          case 'TL':
            if (numStack.isNotEmpty) {
              textLeading = numStack.removeLast();
            }
            numStack.clear();
          case 'Tm':
            if (numStack.length >= 6) {
              final f = numStack.removeLast();
              final e = numStack.removeLast();
              final d = numStack.removeLast();
              final c = numStack.removeLast();
              final b = numStack.removeLast();
              final a = numStack.removeLast();
              textMatrix = _PdfMatrix(a, b, c, d, e, f);
              textLineMatrix = textMatrix;
            }
            numStack.clear();
          case 'Td':
            if (numStack.length >= 2) {
              final ty = numStack.removeLast();
              final tx = numStack.removeLast();
              textLineMatrix = _PdfMatrix(
                1,
                0,
                0,
                1,
                tx,
                ty,
              ).multiply(textLineMatrix);
              textMatrix = textLineMatrix;
            }
            numStack.clear();
          case 'TD':
            if (numStack.length >= 2) {
              final ty = numStack.removeLast();
              final tx = numStack.removeLast();
              textLeading = -ty;
              textLineMatrix = _PdfMatrix(
                1,
                0,
                0,
                1,
                tx,
                ty,
              ).multiply(textLineMatrix);
              textMatrix = textLineMatrix;
            }
            numStack.clear();
          case 'T*':
            textLineMatrix = _PdfMatrix(
              1,
              0,
              0,
              1,
              0,
              -textLeading,
            ).multiply(textLineMatrix);
            textMatrix = textLineMatrix;
            numStack.clear();
          case 'Tj':
          case "'":
          case '"':
            if (token != 'Tj') {
              textLineMatrix = _PdfMatrix(
                1,
                0,
                0,
                1,
                0,
                -textLeading,
              ).multiply(textLineMatrix);
              textMatrix = textLineMatrix;
            }
            if (textStrings.isNotEmpty) {
              final str = textStrings.removeLast().trim();
              if (str.isNotEmpty && texts != null) {
                final pos = textMatrix.multiply(ctm).transform(0.0, 0.0);
                texts.add(
                  OmrTextElement(
                    text: str,
                    x: pos.x,
                    y: pos.y,
                    fontSize: textFontSize,
                  ),
                );
              }
            }
            textStrings.clear();
            numStack.clear();
          case '[':
            textStrings.clear();
            numStack.clear();
          case 'TJ':
            if (textStrings.isNotEmpty) {
              final joined = textStrings.join().trim();
              if (joined.isNotEmpty && texts != null) {
                final pos = textMatrix.multiply(ctm).transform(0.0, 0.0);
                texts.add(
                  OmrTextElement(
                    text: joined,
                    x: pos.x,
                    y: pos.y,
                    fontSize: textFontSize,
                  ),
                );
              }
            }
            textStrings.clear();
            numStack.clear();
          default:
            numStack.clear();
        }
        continue;
      }

      final numVal = double.tryParse(token);
      if (numVal != null) {
        numStack.add(numVal);
        continue;
      }

      switch (token) {
        case 'q': // gsave
          matrixStack.add(ctm);
          numStack.clear();
          break;

        case 'Q': // grestore
          if (matrixStack.isNotEmpty) {
            ctm = matrixStack.removeLast();
          }
          numStack.clear();
          break;

        case 'cm': // concat matrix (a b c d e f cm)
          if (numStack.length >= 6) {
            final f = numStack.removeLast();
            final e = numStack.removeLast();
            final d = numStack.removeLast();
            final c = numStack.removeLast();
            final b = numStack.removeLast();
            final a = numStack.removeLast();
            ctm = _PdfMatrix(a, b, c, d, e, f).multiply(ctm);
          }
          numStack.clear();
          break;

        case 'm': // moveto (x y m)
          if (numStack.length >= 2) {
            final y = numStack.removeLast();
            final x = numStack.removeLast();
            final pt = ctm.transform(x, y);
            currentSubpath = _PdfSubpath(pt);
            subpaths.add(currentSubpath);
          }
          numStack.clear();
          break;

        case 'l': // lineto (x y l)
          if (numStack.length >= 2) {
            final y = numStack.removeLast();
            final x = numStack.removeLast();
            final pt = ctm.transform(x, y);
            currentSubpath ??= _PdfSubpath(ctm.transform(0.0, 0.0));
            if (!subpaths.contains(currentSubpath)) {
              subpaths.add(currentSubpath);
            }
            currentSubpath.addLineTo(pt);
          }
          numStack.clear();
          break;

        case 'c': // curveto (x1 y1 x2 y2 x3 y3 c)
          if (numStack.length >= 6) {
            final y3 = numStack.removeLast();
            final x3 = numStack.removeLast();
            final y2 = numStack.removeLast();
            final x2 = numStack.removeLast();
            final y1 = numStack.removeLast();
            final x1 = numStack.removeLast();

            final p1 = ctm.transform(x1, y1);
            final p2 = ctm.transform(x2, y2);
            final p3 = ctm.transform(x3, y3);
            currentSubpath ??= _PdfSubpath(ctm.transform(0.0, 0.0));
            if (!subpaths.contains(currentSubpath)) {
              subpaths.add(currentSubpath);
            }
            currentSubpath.addCubicTo(p1, p2, p3);
          }
          numStack.clear();
          break;

        case 'v': // curveto con primer punto de control igual al punto actual (x2 y2 x3 y3 v)
          if (numStack.length >= 4) {
            final y3 = numStack.removeLast();
            final x3 = numStack.removeLast();
            final y2 = numStack.removeLast();
            final x2 = numStack.removeLast();

            currentSubpath ??= _PdfSubpath(ctm.transform(0.0, 0.0));
            if (!subpaths.contains(currentSubpath)) {
              subpaths.add(currentSubpath);
            }
            final p1 = currentSubpath.currentPoint;
            final p2 = ctm.transform(x2, y2);
            final p3 = ctm.transform(x3, y3);
            currentSubpath.addCubicTo(p1, p2, p3);
          }
          numStack.clear();
          break;

        case 'y': // curveto con segundo punto de control igual al punto final (x1 y1 x3 y3 y)
          if (numStack.length >= 4) {
            final y3 = numStack.removeLast();
            final x3 = numStack.removeLast();
            final y1 = numStack.removeLast();
            final x1 = numStack.removeLast();

            currentSubpath ??= _PdfSubpath(ctm.transform(0.0, 0.0));
            if (!subpaths.contains(currentSubpath)) {
              subpaths.add(currentSubpath);
            }
            final p1 = ctm.transform(x1, y1);
            final p3 = ctm.transform(x3, y3);
            currentSubpath.addCubicTo(p1, p3, p3);
          }
          numStack.clear();
          break;

        case 're': // rectangle (x y w h re)
          if (numStack.length >= 4) {
            final h = numStack.removeLast();
            final w = numStack.removeLast();
            final y = numStack.removeLast();
            final x = numStack.removeLast();

            final p0 = ctm.transform(x, y);
            final p1 = ctm.transform(x + w, y);
            final p2 = ctm.transform(x + w, y + h);
            final p3 = ctm.transform(x, y + h);

            final rectSubpath = _PdfSubpath(p0, isRect: true, isClosed: true);
            rectSubpath.includePoint(p1.x, p1.y);
            rectSubpath.includePoint(p2.x, p2.y);
            rectSubpath.includePoint(p3.x, p3.y);
            subpaths.add(rectSubpath);
            currentSubpath = rectSubpath;
          }
          numStack.clear();
          break;

        case 'h': // closepath
          currentSubpath?.close();
          numStack.clear();
          break;

        case 'S': // stroke
          _flushSubpaths(
            subpaths: subpaths,
            lines: lines,
            rects: rects,
            glyphs: glyphs,
            isFilled: false,
            closeAll: false,
          );
          currentSubpath = null;
          numStack.clear();
          break;

        case 's': // closepath and stroke
          _flushSubpaths(
            subpaths: subpaths,
            lines: lines,
            rects: rects,
            glyphs: glyphs,
            isFilled: false,
            closeAll: true,
          );
          currentSubpath = null;
          numStack.clear();
          break;

        case 'f': // fill
        case 'F': // fill (compatibilidad)
        case 'f*': // eofill
        case 'B': // fill and stroke
        case 'B*': // eofill and stroke
          _flushSubpaths(
            subpaths: subpaths,
            lines: lines,
            rects: rects,
            glyphs: glyphs,
            isFilled: true,
            closeAll: false,
          );
          currentSubpath = null;
          numStack.clear();
          break;

        case 'b': // closepath, fill and stroke
        case 'b*': // closepath, eofill and stroke
          _flushSubpaths(
            subpaths: subpaths,
            lines: lines,
            rects: rects,
            glyphs: glyphs,
            isFilled: true,
            closeAll: true,
          );
          currentSubpath = null;
          numStack.clear();
          break;

        case 'n': // end path without stroke or fill (ej. clipping path W n)
          subpaths.clear();
          currentSubpath = null;
          numStack.clear();
          break;

        default:
          // Cualquier otro operador gráfico consume sus operandos numéricos
          numStack.clear();
          break;
      }
    }

    // Respaldo para flujos sintéticos que omitan operador final de pintado
    if (subpaths.isNotEmpty) {
      _flushSubpaths(
        subpaths: subpaths,
        lines: lines,
        rects: rects,
        glyphs: glyphs,
        isFilled: true,
        closeAll: false,
      );
    }
  }

  /// Emite líneas, cajas delimitadoras [OmrRect] y primitivas de glifo [OmrGlyphPrimitive]
  /// a partir de los subpaths pendientes.
}
