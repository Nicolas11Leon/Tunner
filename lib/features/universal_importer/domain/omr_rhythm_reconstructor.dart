import 'dart:math' as math;

import 'omr_models.dart';

class OmrRhythmReconstructor {
  const OmrRhythmReconstructor();

  /// Infiere la duracion en ticks (16, 8, 4, 2, 1) a partir del relleno de cabeza,
  /// presencia de plica vertical y numero de corchetes/barras adheridos a la punta.
  int inferNoteDurationTicks({
    required OmrRect notehead,
    required List<OmrLine> stemLines,
    required List<OmrLine> flagOrBeamLines,
    required StaffSystem staff,
  }) {
    final stem = _findAttachedStem(
      notehead: notehead,
      stemLines: stemLines,
      staff: staff,
    );

    if (!notehead.isFilled) {
      return (stem == null) ? 16 : 8;
    }

    if (stem == null) {
      return 4;
    }

    final attachmentCount = _countStemTipAttachments(
      notehead: notehead,
      stem: stem,
      flagOrBeamLines: flagOrBeamLines,
      staff: staff,
    );

    if (attachmentCount >= 2) return 1;
    if (attachmentCount == 1) return 2;
    return 4;
  }

  /// Busca la plica vertical adherida al borde izquierdo o derecho de [notehead].
  OmrLine? _findAttachedStem({
    required OmrRect notehead,
    required List<OmrLine> stemLines,
    required StaffSystem staff,
  }) {
    final stemTolX = math.max(2.5, staff.staffSpace * 0.4);
    final stemTolY = staff.staffSpace * 0.85;
    final minStemReach = staff.staffSpace * 1.4;

    OmrLine? bestStem;
    double bestScore = double.infinity;

    for (final l in stemLines) {
      if (l.midX < notehead.x - stemTolX ||
          l.midX > notehead.x + notehead.width + stemTolX) {
        continue;
      }

      final isUp =
          (l.minY - notehead.centerY).abs() <= stemTolY &&
          l.maxY > notehead.centerY + minStemReach;
      final isDown =
          (l.maxY - notehead.centerY).abs() <= stemTolY &&
          l.minY < notehead.centerY - minStemReach;
      if (!isUp && !isDown) continue;

      double xOutsideBox = 0.0;
      if (l.midX < notehead.x) {
        xOutsideBox = notehead.x - l.midX;
      } else if (l.midX > notehead.x + notehead.width) {
        xOutsideBox = l.midX - (notehead.x + notehead.width);
      }

      final anchorDeltaY = math.min(
        (l.minY - notehead.centerY).abs(),
        (l.maxY - notehead.centerY).abs(),
      );
      final score = (xOutsideBox * 3.0) + anchorDeltaY;

      if (score < bestScore) {
        bestScore = score;
        bestStem = l;
      }
    }

    return bestStem;
  }

  /// Cuenta corchetes (flags) y barras (beams) distintos en la punta de [stem].
  int _countStemTipAttachments({
    required OmrRect notehead,
    required OmrLine stem,
    required List<OmrLine> flagOrBeamLines,
    required StaffSystem staff,
  }) {
    final stemX = stem.midX;
    final isStemUp =
        (stem.maxY - notehead.centerY).abs() >
        (notehead.centerY - stem.minY).abs();
    final stemTipY = isStemUp ? stem.maxY : stem.minY;
    final stemLen = stem.length;
    final tipWindow = math.max(staff.staffSpace * 1.6, stemLen * 0.48);
    final minDistFromNotehead = stemLen * 0.42;
    final beamSpanThreshold = staff.staffSpace * 1.4;

    final matchedAnchorsY = <double>[];

    for (final seg in flagOrBeamLines) {
      final horizSpan = seg.maxX - seg.minX;
      final isLongBeam =
          horizSpan >= beamSpanThreshold &&
          seg.minX <= stemX + 2.0 &&
          seg.maxX >= stemX - 2.0;

      double anchorY;
      if (isLongBeam) {
        final dx = seg.x2 - seg.x1;
        if (dx.abs() < 1e-6) {
          anchorY = seg.midY;
        } else {
          final t = ((stemX - seg.x1) / dx).clamp(0.0, 1.0);
          anchorY = seg.y1 + t * (seg.y2 - seg.y1);
        }
      } else {
        final d1X = (seg.x1 - stemX).abs();
        final d2X = (seg.x2 - stemX).abs();
        final nearIsP1 = d1X <= d2X;
        final nearDistX = nearIsP1 ? d1X : d2X;
        if (nearDistX > 1.2) continue;

        final nearX = nearIsP1 ? seg.x1 : seg.x2;
        final nearY = nearIsP1 ? seg.y1 : seg.y2;
        final farX = nearIsP1 ? seg.x2 : seg.x1;
        final farY = nearIsP1 ? seg.y2 : seg.y1;

        final isReturnLeg = flagOrBeamLines.any((other) {
          if (identical(other, seg)) return false;
          final connectsFarToP1 =
              ((other.x1 - farX).abs() <= 0.8 &&
              (other.y1 - farY).abs() <= 0.8 &&
              (other.x2 - stemX).abs() < nearDistX);
          final connectsFarToP2 =
              ((other.x2 - farX).abs() <= 0.8 &&
              (other.y2 - farY).abs() <= 0.8 &&
              (other.x1 - stemX).abs() < nearDistX);
          return connectsFarToP1 || connectsFarToP2;
        });
        if (isReturnLeg) continue;

        if ((farX - nearX).abs() < staff.staffSpace * 0.35) continue;
        anchorY = nearY;
      }

      if ((anchorY - stemTipY).abs() <= tipWindow &&
          (anchorY - notehead.centerY).abs() >= minDistFromNotehead) {
        matchedAnchorsY.add(anchorY);
      }
    }

    if (matchedAnchorsY.isEmpty) return 0;

    matchedAnchorsY.sort();
    final clusterTol = staff.staffSpace * 0.5;
    int clusters = 1;
    double lastClusterY = matchedAnchorsY.first;

    for (int i = 1; i < matchedAnchorsY.length; i++) {
      if ((matchedAnchorsY[i] - lastClusterY).abs() > clusterTol) {
        clusters++;
        lastClusterY = matchedAnchorsY[i];
      }
    }

    return clusters;
  }
}
