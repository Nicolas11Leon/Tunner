import 'dart:math' as math;
import 'dart:typed_data';

import 'omr_models.dart';
import 'omr_raster_component.dart';

class OmrDigitRecognizer {
  const OmrDigitRecognizer();

  int? classifyVectorStrokeDigit(List<OmrLine> segs) {
    if (segs.isEmpty) return null;
    double minX = double.infinity;
    double maxX = -double.infinity;
    double minY = double.infinity;
    double maxY = -double.infinity;

    for (final s in segs) {
      if (s.minX < minX) minX = s.minX;
      if (s.maxX > maxX) maxX = s.maxX;
      if (s.minY < minY) minY = s.minY;
      if (s.maxY > maxY) maxY = s.maxY;
    }

    final bw = maxX - minX;
    final bh = maxY - minY;
    if (bh <= 1.0) return null;
    if (bw / bh <= 0.36) return 1;

    const gw = 15;
    const gh = 21;
    final grid = Uint8List(gw * gh);
    final padX = math.max(bw, 1.0);

    for (final s in segs) {
      final steps = math.max(12, (s.length * 2.0).ceil());
      for (int k = 0; k <= steps; k++) {
        final t = k / steps;
        final px = s.x1 + t * (s.x2 - s.x1);
        final py = s.y1 + t * (s.y2 - s.y1);
        final col = (((px - minX) / padX) * (gw - 1)).round().clamp(0, gw - 1);
        final row = ((1.0 - ((py - minY) / bh)) * (gh - 1)).round().clamp(
          0,
          gh - 1,
        );
        grid[row * gw + col] = 1;
      }
    }

    return _classifyNormalizedGrid15x21(grid, origWidth: bw, origHeight: bh);
  }

  int? classifyBinaryComponentDigit(
    OmrRasterComponent comp,
    Uint8List cleaned,
    int imgW,
  ) {
    final bw = comp.width.toDouble();
    final bh = comp.height.toDouble();
    if (bh <= 2.0) return null;
    if (bw / bh <= 0.36) return 1;

    const gw = 15;
    const gh = 21;
    final grid = Uint8List(gw * gh);

    for (int gr = 0; gr < gh; gr++) {
      final srcRow =
          comp.minRow + ((gr / (gh - 1)) * (comp.height - 1)).round();
      for (int gc = 0; gc < gw; gc++) {
        final srcCol =
            comp.minCol + ((gc / (gw - 1)) * (comp.width - 1)).round();
        if (cleaned[srcRow * imgW + srcCol] == 1) {
          grid[gr * gw + gc] = 1;
        }
      }
    }

    return _classifyNormalizedGrid15x21(grid, origWidth: bw, origHeight: bh);
  }

  static const Map<int, List<String>> _canonicalDigitTemplates = {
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

  int _classifyNormalizedGrid15x21(
    Uint8List grid, {
    required double origWidth,
    required double origHeight,
  }) {
    if (origWidth / origHeight <= 0.36) return 1;
    const gw = 15;
    const gh = 21;

    // 1. Conteo topologico de agujeros cerrados (flood fill desde borde expandido)
    const pw = gw + 2;
    const ph = gh + 2;
    final visited = Uint8List(pw * ph);
    final queue = <int>[];

    bool isInkPadded(int pr, int pc) {
      if (pr <= 0 || pr >= ph - 1 || pc <= 0 || pc >= pw - 1) return false;
      return grid[(pr - 1) * gw + (pc - 1)] == 1;
    }

    visited[0] = 1;
    queue.add(0);
    int head = 0;
    while (head < queue.length) {
      final pos = queue[head++];
      final r = pos ~/ pw;
      final c = pos % pw;
      for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        final nr = r + dr;
        final nc = c + dc;
        if (nr < 0 || nr >= ph || nc < 0 || nc >= pw) continue;
        final nPos = nr * pw + nc;
        if (visited[nPos] == 1 || isInkPadded(nr, nc)) continue;
        visited[nPos] = 1;
        queue.add(nPos);
      }
    }

    final holes = <({double centerRowNorm, double heightNorm})>[];
    for (int r = 1; r < ph - 1; r++) {
      for (int c = 1; c < pw - 1; c++) {
        final pos = r * pw + c;
        if (visited[pos] == 1 || isInkPadded(r, c)) continue;
        final hQueue = <int>[pos];
        visited[pos] = 1;
        int hHead = 0;
        int minR = r;
        int maxR = r;
        int count = 0;
        int sumR = 0;
        while (hHead < hQueue.length) {
          final cur = hQueue[hHead++];
          final cr = cur ~/ pw;
          final cc = cur % pw;
          count++;
          sumR += cr - 1;
          if (cr < minR) minR = cr;
          if (cr > maxR) maxR = cr;
          for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
            final nr = cr + dr;
            final nc = cc + dc;
            if (nr <= 0 || nr >= ph - 1 || nc <= 0 || nc >= pw - 1) continue;
            final nPos = nr * pw + nc;
            if (visited[nPos] == 1 || isInkPadded(nr, nc)) continue;
            visited[nPos] = 1;
            hQueue.add(nPos);
          }
        }
        if (count >= 4) {
          holes.add((
            centerRowNorm: (sumR / count) / (gh - 1),
            heightNorm: (maxR - minR + 1) / gh,
          ));
        }
      }
    }

