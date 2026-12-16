import 'dart:math' as math;
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

import 'omr_accidental_kind.dart';
import 'omr_detected_accidental.dart';
import 'omr_digit_recognizer.dart';
import 'omr_models.dart';

class OmrVectorHeaderRecognizer {
  const OmrVectorHeaderRecognizer();

  /// Posiciones canonicas de sostenidos en semiespacios sobre la Linea 1 por clave.
  static const Map<theory.ClefType, List<int>> _canonicalSharpsByClef = {
    theory.ClefType.treble: [8, 5, 9, 6, 3, 7, 4],
    theory.ClefType.bass: [6, 3, 7, 4, 1, 5, 2],
    theory.ClefType.alto: [7, 4, 8, 5, 2, 6, 3],
    theory.ClefType.tenor: [2, 6, 3, 7, 4, 8, 5],
  };

  /// Posiciones canonicas de bemoles en semiespacios sobre la Linea 1 por clave.
  static const Map<theory.ClefType, List<int>> _canonicalFlatsByClef = {
    theory.ClefType.treble: [4, 7, 3, 6, 2, 5, 1],
    theory.ClefType.bass: [2, 5, 1, 4, 0, 3, -1],
    theory.ClefType.alto: [3, 6, 2, 5, 1, 4, 0],
    theory.ClefType.tenor: [5, 8, 4, 7, 3, 6, 2],
  };

  List<OmrDetectedAccidental> detectVectorAccidentalsForStaff({
    required StaffSystem staff,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final minY = staff.bottomY - sp * 4.5;
    final maxY = staff.topY + sp * 4.5;

    final verticalCandidates = <({int idx, OmrLine line})>[];
    final crossbarCandidates = <({int idx, OmrLine line})>[];

    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.midX < staff.startX || l.midX > staff.endX) continue;
      if (l.maxY < minY || l.minY > maxY) continue;

      if (l.isVertical && l.length >= sp * 0.9 && l.length <= sp * 3.0) {
        verticalCandidates.add((idx: i, line: l));
      } else if (!l.isVertical &&
          l.length >= sp * 0.35 &&
          l.length <= sp * 1.8 &&
          (l.maxY - l.minY) <= sp * 0.8) {
        // Excluir lineas del propio pentagrama
        final onStaffLine = staff.lineY.any(
          (ly) => (l.midY - ly).abs() <= 1.2 && l.length >= 25.0,
        );
        if (!onStaffLine) {
          crossbarCandidates.add((idx: i, line: l));
        }
      }
    }

    verticalCandidates.sort((a, b) => a.line.midX.compareTo(b.line.midX));
    final usedLines = <int>{};
    final usedRects = <int>{};
    final detected = <OmrDetectedAccidental>[];

