import 'package:flutter/material.dart';

class ClipWaveformPainter extends CustomPainter {
  final List<double> peaks;
  final Color color;

  const ClipWaveformPainter({required this.peaks, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty ||
        !size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final count = peaks.length;
    final stepX = size.width / count;
    final midY = size.height / 2.0;
    final maxHalfH = size.height * 0.45;
    final minHalfH = maxHalfH < 1.0 ? maxHalfH : 1.0;

    for (int i = 0; i < count; i++) {
      final rawPeak = peaks[i];
      final amp = (rawPeak.isFinite ? rawPeak : 0.0).clamp(0.0, 1.0);
      final halfH = (amp * size.height * 0.42).clamp(minHalfH, maxHalfH);
      final x = (i + 0.5) * stepX;
      canvas.drawLine(Offset(x, midY - halfH), Offset(x, midY + halfH), paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ClipWaveformPainter oldDelegate) {
    return oldDelegate.peaks != peaks || oldDelegate.color != color;
  }
}
