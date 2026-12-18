import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pure stereo correlation & oscilloscope metric calculator.
abstract final class OscilloscopeXyMath {
  /// Computes Pearson stereo phase correlation `[-1.0, +1.0]` between [left] and [right].
  static double computeStereoCorrelation(
    List<double> left,
    List<double> right,
  ) {
    final len = math.min(left.length, right.length);
    if (len == 0) return 0.0;
    double sumLR = 0.0;
    double sumL2 = 0.0;
    double sumR2 = 0.0;
    for (int i = 0; i < len; i++) {
      final l = left[i].isFinite ? left[i] : 0.0;
      final r = right[i].isFinite ? right[i] : 0.0;
      sumLR += l * r;
      sumL2 += l * l;
      sumR2 += r * r;
    }
    final denom = math.sqrt(sumL2 * sumR2);
    if (denom <= 1e-12) return 0.0;
    return (sumLR / denom).clamp(-1.0, 1.0);
  }
}

/// Real-time Oscilloscope + XY Lissajous stereo correlation painter.
class OscilloscopeXyPainter extends CustomPainter {
  final List<double> leftSamples;
  final List<double> rightSamples;
  final Color waveColor;
  final Color xyColor;
  final Color gridColor;

  const OscilloscopeXyPainter({
    required this.leftSamples,
    required this.rightSamples,
    required this.waveColor,
    required this.xyColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final splitX = size.width * 0.62;
    final midY = size.height * 0.5;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, midY), Offset(splitX - 6, midY), gridPaint);
    canvas.drawLine(Offset(splitX, 0), Offset(splitX, size.height), gridPaint);

    // Waveform (Left)
    if (leftSamples.isNotEmpty) {
      final path = Path();
      final stepX = (splitX - 8) / math.max(1, leftSamples.length - 1);
      for (int i = 0; i < leftSamples.length; i++) {
        final x = i * stepX;
        final y = midY - (leftSamples[i].clamp(-1.0, 1.0) * (midY - 4));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = waveColor
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }

    // XY Lissajous (Right)
    final xyCenter = Offset(splitX + (size.width - splitX) * 0.5, midY);
    final radius = math.min((size.width - splitX) * 0.42, midY - 4);
    final n = math.min(leftSamples.length, rightSamples.length);
    final dotPaint = Paint()
      ..color = xyColor
      ..strokeWidth = 1.5;
    for (int i = 0; i < n; i++) {
      final l = leftSamples[i].clamp(-1.0, 1.0);
      final r = rightSamples[i].clamp(-1.0, 1.0);
      // Standard M/S rotation: X = (L - R)/sqrt(2), Y = (L + R)/sqrt(2)
      final px = xyCenter.dx + ((l - r) * 0.7071 * radius);
      final py = xyCenter.dy - ((l + r) * 0.7071 * radius);
      canvas.drawCircle(Offset(px, py), 1.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant OscilloscopeXyPainter oldDelegate) =>
      oldDelegate.leftSamples != leftSamples ||
      oldDelegate.rightSamples != rightSamples;
}
