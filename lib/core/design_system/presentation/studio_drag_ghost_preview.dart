import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

class DragGhostPayloadInfo {
  const DragGhostPayloadInfo({
    required this.title,
    required this.bpm,
    required this.waveformPeaks,
    required this.isCompatibleTarget,
  });

  final String title;
  final double bpm;
  final List<double> waveformPeaks;
  final bool isCompatibleTarget;
}

/// Enriched Drag & Drop ghost preview showing track title, BPM badge,
/// mini-waveform, and target compatibility indicator.
class StudioDragGhostPreview extends StatelessWidget {
  const StudioDragGhostPreview({
    super.key,
    required this.info,
    this.tokens = StudioDesignTokens.studioObsidian,
  });

  final DragGhostPayloadInfo info;
  final StudioDesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    final borderColor = info.isCompatibleTarget
        ? tokens.accentSuccess
        : tokens.accentDanger;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: tokens.elevatedSurface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    info.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${info.bpm.toStringAsFixed(0)} BPM',
                  style: TextStyle(
                    color: tokens.accentPrimary,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 18,
              child: CustomPaint(
                painter: _MiniWavePainter(
                  peaks: info.waveformPeaks,
                  color: borderColor,
                ),
                size: const Size(double.infinity, 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniWavePainter extends CustomPainter {
  const _MiniWavePainter({required this.peaks, required this.color});

  final List<double> peaks;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final step = size.width / peaks.length;
    final midY = size.height * 0.5;
    for (var i = 0; i < peaks.length; i++) {
      final amp = peaks[i].clamp(0.05, 1.0) * midY;
      final x = i * step + step * 0.5;
      canvas.drawLine(Offset(x, midY - amp), Offset(x, midY + amp), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniWavePainter oldDelegate) =>
      oldDelegate.peaks != peaks || oldDelegate.color != color;
}