    // 2. Cargas zonales
    double rowMaxInk(int r0, int r1) {
      double best = 0.0;
      for (int r = r0; r <= r1; r++) {
        int sum = 0;
        for (int c = 0; c < gw; c++) {
          sum += grid[r * gw + c];
        }
        final ratio = sum / gw;
        if (ratio > best) best = ratio;
      }
      return best;
    }

    double regionInk(int r0, int r1, int c0, int c1) {
      int sum = 0;
      int total = 0;
      for (int r = r0; r <= r1; r++) {
        for (int c = c0; c <= c1; c++) {
          sum += grid[r * gw + c];
          total++;
        }
      }
      return total > 0 ? sum / total : 0.0;
    }

    final topBar = rowMaxInk(0, 3);
    final midBar = rowMaxInk(8, 12);
    final botBar = rowMaxInk(17, 20);
    final upperLeft = regionInk(3, 8, 0, 2);
    final upperRight = regionInk(3, 8, 12, 14);
    final lowerLeft = regionInk(12, 17, 0, 2);
    final lowerRight = regionInk(12, 17, 12, 14);

    if (holes.length >= 2) {
      return 8;
    }

    if (holes.length == 1) {
      final hole = holes.first;
      if (hole.heightNorm >= 0.45 && topBar >= 0.45 && botBar >= 0.45) {
        return 0;
      }
      if (hole.centerRowNorm >= 0.53) {
        return 6;
      }
      if (hole.centerRowNorm <= 0.47) {
        if (botBar < 0.35 && topBar < 0.50) {
          return 4;
        }
        return 9;
      }
      if (botBar < 0.35 && topBar < 0.50) return 4;
      if (topBar >= 0.45 && botBar >= 0.45) return 0;
    }

    // Reglas sin agujero cerrado (1, 2, 3, 4 abierto, 5, 7)
    if (topBar < 0.45 &&
        botBar < 0.45 &&
        midBar >= 0.55 &&
        upperLeft >= 0.25 &&
        upperRight >= 0.25 &&
        lowerRight >= 0.25 &&
        lowerLeft < 0.22) {
      return 4;
    }

    if (topBar >= 0.50 && botBar < 0.38 && midBar < 0.45 && upperLeft < 0.25) {
      return 7;
    }

    if (topBar >= 0.45 && botBar >= 0.45) {
      if (upperRight > upperLeft + 0.12 && lowerLeft > lowerRight + 0.12) {
        return 2;
      }
      if (upperLeft > upperRight + 0.12 && lowerRight > lowerLeft + 0.12) {
        return 5;
      }
      if (upperRight > upperLeft + 0.12 && lowerRight > lowerLeft + 0.12) {
        return 3;
      }
    }

    // Desempate mediante IoU contra plantillas canonicas 5x7
    int bestDigit = 1;
    double bestScore = -1.0;
    for (final entry in _canonicalDigitTemplates.entries) {
      final tpl = entry.value;
      int inter = 0;
      int union = 0;
      for (int r = 0; r < gh; r++) {
        final tr = ((r / (gh - 1)) * 6).round();
        for (int c = 0; c < gw; c++) {
          final tc = ((c / (gw - 1)) * 4).round();
          final gVal = grid[r * gw + c] == 1;
          final tVal = tpl[tr][tc] == '1';
          if (gVal && tVal) inter++;
          if (gVal || tVal) union++;
        }
      }
      final iou = union > 0 ? inter / union : 0.0;
      if (iou > bestScore) {
        bestScore = iou;
        bestDigit = entry.key;
      }
    }

    return bestDigit;
  }
}
