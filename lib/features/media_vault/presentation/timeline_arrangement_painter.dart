import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_tokens.dart';

/// CustomPainter rendering the quantized beatgrid lines, time ruler ticks,
/// and playhead indicator behind the multi-track timeline lanes using
/// [StudioDesignTokens].
class TimelineArrangementPainter extends CustomPainter {
  final double masterBpm;
  final double pixelsPerSecond;
  final bool snapToBeatgrid;
  final int meterNumerator;
  final int meterDenominator;
  final StudioDesignTokens tokens;

  const TimelineArrangementPainter({
    required this.masterBpm,
    required this.pixelsPerSecond,
    required this.snapToBeatgrid,
    this.meterNumerator = 4,
    this.meterDenominator = 4,
    this.tokens = StudioDesignTokens.studioDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = tokens.inputSurface;
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Beatgrid lines
    final beatSeconds = 60.0 / masterBpm.clamp(40.0, 240.0);
    final beatPixels = beatSeconds * pixelsPerSecond;
    final minorGridPaint = Paint()
      ..color = snapToBeatgrid
          ? tokens.borderSubtle
          : tokens.borderSubtle.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    final barGridPaint = Paint()
      ..color = tokens.borderHairline
      ..strokeWidth = 1.2;

    if (beatPixels >= 4.0) {
      for (double x = 0; x < size.width; x += beatPixels) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), minorGridPaint);
      }
      final barPixels = beatPixels * meterNumerator * 4 / meterDenominator;
      if (barPixels >= 4.0) {
        for (double x = 0; x < size.width; x += barPixels) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), barGridPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant TimelineArrangementPainter oldDelegate) {
    return oldDelegate.masterBpm != masterBpm ||
        oldDelegate.pixelsPerSecond != pixelsPerSecond ||
        oldDelegate.snapToBeatgrid != snapToBeatgrid ||
        oldDelegate.meterNumerator != meterNumerator ||
        oldDelegate.meterDenominator != meterDenominator ||
        oldDelegate.tokens.id != tokens.id;
  }
}

/// Repaints only the cursor when the transport advances.
class TimelinePlayheadPainter extends CustomPainter {
  final ValueListenable<int> playhead;
  final double pixelsPerSecond;
  final Color color;

  TimelinePlayheadPainter({
    required this.playhead,
    required this.pixelsPerSecond,
    required this.color,
  }) : super(repaint: playhead);

  @override
  void paint(Canvas canvas, Size size) {
    final x = playhead.value / 1000.0 * pixelsPerSecond;
    if (x < 0 || x > size.width) return;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 1.8,
    );
    final head = Path()
      ..moveTo(x - 5, 0)
      ..lineTo(x + 5, 0)
      ..lineTo(x, 7)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant TimelinePlayheadPainter oldDelegate) =>
      oldDelegate.playhead != playhead ||
      oldDelegate.pixelsPerSecond != pixelsPerSecond ||
      oldDelegate.color != color;
}
