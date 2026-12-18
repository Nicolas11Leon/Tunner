import 'package:flutter/material.dart';
import '../domain/slur_tie_bezier_solver.dart';

/// Renders tapered cubic-Bézier slurs and ties on a score canvas.
class SlurTieBezierPainter extends CustomPainter {
  final List<SlurCubicBezier> curves;
  final Color color;

  const SlurTieBezierPainter({required this.curves, required this.color});

  /// Builds a closed tapered ribbon [Path] for [curve].
  static Path buildTaperedPath(SlurCubicBezier curve) {
    return Path()
      ..moveTo(curve.start.dx, curve.start.dy)
      ..cubicTo(
        curve.outerControl1.dx,
        curve.outerControl1.dy,
        curve.outerControl2.dx,
        curve.outerControl2.dy,
        curve.end.dx,
        curve.end.dy,
      )
      ..cubicTo(
        curve.innerControl2.dx,
        curve.innerControl2.dy,
        curve.innerControl1.dx,
        curve.innerControl1.dy,
        curve.start.dx,
        curve.start.dy,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (curves.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (final curve in curves) {
      canvas.drawPath(buildTaperedPath(curve), paint);
    }
  }

  @override
  bool shouldRepaint(covariant SlurTieBezierPainter oldDelegate) =>
      oldDelegate.curves != curves || oldDelegate.color != color;
}
