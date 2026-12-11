import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart' as theory;
import 'omr_accidental_kind.dart';
import 'omr_digit_recognizer.dart';
import 'omr_models.dart';
import 'omr_raster_component.dart';

class OmrBitmapRecognizer {
  const OmrBitmapRecognizer();

  List<({int minRow, int maxRow, int centerRow, int startX, int endX})>
  extractBitmapStaffBands(Uint8List ink, int w, int h) {
    final minLineRun = (w * 0.40).round();
    final candidateRows = <({int row, int startX, int endX})>[];

    for (int r = 0; r < h; r++) {
      int runStart = -1;
      int bestStart = 0;
      int bestEnd = -1;
      int bestLen = 0;

      for (int c = 0; c < w; c++) {
        if (ink[r * w + c] == 1) {
          if (runStart == -1) runStart = c;
          final curLen = c - runStart + 1;
          if (curLen > bestLen) {
            bestLen = curLen;
            bestStart = runStart;
            bestEnd = c;
          }
        } else {
          runStart = -1;
        }
      }

      if (bestLen >= minLineRun) {
        candidateRows.add((row: r, startX: bestStart, endX: bestEnd));
      }
    }

    if (candidateRows.isEmpty) return const [];

    final bands =
        <({int minRow, int maxRow, int centerRow, int startX, int endX})>[];
    int grpMinRow = candidateRows.first.row;
    int grpMaxRow = candidateRows.first.row;
    int grpStartX = candidateRows.first.startX;
    int grpEndX = candidateRows.first.endX;

    for (int i = 1; i < candidateRows.length; i++) {
      final cur = candidateRows[i];
      if (cur.row - grpMaxRow <= 2) {
        grpMaxRow = cur.row;
        if (cur.startX < grpStartX) grpStartX = cur.startX;
        if (cur.endX > grpEndX) grpEndX = cur.endX;
      } else {
        bands.add((
          minRow: grpMinRow,
          maxRow: grpMaxRow,
          centerRow: (grpMinRow + grpMaxRow) ~/ 2,
          startX: grpStartX,
          endX: grpEndX,
        ));
        grpMinRow = cur.row;
        grpMaxRow = cur.row;
        grpStartX = cur.startX;
        grpEndX = cur.endX;
      }
    }

    bands.add((
      minRow: grpMinRow,
      maxRow: grpMaxRow,
      centerRow: (grpMinRow + grpMaxRow) ~/ 2,
      startX: grpStartX,
      endX: grpEndX,
    ));

    return bands;
  }

  List<OmrRasterComponent> extractConnectedComponents(
    Uint8List mask,
    int w,
    int h,
  ) {
    final visited = Uint8List(w * h);
    final components = <OmrRasterComponent>[];

    for (int r = 0; r < h; r++) {
      for (int c = 0; c < w; c++) {
        final idx = r * w + c;
        if (mask[idx] == 0 || visited[idx] == 1) continue;

        final queue = <int>[idx];
        visited[idx] = 1;
        int head = 0;

        int minCol = c;
        int maxCol = c;
        int minRow = r;
        int maxRow = r;
        final pts = <(int, int)>[];

        while (head < queue.length) {
          final cur = queue[head++];
          final cr = cur ~/ w;
          final cc = cur % w;
          pts.add((cc, cr));

          if (cc < minCol) minCol = cc;
          if (cc > maxCol) maxCol = cc;
          if (cr < minRow) minRow = cr;
          if (cr > maxRow) maxRow = cr;

          for (int dr = -1; dr <= 1; dr++) {
            final nr = cr + dr;
            if (nr < 0 || nr >= h) continue;
            for (int dc = -1; dc <= 1; dc++) {
              if (dr == 0 && dc == 0) continue;
              final nc = cc + dc;
              if (nc < 0 || nc >= w) continue;
              final nIdx = nr * w + nc;
              if (mask[nIdx] == 1 && visited[nIdx] == 0) {
                visited[nIdx] = 1;
                queue.add(nIdx);
              }
            }
          }
        }

        components.add(
          OmrRasterComponent(
            minCol: minCol,
            maxCol: maxCol,
            minRow: minRow,
            maxRow: maxRow,
            pixelCount: pts.length,
            points: pts,
          ),
        );
      }
    }

    return components;
  }

