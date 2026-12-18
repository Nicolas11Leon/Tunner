import 'dart:math' as math;

/// Pure-Dart 2D point for domain Bézier geometry (zero `dart:ui` dependency).
class SlurPoint {
  final double dx;
  final double dy;

  const SlurPoint(this.dx, this.dy);
}

/// Endpoint geometry for a slur or tie attached to a staff note.
class SlurNoteAnchor {
  final double x;
  final double noteheadY;
  final bool stemUp;
  final double stemTipY;

  const SlurNoteAnchor({
    required this.x,
    required this.noteheadY,
    required this.stemUp,
    required this.stemTipY,
  });
}

/// Rectangular bounding obstacle (notehead or stem) along a slur span.
class SlurObstacleBox {
  final double x;
  final double minY;
  final double maxY;

  const SlurObstacleBox({
    required this.x,
    required this.minY,
    required this.maxY,
  });
}

/// Solved cubic Bézier geometry for a tapered engraving slur or tie.
class SlurCubicBezier {
  final SlurPoint start;
  final SlurPoint end;
  final SlurPoint innerControl1;
  final SlurPoint innerControl2;
  final SlurPoint outerControl1;
  final SlurPoint outerControl2;
  final bool placedAbove;

  const SlurCubicBezier({
    required this.start,
    required this.end,
    required this.innerControl1,
    required this.innerControl2,
    required this.outerControl1,
    required this.outerControl2,
    required this.placedAbove,
  });

  /// Evaluates the outer Bézier curve at `t` in `[0.0, 1.0]`.
  SlurPoint evaluateOuter(double t) {
    final u = 1.0 - t;
    final u2 = u * u;
    final t2 = t * t;
    return SlurPoint(
      (u2 * u * start.dx) +
          (3 * u2 * t * outerControl1.dx) +
          (3 * u * t2 * outerControl2.dx) +
          (t2 * t * end.dx),
      (u2 * u * start.dy) +
          (3 * u2 * t * outerControl1.dy) +
          (3 * u * t2 * outerControl2.dy) +
          (t2 * t * end.dy),
    );
  }
}

/// Collision-aware cubic Bézier solver for SMuFL slurs and ties.
abstract final class SlurTieBezierSolver {
  static const double noteheadClearance = 6.0;
  static const double obstacleClearance = 5.0;
  static const double defaultThickness = 2.4;

  /// Solves a tie between two adjacent notes of the same pitch, placed on the
  /// notehead side opposite the stem direction.
  static SlurCubicBezier solveTie({
    required SlurNoteAnchor start,
    required SlurNoteAnchor end,
    double thickness = defaultThickness,
  }) {
    final placedAbove = !start.stemUp;
    final sign = placedAbove ? -1.0 : 1.0;
    final span = math.max(12.0, (end.x - start.x).abs());
    final arch = (span * 0.16).clamp(8.0, 18.0);

    final p0 = SlurPoint(
      start.x + 4.0,
      start.noteheadY + (sign * noteheadClearance),
    );
    final p3 = SlurPoint(end.x - 4.0, end.noteheadY + (sign * noteheadClearance));
    final dx = p3.dx - p0.dx;

    final innerC1 = SlurPoint(p0.dx + dx * 0.28, p0.dy + sign * arch);
    final innerC2 = SlurPoint(p0.dx + dx * 0.72, p3.dy + sign * arch);
    final outerC1 = SlurPoint(innerC1.dx, innerC1.dy + sign * thickness);
    final outerC2 = SlurPoint(innerC2.dx, innerC2.dy + sign * thickness);

    return SlurCubicBezier(
      start: p0,
      end: p3,
      innerControl1: innerC1,
      innerControl2: innerC2,
      outerControl1: outerC1,
      outerControl2: outerC2,
      placedAbove: placedAbove,
    );
  }