    // 3a. Sostenidos (#) y Becuadros (n): pares de barras verticales cruzadas por 2 travesanos
    for (int i = 0; i < verticalCandidates.length; i++) {
      final v1 = verticalCandidates[i];
      if (usedLines.contains(v1.idx)) continue;

      for (int j = i + 1; j < verticalCandidates.length; j++) {
        final v2 = verticalCandidates[j];
        if (usedLines.contains(v2.idx)) continue;

        final dx = v2.line.midX - v1.line.midX;
        if (dx > sp * 1.0) break;
        if (dx < sp * 0.2) continue;

        if ((v1.line.midY - v2.line.midY).abs() > sp * 0.95) continue;

        final pairMinX = v1.line.midX - sp * 0.55;
        final pairMaxX = v2.line.midX + sp * 0.55;
        final pairMinY = math.min(v1.line.minY, v2.line.minY);
        final pairMaxY = math.max(v1.line.maxY, v2.line.maxY);

        final bars = <({int idx, OmrLine line})>[];
        for (final cb in crossbarCandidates) {
          if (usedLines.contains(cb.idx)) continue;
          if (cb.line.minX <= v1.line.midX + 1.2 &&
              cb.line.maxX >= v2.line.midX - 1.2 &&
              cb.line.minX >= pairMinX - sp * 0.3 &&
              cb.line.maxX <= pairMaxX + sp * 0.3 &&
              cb.line.midY >= pairMinY &&
              cb.line.midY <= pairMaxY) {
            bars.add(cb);
          }
        }

        if (bars.length >= 2) {
          // Distinguir sostenido (#) vs becuadro (n)
          final v1OverhangTop = v1.line.maxY - v2.line.maxY;
          final v2OverhangBot = v1.line.minY - v2.line.minY;
          final avgSpan = (v1.line.length + v2.line.length) / 2.0;
          final barsInsideExactly = bars.every(
            (b) =>
                b.line.minX >= v1.line.midX - 1.2 &&
                b.line.maxX <= v2.line.midX + 1.2,
          );
          final isNatural =
              (v1OverhangTop > sp * 0.2 && v2OverhangBot > sp * 0.2) ||
              (barsInsideExactly &&
                  bars.every((b) => b.line.length <= dx * 1.35));

          final pitchY =
              bars.map((b) => b.line.midY).reduce((a, b) => a + b) /
              bars.length;
          final consumedL = <int>{v1.idx, v2.idx, ...bars.map((b) => b.idx)};
          usedLines.addAll(consumedL);

          if (avgSpan >= sp * 0.9) {
            detected.add(
              OmrDetectedAccidental(
                kind: isNatural
                    ? OmrAccidentalKind.natural
                    : OmrAccidentalKind.sharp,
                centerX: (v1.line.midX + v2.line.midX) / 2.0,
                pitchY: pitchY,
                minX: math.min(
                  v1.line.minX,
                  bars.map((b) => b.line.minX).reduce(math.min),
                ),
                maxX: math.max(
                  v2.line.maxX,
                  bars.map((b) => b.line.maxX).reduce(math.max),
                ),
                consumedLineIndices: consumedL,
                consumedRectIndices: const {},
              ),
            );
          }
          break;
        }
      }
    }

    // 3b. Bemoles (b): plica vertical izquierda + bucle inferior derecho
    for (final v in verticalCandidates) {
      if (usedLines.contains(v.idx)) continue;

      for (int rIdx = 0; rIdx < rects.length; rIdx++) {
        if (consumedRectIndices.contains(rIdx) || usedRects.contains(rIdx)) {
          continue;
        }
        final r = rects[rIdx];
        if (r.width < sp * 0.25 ||
            r.width > sp * 1.15 ||
            r.height < sp * 0.35 ||
            r.height > sp * 1.15) {
          continue;
        }

        // Bucle a la derecha del trazo vertical, en la mitad inferior de la plica
        final touchesLeftStem =
            r.x >= v.line.midX - sp * 0.3 && r.x <= v.line.midX + sp * 0.4;
        final inLowerHalf =
            r.centerY <= v.line.midY + sp * 0.2 &&
            r.y >= v.line.minY - sp * 0.35;
        final stemExtendsAbove = (v.line.maxY - r.maxY) >= sp * 0.35;

        if (touchesLeftStem && inLowerHalf && stemExtendsAbove) {
          usedLines.add(v.idx);
          usedRects.add(rIdx);
          detected.add(
            OmrDetectedAccidental(
              kind: OmrAccidentalKind.flat,
              centerX: r.centerX,
              pitchY: r.centerY,
              minX: math.min(v.line.minX, r.x),
              maxX: r.maxX,
              consumedLineIndices: {v.idx},
              consumedRectIndices: {rIdx},
            ),
          );
          break;
        }
      }
    }