  theory.ClefType? classifyBitmapClef({
    required List<OmrRasterComponent> clefComps,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
    required List<OmrGlyphPrimitive> outGlyphs,
    required List<OmrRect> outRects,
  }) {
    final sp = staff.staffSpace;
    int minCol = clefComps.first.minCol;
    int maxCol = clefComps.first.maxCol;
    int minRow = clefComps.first.minRow;
    int maxRow = clefComps.first.maxRow;

    for (final comp in clefComps) {
      if (comp.minCol < minCol) minCol = comp.minCol;
      if (comp.maxCol > maxCol) maxCol = comp.maxCol;
      if (comp.minRow < minRow) minRow = comp.minRow;
      if (comp.maxRow > maxRow) maxRow = comp.maxRow;
    }

    final totalW = (maxCol - minCol + 1).toDouble();
    final totalH = (maxRow - minRow + 1).toDouble();
    final vecMinY = ((imgH - 1) - maxRow).toDouble();
    final vecMaxY = ((imgH - 1) - minRow).toDouble();
    final vecCenterY = (vecMinY + vecMaxY) / 2.0;

    outGlyphs.add(
      OmrGlyphPrimitive(
        x: minCol.toDouble(),
        y: vecMinY,
        width: totalW,
        height: totalH,
        isFilled: false,
        isClosed: false,
        hasCurve: true,
      ),
    );

    // 1. Clave de Sol: excede significativamente el limite superior/inferior del pentagrama
    if (totalH >= sp * 4.6 &&
        (vecMaxY > staff.topY + sp * 0.35 ||
            vecMinY < staff.bottomY - sp * 0.25)) {
      return theory.ClefType.treble;
    }

    // 2. Clave de Fa: dos puntos pequenos alineados verticalmente alrededor de Linea 4
    final smallDots = clefComps
        .where((c) => c.width <= sp * 0.65 && c.height <= sp * 0.65)
        .toList();
    final line4Y = staff.lineY[3];
    for (int i = 0; i < smallDots.length; i++) {
      for (int j = i + 1; j < smallDots.length; j++) {
        final a = smallDots[i];
        final b = smallDots[j];
        if ((a.centerX - b.centerX).abs() <= sp * 0.5) {
          final ay = a.vecCenterY(imgH);
          final by = b.vecCenterY(imgH);
          final upperY = math.max(ay, by);
          final lowerY = math.min(ay, by);
          if ((upperY - (line4Y + sp * 0.45)).abs() <= sp * 0.45 &&
              (lowerY - (line4Y - sp * 0.45)).abs() <= sp * 0.45) {
            return theory.ClefType.bass;
          }
        }
      }
    }

    // 3. Clave de Do (Alto / Tenor): barras verticales fuertes en el tercio izquierdo
    final leftCols = math.max(1, ((maxCol - minCol + 1) * 0.45).round());
    int leftStrongCols = 0;
    for (int c = minCol; c < minCol + leftCols; c++) {
      int colSum = 0;
      for (int r = minRow; r <= maxRow; r++) {
        if (cleaned[r * imgW + c] == 1) colSum++;
      }
      if (colSum >= totalH * 0.72) {
        leftStrongCols++;
      }
    }

    if (leftStrongCols >= 2 && totalH >= sp * 3.0) {
      final distLine3 = (vecCenterY - staff.lineY[2]).abs();
      final distLine4 = (vecCenterY - staff.lineY[3]).abs();
      return distLine4 < distLine3
          ? theory.ClefType.tenor
          : theory.ClefType.alto;
    }

    return null;
  }