  /// Solves a phrase slur across `[start, end]`, lifting control points to avoid
  /// colliding with any [obstacles] (intermediate stems and noteheads).
  static SlurCubicBezier solveSlur({
    required SlurNoteAnchor start,
    required SlurNoteAnchor end,
    List<SlurObstacleBox> obstacles = const [],
    double thickness = defaultThickness,
  }) {
    // Mixed or down-stems place the slur above; all up-stems place below.
    final placedAbove = !(start.stemUp && end.stemUp);
    final sign = placedAbove ? -1.0 : 1.0;

    final startBaseY = placedAbove
        ? math.min(
            start.noteheadY,
            start.stemUp ? start.stemTipY : start.noteheadY,
          )
        : math.max(
            start.noteheadY,
            start.stemUp ? start.noteheadY : start.stemTipY,
          );
    final endBaseY = placedAbove
        ? math.min(end.noteheadY, end.stemUp ? end.stemTipY : end.noteheadY)
        : math.max(end.noteheadY, end.stemUp ? end.noteheadY : end.stemTipY);

    final p0 = SlurPoint(start.x, startBaseY + sign * noteheadClearance);
    final p3 = SlurPoint(end.x, endBaseY + sign * noteheadClearance);
    final span = math.max(16.0, (p3.dx - p0.dx).abs());
    final baseArch = (span * 0.18).clamp(10.0, 28.0);

    double extraLift = 0.0;
    for (int iter = 0; iter < 6; iter++) {
      final candidate = _buildCandidate(
        p0: p0,
        p3: p3,
        sign: sign,
        arch: baseArch + extraLift,
        thickness: thickness,
        placedAbove: placedAbove,
      );
      final violation = _maxObstacleViolation(
        curve: candidate,
        obstacles: obstacles,
        placedAbove: placedAbove,
      );
      if (violation <= 0.0) {
        return candidate;
      }
      extraLift += violation + obstacleClearance;
    }

    return _buildCandidate(
      p0: p0,
      p3: p3,
      sign: sign,
      arch: baseArch + extraLift,
      thickness: thickness,
      placedAbove: placedAbove,
    );
  }

  static SlurCubicBezier _buildCandidate({
    required SlurPoint p0,
    required SlurPoint p3,
    required double sign,
    required double arch,
    required double thickness,
    required bool placedAbove,
  }) {
    final dx = p3.dx - p0.dx;
    final innerC1 = SlurPoint(p0.dx + dx * 0.25, p0.dy + sign * arch);
    final innerC2 = SlurPoint(p0.dx + dx * 0.75, p3.dy + sign * arch);
    final outerC1 = SlurPoint(innerC1.dx, innerC1.dy + sign * thickness);
    final outerC2 = SlurPoint(innerC2.dx, innerC2.dy + sign * thickness);
    return SlurCubicBezier(
      start: p0,
      end: p3,
      innerControl1: innerC1,
      innerControl2: innerC2,
      outerControl1: outerC1,
      outerControl2: outerC2,
      placedAbove: placedAbove,
    );
  }

  static double _maxObstacleViolation({
    required SlurCubicBezier curve,
    required List<SlurObstacleBox> obstacles,
    required bool placedAbove,
  }) {
    if (obstacles.isEmpty) return 0.0;
    double maxViolation = 0.0;
    for (int step = 1; step <= 15; step++) {
      final t = step / 16.0;
      final pt = curve.evaluateOuter(t);
      for (final box in obstacles) {
        if ((pt.dx - box.x).abs() <= 8.0) {
          if (placedAbove) {
            final requiredY = box.minY - obstacleClearance;
            if (pt.dy > requiredY) {
              maxViolation = math.max(maxViolation, pt.dy - requiredY);
            }
          } else {
            final requiredY = box.maxY + obstacleClearance;
            if (pt.dy < requiredY) {
              maxViolation = math.max(maxViolation, requiredY - pt.dy);
            }
          }
        }
      }
    }
    return maxViolation;
  }
}
