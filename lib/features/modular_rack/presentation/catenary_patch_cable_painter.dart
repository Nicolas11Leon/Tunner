import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

class CatenaryCableSpec {
  const CatenaryCableSpec({
    required this.start,
    required this.end,
    required this.color,
    this.sagFactor = 0.18,
    this.signalPhase = 0.0,
    this.isActive = true,
  });

  final Offset start;
  final Offset end;
  final Color color;
  final double sagFactor;
  final double signalPhase;
  final bool isActive;
}

/// Computes quadratic-approximated catenary control point & sample position.
class CatenaryCableGeometry {
  const CatenaryCableGeometry._();

  static Offset controlPoint(Offset start, Offset end, double sagFactor) {
    final dist = (end - start).distance;
    final sag = math.max(18.0, dist * sagFactor);
    return Offset((start.dx + end.dx) * 0.5, math.max(start.dy, end.dy) + sag);
  }

  static Offset pointAt(Offset start, Offset control, Offset end, double t) {
    final clamped = t.clamp(0.0, 1.0);
    final inv = 1.0 - clamped;
    return Offset(
      inv * inv * start.dx +
          2 * inv * clamped * control.dx +
          clamped * clamped * end.dx,
      inv * inv * start.dy +
          2 * inv * clamped * control.dy +
          clamped * clamped * end.dy,
    );
  }
}

class CatenaryPatchCableLayer extends StatelessWidget {
  const CatenaryPatchCableLayer({
    super.key,
    required this.cables,
    this.tokens = StudioDesignTokens.studioObsidian,
  });

  final List<CatenaryCableSpec> cables;
  final StudioDesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _CatenaryPatchCablePainter(cables: cables, tokens: tokens),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _CatenaryPatchCablePainter extends CustomPainter {
  const _CatenaryPatchCablePainter({
    required this.cables,
    required this.tokens,
  });

  final List<CatenaryCableSpec> cables;
  final StudioDesignTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    for (final cable in cables) {
      final ctrl = CatenaryCableGeometry.controlPoint(
        cable.start,
        cable.end,
        cable.sagFactor,
      );
      final path = Path()
        ..moveTo(cable.start.dx, cable.start.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, cable.end.dx, cable.end.dy);

      final paint = Paint()
        ..color = cable.color.withValues(alpha: cable.isActive ? 0.9 : 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(path, paint);

      if (cable.isActive) {
        final pulse = CatenaryCableGeometry.pointAt(
          cable.start,
          ctrl,
          cable.end,
          cable.signalPhase % 1.0,
        );
        canvas.drawCircle(pulse, 4.0, Paint()..color = tokens.textOnAccent);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CatenaryPatchCablePainter oldDelegate) =>
      oldDelegate.cables != cables;
}