  ({
    ({double cx, double pitchY, OmrAccidentalKind kind})? accidental,
    ({double cx, double cy, int digit})? digit,
  })
  classifyBitmapHeaderComponent({
    required OmrRasterComponent comp,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
  }) {
    final sp = staff.staffSpace;
    final w = comp.width.toDouble();
    final h = comp.height.toDouble();
    final vecCenterY = comp.vecCenterY(imgH);

    // 1. Verificar Sostenido (#): 2 columnas verticales fuertes y 2 filas horizontales fuertes
    if (h >= sp * 1.1 && h <= sp * 2.8 && w >= sp * 0.4 && w <= sp * 1.5) {
      final colHeights = List<int>.filled(comp.width, 0);
      final rowWidths = List<int>.filled(comp.height, 0);
      for (final (cc, cr) in comp.points) {
        colHeights[cc - comp.minCol]++;
        rowWidths[cr - comp.minRow]++;
      }

      final vPeaks = _countPeaks(colHeights, (h * 0.60).ceil());
      final hPeaks = _countPeaks(rowWidths, (w * 0.55).ceil());

      if (vPeaks >= 2 && hPeaks >= 2) {
        return (
          accidental: (
            cx: comp.centerX,
            pitchY: vecCenterY,
            kind: OmrAccidentalKind.sharp,
          ),
          digit: null,
        );
      }

      // 2. Verificar Bemol (b): 1 barra vertical fuerte izquierda + masa en mitad inferior derecha
      final leftThird = math.max(1, (comp.width * 0.38).ceil());
      int bestLeftCol = 0;
      int bestLeftCount = 0;
      for (int c = 0; c < leftThird; c++) {
        if (colHeights[c] > bestLeftCount) {
          bestLeftCount = colHeights[c];
          bestLeftCol = c;
        }
      }

      if (bestLeftCount >= (h * 0.70).round() && vPeaks == 1) {
        int upperRight = 0;
        int lowerRight = 0;
        int topArchRight = 0;
        double bellyRowSum = 0.0;
        int bellyCount = 0;
        final midRelRow = comp.height * 0.5;
        final topArchLimit = math.max(1, (comp.height * 0.25).ceil());
        for (final (cc, cr) in comp.points) {
          final rc = cc - comp.minCol;
          final rr = cr - comp.minRow;
          if (rc > bestLeftCol + 1) {
            if (rr < topArchLimit) {
              topArchRight++;
            }
            if (rr < midRelRow) {
              upperRight++;
            } else {
              lowerRight++;
              bellyRowSum += cr;
              bellyCount++;
            }
          }
        }
        final topArchArea =
            topArchLimit * math.max(1, comp.width - bestLeftCol - 2);
        final topArchDensity = topArchRight / topArchArea;
        if (topArchDensity < 0.15 &&
            bellyCount >= 3 &&
            lowerRight > upperRight * 1.5) {
          final bellyCenterRow = bellyRowSum / bellyCount;
          final pitchY = (imgH - 1) - bellyCenterRow;
          return (
            accidental: (
              cx: comp.centerX,
              pitchY: pitchY,
              kind: OmrAccidentalKind.flat,
            ),
            digit: null,
          );
        }
      }
    }

    // 3. Verificar Digito de Metrica (en mitad superior o inferior del pentagrama)
    if (h >= sp * 0.9 &&
        h <= sp * 2.3 &&
        w >= sp * 0.25 &&
        w <= sp * 1.8 &&
        vecCenterY >= staff.bottomY - sp * 0.4 &&
        vecCenterY <= staff.topY + sp * 0.4) {
      final digit = const OmrDigitRecognizer().classifyBinaryComponentDigit(
        comp,
        cleaned,
        imgW,
      );
      if (digit != null) {
        return (
          accidental: null,
          digit: (cx: comp.centerX, cy: vecCenterY, digit: digit),
        );
      }
    }

    return (accidental: null, digit: null);
  }

  int _countPeaks(List<int> counts, int minThreshold) {
    int peaks = 0;
    bool inPeak = false;
    for (final v in counts) {
      if (v >= minThreshold) {
        if (!inPeak) {
          peaks++;
          inPeak = true;
        }
      } else {
        inPeak = false;
      }
    }
    return peaks;
  }

