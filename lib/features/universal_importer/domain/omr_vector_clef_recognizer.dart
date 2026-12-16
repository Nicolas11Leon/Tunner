import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;
import 'omr_models.dart';

class OmrVectorClefRecognizer {
  const OmrVectorClefRecognizer();

  ({theory.ClefType? clef, double clefEndX}) detectClefForStaff({
    required StaffSystem staff,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<OmrGlyphPrimitive> glyphs,
    theory.ClefType? overrideClef,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final zoneMinX = staff.startX - sp * 0.5;
    final zoneMaxX = math.min(staff.endX, staff.startX + sp * 5.2);
    final zoneMinY = staff.bottomY - sp * 2.5;
    final zoneMaxY = staff.topY + sp * 2.8;

    // Excluir linea vertical de inicio de sistema exactamente sobre staff.startX
    bool isSystemStartBar(OmrLine l) =>
        l.isVertical &&
        (l.midX - staff.startX).abs() <= math.max(2.0, sp * 0.25);

    double trackedMaxX = staff.startX;

    // 2a. Buscar pares de puntos de Clave de Fa en espacios 3 y 4 (alrededor de Linea 4)
    final line4Y = staff.lineY[3];
    final smallDots = <({int idx, OmrRect rect})>[];
    for (int i = 0; i < rects.length; i++) {
      final r = rects[i];
      if (r.centerX < zoneMinX || r.centerX > zoneMaxX) continue;
      if (r.centerY < zoneMinY || r.centerY > zoneMaxY) continue;
      if (r.width <= sp * 0.65 && r.height <= sp * 0.65) {
        smallDots.add((idx: i, rect: r));
      }
    }

    int? bassTopDotIdx;
    int? bassBotDotIdx;
    double bassDotsX = 0.0;
    for (int i = 0; i < smallDots.length; i++) {
      for (int j = i + 1; j < smallDots.length; j++) {
        final a = smallDots[i];
        final b = smallDots[j];
        if ((a.rect.centerX - b.rect.centerX).abs() > sp * 0.5) continue;
        final upper = a.rect.centerY >= b.rect.centerY ? a : b;
        final lower = a.rect.centerY >= b.rect.centerY ? b : a;
        final upperDiff = (upper.rect.centerY - (line4Y + sp * 0.45)).abs();
        final lowerDiff = (lower.rect.centerY - (line4Y - sp * 0.45)).abs();
        if (upperDiff <= sp * 0.45 && lowerDiff <= sp * 0.45) {
          bassTopDotIdx = upper.idx;
          bassBotDotIdx = lower.idx;
          bassDotsX = math.max(upper.rect.maxX, lower.rect.maxX);
          break;
        }
      }
      if (bassTopDotIdx != null) break;
    }

    // 2b. Buscar curvas de clave en la zona izquierda
    final clefGlyphs = glyphs.where((g) {
      return g.centerX >= zoneMinX &&
          g.centerX <= zoneMaxX &&
          g.centerY >= zoneMinY &&
          g.centerY <= zoneMaxY &&
          g.height >= sp * 1.8;
    }).toList();

    // 2c. Buscar barras verticales paralelas de Clave de Do (Alto / Tenor)
    final cClefBars = <({int idx, OmrLine line})>[];
    for (int i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (!l.isVertical || isSystemStartBar(l)) continue;
      if (l.midX <= staff.startX + 1.0 || l.midX > zoneMaxX) continue;
      if (l.minY < zoneMinY || l.maxY > zoneMaxY) continue;
      if (l.length >= sp * 2.8 && l.length <= sp * 4.8) {
        cClefBars.add((idx: i, line: l));
      }
    }
    cClefBars.sort((a, b) => a.line.midX.compareTo(b.line.midX));

    // Buscar par de barras paralelas cercanas (dx en [0.1*sp .. 1.1*sp])
    ({int idxA, int idxB, double midY, double maxX})? cClefPair;
    for (int i = 0; i + 1 < cClefBars.length; i++) {
      final a = cClefBars[i];
      final b = cClefBars[i + 1];
      final dx = (b.line.midX - a.line.midX).abs();
      if (dx >= sp * 0.1 &&
          dx <= sp * 1.1 &&
          (a.line.midY - b.line.midY).abs() <= sp * 0.5) {
        cClefPair = (
          idxA: a.idx,
          idxB: b.idx,
          midY: (a.line.midY + b.line.midY) / 2.0,
          maxX: math.max(a.line.maxX, b.line.maxX),
        );
        break;
      }
    }

    // Tambien considerar pares de barra + rectangulo vertical delgado (SmuflGlyphPathEngine)
    if (cClefPair == null && cClefBars.isNotEmpty) {
      for (final bar in cClefBars) {
        for (int rIdx = 0; rIdx < rects.length; rIdx++) {
          final r = rects[rIdx];
          if (r.centerX < zoneMinX || r.centerX > zoneMaxX) continue;
          if (r.width <= sp * 0.5 &&
              r.height >= sp * 2.8 &&
              (r.centerX - bar.line.midX).abs() <= sp * 1.1) {
            cClefPair = (
              idxA: bar.idx,
              idxB: -1,
              midY: (bar.line.midY + r.centerY) / 2.0,
              maxX: math.max(bar.line.maxX, r.maxX),
            );
            consumedRectIndices.add(rIdx);
            break;
          }
        }
        if (cClefPair != null) break;
      }
    }

    // Decidir clave final
    theory.ClefType? detected = overrideClef;

    if (detected == null) {
      // Caso 1: Texto explicito SMuFL
      for (final t in texts) {
        if (t.x < zoneMinX || t.x > zoneMaxX) continue;
        if (t.y < zoneMinY || t.y > zoneMaxY) continue;
        final trimmed = t.text.trim();
        if (trimmed == '\u{1D11E}') {
          detected = theory.ClefType.treble;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
        if (trimmed == '\u{1D122}') {
          detected = theory.ClefType.bass;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
        if (trimmed == '\u{1D121}') {
          detected = (t.y - staff.lineY[3]).abs() < (t.y - staff.lineY[2]).abs()
              ? theory.ClefType.tenor
              : theory.ClefType.alto;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
      }
    }

    if (detected == null && bassTopDotIdx != null && bassBotDotIdx != null) {
      detected = theory.ClefType.bass;
    }

    if (detected == null && cClefPair != null) {
      // Evaluar centro vertical combinado (barras + curva adyacente)
      double combinedMidY = cClefPair.midY;
      for (final g in clefGlyphs) {
        if (g.x >= cClefPair.maxX - sp * 0.5 &&
            g.x <= cClefPair.maxX + sp * 1.5) {
          combinedMidY = (combinedMidY + g.centerY) / 2.0;
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
      }
      final distLine3 = (combinedMidY - staff.lineY[2]).abs();
      final distLine4 = (combinedMidY - staff.lineY[3]).abs();
      detected = distLine4 < distLine3
          ? theory.ClefType.tenor
          : theory.ClefType.alto;
    }

    if (detected == null) {
      // Clave de Sol: glifo alto que sobrepasa la Linea 5 o cae bajo la Linea 1
      for (final g in clefGlyphs) {
        final spansBeyondStaff =
            g.height >= sp * 4.5 &&
            (g.maxY > staff.topY + sp * 0.35 ||
                g.minY < staff.bottomY - sp * 0.25);
        if (spansBeyondStaff) {
          detected = theory.ClefType.treble;
          trackedMaxX = math.max(trackedMaxX, g.maxX);
          break;
        }
      }
    }

    if (detected == null) {
      // Buscar espina vertical larga de Clave de Sol sin glifo curvo
      for (int i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (!l.isVertical || isSystemStartBar(l)) continue;
        if (l.midX <= staff.startX + 1.0 || l.midX > zoneMaxX) continue;
        if (l.length >= sp * 4.8 &&
            (l.maxY > staff.topY + sp * 0.35 ||
                l.minY < staff.bottomY - sp * 0.25)) {
          detected = theory.ClefType.treble;
          consumedLineIndices.add(i);
          trackedMaxX = math.max(trackedMaxX, l.maxX);
          break;
        }
      }
    }

    // Marcar como consumidas todas las primitivas que forman parte de la clave detectada
    if (detected != null) {
      if (detected == theory.ClefType.bass) {
        if (bassTopDotIdx != null) consumedRectIndices.add(bassTopDotIdx);
        if (bassBotDotIdx != null) consumedRectIndices.add(bassBotDotIdx);
        trackedMaxX = math.max(trackedMaxX, bassDotsX);
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        // Consumir punto ancla en Linea 4 o curvas pequenas de la Clave de Fa
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <= math.max(trackedMaxX, staff.startX + sp * 3.5) &&
              r.centerY >= staff.bottomY - sp * 0.5 &&
              r.centerY <= staff.topY + sp * 0.5) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      } else if (detected == theory.ClefType.alto ||
          detected == theory.ClefType.tenor) {
        if (cClefPair != null) {
          consumedLineIndices.add(cClefPair.idxA);
          if (cClefPair.idxB >= 0) consumedLineIndices.add(cClefPair.idxB);
          trackedMaxX = math.max(trackedMaxX, cClefPair.maxX);
        }
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <=
                  math.max(trackedMaxX + sp * 0.5, staff.startX + sp * 3.5) &&
              r.centerY >= zoneMinY &&
              r.centerY <= zoneMaxY) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      } else {
        // Clave de Sol: consumir punto terminal inferior y posibles rectangulos dentro del glifo
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        for (int i = 0; i < lines.length; i++) {
          final l = lines[i];
          if (isSystemStartBar(l)) continue;
          if (l.minX >= zoneMinX &&
              l.maxX <=
                  math.max(trackedMaxX + sp * 0.5, staff.startX + sp * 2.5) &&
              (l.minY < staff.bottomY || l.maxY > staff.topY)) {
            consumedLineIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, l.maxX);
          }
        }
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <=
                  math.max(trackedMaxX + sp * 0.3, staff.startX + sp * 2.5) &&
              r.centerY >= zoneMinY &&
              r.centerY <= zoneMaxY &&
              (r.centerY < staff.bottomY || r.width < sp * 0.65)) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      }
    }

    return (
      clef: detected,
      clefEndX: detected != null ? trackedMaxX + 1.0 : staff.startX,
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Deteccion de Alteraciones (#, b, n) y Armadura de Clave
  // ---------------------------------------------------------------------------
}