    detected.sort((a, b) => a.centerX.compareTo(b.centerX));
    return detected;
  }

  ({bool hasKeySig, int fifths, double keySigEndX}) detectKeySignatureForStaff({
    required StaffSystem staff,
    required theory.ClefType clef,
    required double clefEndX,
    required List<OmrDetectedAccidental> vectorAccidentals,
    required List<({double cx, double pitchY, OmrAccidentalKind kind})>
    bitmapAccidentals,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final maxKeyEndX = math.min(staff.endX, clefEndX + sp * 12.0);

    // Combinar candidatos en el rango de armadura
    final candidates =
        <
            ({
              double cx,
              double pitchY,
              double maxX,
              OmrAccidentalKind kind,
              OmrDetectedAccidental? vec,
            })
          >[
            for (final acc in vectorAccidentals)
              if (acc.centerX > clefEndX - 1.0 &&
                  acc.centerX <= maxKeyEndX &&
                  acc.kind != OmrAccidentalKind.natural)
                (
                  cx: acc.centerX,
                  pitchY: acc.pitchY,
                  maxX: acc.maxX,
                  kind: acc.kind,
                  vec: acc,
                ),
            for (final bAcc in bitmapAccidentals)
              if (bAcc.cx > clefEndX - 1.0 &&
                  bAcc.cx <= maxKeyEndX &&
                  bAcc.kind != OmrAccidentalKind.natural)
                (
                  cx: bAcc.cx,
                  pitchY: bAcc.pitchY,
                  maxX: bAcc.cx + sp * 0.5,
                  kind: bAcc.kind,
                  vec: null,
                ),
          ]
          ..sort((a, b) => a.cx.compareTo(b.cx));

    if (candidates.isEmpty) {
      return (hasKeySig: false, fifths: 0, keySigEndX: clefEndX);
    }

    final firstKind = candidates.first.kind;
    final expectedSteps = firstKind == OmrAccidentalKind.sharp
        ? (_canonicalSharpsByClef[clef] ??
              _canonicalSharpsByClef[theory.ClefType.treble]!)
        : (_canonicalFlatsByClef[clef] ??
              _canonicalFlatsByClef[theory.ClefType.treble]!);

    int matchedCount = 0;
    double lastAccMaxX = clefEndX;
    double prevX = clefEndX;

    for (final cand in candidates) {
      if (matchedCount >= 7) break;
      if (cand.kind != firstKind) break;
      if (matchedCount > 0 && (cand.cx - prevX) > sp * 2.6) break;

      final step = ((cand.pitchY - staff.bottomY) / (sp / 2.0)).round();
      if (step != expectedSteps[matchedCount]) {
        break;
      }

      matchedCount++;
      prevX = cand.cx;
      lastAccMaxX = math.max(lastAccMaxX, cand.maxX);
      if (cand.vec != null) {
        consumedLineIndices.addAll(cand.vec!.consumedLineIndices);
        consumedRectIndices.addAll(cand.vec!.consumedRectIndices);
      }
    }

    if (matchedCount == 0) {
      return (hasKeySig: false, fifths: 0, keySigEndX: clefEndX);
    }

    final fifths = firstKind == OmrAccidentalKind.sharp
        ? matchedCount
        : -matchedCount;
    return (hasKeySig: true, fifths: fifths, keySigEndX: lastAccMaxX + 1.5);
  }

  // ---------------------------------------------------------------------------
  // 4. Deteccion de Metrica / Compas (TimeSignature)
  // ---------------------------------------------------------------------------

  ({TimeSignature? timeSignature, double meterEndX})
  detectTimeSignatureForStaff({
    required StaffSystem staff,
    required double searchStartX,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<({double cx, double cy, int digit})> bitmapDigits,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final zoneMinX = math.max(staff.startX, searchStartX - sp * 0.5);
    final zoneMaxX = math.min(staff.endX, searchStartX + sp * 7.0);
    final staffMidY = staff.lineY[2]; // Linea 3

    // 4a. Textos PDF en la cabecera del pentagrama (ej. CanonicalPdfExporter)
    final headerTexts = texts.where((t) {
      return t.x >= zoneMinX &&
          t.x <= zoneMaxX &&
          t.y >= staff.bottomY - sp &&
          t.y <= staff.topY + sp;
    }).toList();

    if (headerTexts.isNotEmpty) {
      final upper = headerTexts
          .where((t) => t.y >= staff.bottomY + sp * 1.5)
          .toList();
      final lower = headerTexts
          .where((t) => t.y < staff.bottomY + sp * 1.5)
          .toList();

      if (upper.isNotEmpty && lower.isNotEmpty) {
        upper.sort((a, b) => a.x.compareTo(b.x));
        lower.sort((a, b) => a.x.compareTo(b.x));
        final numVal = int.tryParse(upper.first.text.trim());
        final denVal = int.tryParse(lower.first.text.trim());
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          final endX = math.max(upper.first.x, lower.first.x) + sp * 1.8;
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: endX,
          );
        }
      }

      for (final t in headerTexts) {
        final raw = t.text.trim();
        if (raw == 'C') {
          return (
            timeSignature: TimeSignature.commonTime44,
            meterEndX: t.x + sp * 1.8,
          );
        }
        final slashMatch = RegExp(r'^(\d+)/(\d+)$').firstMatch(raw);
        if (slashMatch != null) {
          final numVal = int.parse(slashMatch.group(1)!);
          final denVal = int.parse(slashMatch.group(2)!);
          if (_isValidMeterDenominator(denVal)) {
            return (
              timeSignature: TimeSignature(numVal, denVal),
              meterEndX: t.x + sp * 2.0,
            );
          }
        }
      }
    }

    // 4b. Digitos rasterizados de bitmap en zona de compas
    if (bitmapDigits.isNotEmpty) {
      final inZone = bitmapDigits
          .where((d) => d.cx >= zoneMinX && d.cx <= zoneMaxX)
          .toList();
      final upper = inZone.where((d) => d.cy >= staffMidY).toList()
        ..sort((a, b) => a.cx.compareTo(b.cx));
      final lower = inZone.where((d) => d.cy < staffMidY).toList()
        ..sort((a, b) => a.cx.compareTo(b.cx));

      if (upper.isNotEmpty && lower.isNotEmpty) {
        final numVal = _combineRowDigits(upper, sp);
        final denVal = _combineRowDigits(lower, sp);
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          final maxCx = [
            ...upper.map((d) => d.cx),
            ...lower.map((d) => d.cx),
          ].reduce(math.max);
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: maxCx + sp * 1.2,
          );
        }
      }
    }

    // 4c. Digitos trazados con lineas vectoriales (ej. 7 segmentos sin BT..ET)
    final meterLineCandidates = <({int idx, OmrLine line})>[];
    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.minX < zoneMinX || l.maxX > zoneMaxX) continue;
      if (l.maxY < staff.bottomY - sp * 0.5 || l.minY > staff.topY + sp * 0.5) {
        continue;
      }
      final onStaffLine = staff.lineY.any(
        (ly) =>
            l.isHorizontal && (l.midY - ly).abs() <= 1.2 && l.length >= 25.0,
      );
      if (onStaffLine) continue;
      if (l.length >= sp * 0.3 && l.length <= sp * 2.4) {
        meterLineCandidates.add((idx: i, line: l));
      }
    }

    if (meterLineCandidates.length >= 4) {
      final upperLines = meterLineCandidates
          .where((e) => e.line.midY >= staffMidY)
          .toList();
      final lowerLines = meterLineCandidates
          .where((e) => e.line.midY < staffMidY)
          .toList();

      // Separar por mitad superior e inferior sin traslape en Linea 3
      final strictUpper = meterLineCandidates
          .where((e) => e.line.minY > staffMidY)
          .toList();
      final strictLower = meterLineCandidates
          .where((e) => e.line.maxY < staffMidY)
          .toList();

      final uList = strictUpper.length >= 2 ? strictUpper : upperLines;
      final lList = strictLower.length >= 2 ? strictLower : lowerLines;

      final upperClusters = _clusterHorizontalLines(uList, sp * 0.8);
      final lowerClusters = _clusterHorizontalLines(lList, sp * 0.8);

      if (upperClusters.isNotEmpty && lowerClusters.isNotEmpty) {
        final numDigits = <({double cx, double cy, int digit})>[];
        final denDigits = <({double cx, double cy, int digit})>[];

        for (final cluster in upperClusters) {
          final digit = const OmrDigitRecognizer().classifyVectorStrokeDigit(
            cluster.map((e) => e.line).toList(),
          );
          if (digit != null) {
            final cx =
                cluster.map((e) => e.line.midX).reduce((a, b) => a + b) /
                cluster.length;
            final cy =
                cluster.map((e) => e.line.midY).reduce((a, b) => a + b) /
                cluster.length;
            numDigits.add((cx: cx, cy: cy, digit: digit));
          }
        }
        for (final cluster in lowerClusters) {
          final digit = const OmrDigitRecognizer().classifyVectorStrokeDigit(
            cluster.map((e) => e.line).toList(),
          );
          if (digit != null) {
            final cx =
                cluster.map((e) => e.line.midX).reduce((a, b) => a + b) /
                cluster.length;
            final cy =
                cluster.map((e) => e.line.midY).reduce((a, b) => a + b) /
                cluster.length;
            denDigits.add((cx: cx, cy: cy, digit: digit));
          }
        }

        final numVal = _combineRowDigits(numDigits, sp);
        final denVal = _combineRowDigits(denDigits, sp);
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          for (final e in [...uList, ...lList]) {
            consumedLineIndices.add(e.idx);
          }
          final maxX = [
            ...uList,
            ...lList,
          ].map((e) => e.line.maxX).reduce(math.max);
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: maxX + 2.0,
          );
        }
      }
    }

    return (timeSignature: null, meterEndX: searchStartX);
  }

  bool _isValidMeterDenominator(int d) =>
      d == 1 || d == 2 || d == 4 || d == 8 || d == 16 || d == 32;

  int? _combineRowDigits(
    List<({double cx, double cy, int digit})> digits,
    double sp,
  ) {
    if (digits.isEmpty) return null;
    final sorted = [...digits]..sort((a, b) => a.cx.compareTo(b.cx));
    int acc = sorted.first.digit;
    double prevX = sorted.first.cx;
    for (int i = 1; i < sorted.length; i++) {
      if ((sorted[i].cx - prevX) <= sp * 1.6) {
        acc = acc * 10 + sorted[i].digit;
        prevX = sorted[i].cx;
      } else {
        break;
      }
    }
    return acc;
  }

  List<List<({int idx, OmrLine line})>> _clusterHorizontalLines(
    List<({int idx, OmrLine line})> items,
    double gapThreshold,
  ) {
    if (items.isEmpty) return const [];
    final sorted = [...items]
      ..sort((a, b) => a.line.minX.compareTo(b.line.minX));
    final clusters = <List<({int idx, OmrLine line})>>[
      [sorted.first],
    ];
    double currentMaxX = sorted.first.line.maxX;
    for (int i = 1; i < sorted.length; i++) {
      final item = sorted[i];
      if (item.line.minX <= currentMaxX + gapThreshold) {
        clusters.last.add(item);
        if (item.line.maxX > currentMaxX) currentMaxX = item.line.maxX;
      } else {
        clusters.add([item]);
        currentMaxX = item.line.maxX;
      }
    }
    return clusters;
  }

  // ---------------------------------------------------------------------------
  // 5. Deteccion de Barras de Compas y Notas en el Compas
  // ---------------------------------------------------------------------------

  /// Detecta las barras de compas verticales dentro del rango de un pentagrama.
}