  void decomposeBitmapNoteComponent({
    required OmrRasterComponent comp,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
    required List<OmrLine> outLines,
    required List<OmrRect> outRects,
  }) {
    final sp = staff.staffSpace;
    final cw = comp.width;

    final colMinRow = List<int>.filled(cw, comp.maxRow + 1);
    final colMaxRow = List<int>.filled(cw, comp.minRow - 1);
    final colCount = List<int>.filled(cw, 0);

    for (final (cc, cr) in comp.points) {
      final rc = cc - comp.minCol;
      colCount[rc]++;
      if (cr < colMinRow[rc]) colMinRow[rc] = cr;
      if (cr > colMaxRow[rc]) colMaxRow[rc] = cr;
    }

    // Identificar columnas pertenecientes a plicas verticales
    final stemMaskCols = List<bool>.filled(cw, false);
    int c = 0;
    while (c < cw) {
      final span = colMaxRow[c] - colMinRow[c] + 1;
      if (span >= sp * 1.6 && colCount[c] >= sp * 1.4) {
        int endC = c;
        int sMinR = colMinRow[c];
        int sMaxR = colMaxRow[c];
        while (endC + 1 < cw &&
            (colMaxRow[endC + 1] - colMinRow[endC + 1] + 1) >= sp * 1.6) {
          endC++;
          if (colMinRow[endC] < sMinR) sMinR = colMinRow[endC];
          if (colMaxRow[endC] > sMaxR) sMaxR = colMaxRow[endC];
        }
        final runWidth = endC - c + 1;
        if (runWidth <= math.max(3, (sp * 0.35).round())) {
          for (int k = c; k <= endC; k++) {
            stemMaskCols[k] = true;
          }
          final stemX = comp.minCol + (c + endC) / 2.0;
          outLines.add(
            OmrLine(
              x1: stemX,
              y1: ((imgH - 1) - sMaxR).toDouble(),
              x2: stemX,
              y2: ((imgH - 1) - sMinR).toDouble(),
            ),
          );
        }
        c = endC + 1;
      } else {
        c++;
      }
    }

    // Extraer cabezas de nota (bloques horizontales contiguos de columnas sin plica)
    int nc = 0;
    while (nc < cw) {
      final span = colMaxRow[nc] - colMinRow[nc] + 1;
      if (!stemMaskCols[nc] && span >= sp * 0.35 && span <= sp * 1.35) {
        int endNc = nc;
        int nMinR = colMinRow[nc];
        int nMaxR = colMaxRow[nc];
        while (endNc + 1 < cw &&
            !stemMaskCols[endNc + 1] &&
            (colMaxRow[endNc + 1] - colMinRow[endNc + 1] + 1) >= sp * 0.35 &&
            (colMaxRow[endNc + 1] - colMinRow[endNc + 1] + 1) <= sp * 1.35) {
          endNc++;
          if (colMinRow[endNc] < nMinR) nMinR = colMinRow[endNc];
          if (colMaxRow[endNc] > nMaxR) nMaxR = colMaxRow[endNc];
        }

        // Incluir columna de plica inmediatamente contigua si pertenece al ancho de la cabeza
        int boxMinC = comp.minCol + nc;
        int boxMaxC = comp.minCol + endNc;
        if (nc > 0 && stemMaskCols[nc - 1]) boxMinC--;
        if (endNc + 1 < cw && stemMaskCols[endNc + 1]) boxMaxC++;

        final nw = (boxMaxC - boxMinC + 1).toDouble();
        final nh = (nMaxR - nMinR + 1).toDouble();
        if (nw >= sp * 0.45 &&
            nw <= sp * 2.2 &&
            nh >= sp * 0.45 &&
            nh <= sp * 1.5) {
          // Evaluar nucleo interior para distinguir cabeza rellena vs hueca
          final coreC0 = boxMinC + (nw * 0.25).ceil();
          final coreC1 = boxMaxC - (nw * 0.25).ceil();
          final coreR0 = nMinR + (nh * 0.25).ceil();
          final coreR1 = nMaxR - (nh * 0.25).ceil();
          int coreInk = 0;
          int coreTotal = 0;
          for (int rr = coreR0; rr <= coreR1; rr++) {
            for (int cc = coreC0; cc <= coreC1; cc++) {
              coreTotal++;
              if (cleaned[rr * imgW + cc] == 1) coreInk++;
            }
          }
          final isFilled = coreTotal > 0 ? (coreInk / coreTotal) >= 0.45 : true;

          outRects.add(
            OmrRect(
              x: boxMinC.toDouble(),
              y: ((imgH - 1) - nMaxR).toDouble(),
              width: nw,
              height: nh,
              isFilled: isFilled,
            ),
          );
        }
        nc = endNc + 1;
      } else {
        nc++;
      }
    }
  }
}
