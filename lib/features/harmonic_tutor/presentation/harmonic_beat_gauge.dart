import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/just_intonation_calculator.dart';

/// Interactive vector gauge visually displaying acoustic beat frequency and cents offset.
class HarmonicBeatGauge extends StatefulWidget {
  final double centsOffset;
  final double beatFrequencyHz;
  final HarmonicLockStatus? status;
  final Color accentColor;

  const HarmonicBeatGauge({
    super.key,
    required this.centsOffset,
    required this.beatFrequencyHz,
    required this.status,
    required this.accentColor,
  });

  @override
  State<HarmonicBeatGauge> createState() => _HarmonicBeatGaugeState();
}

class _HarmonicBeatGaugeState extends State<HarmonicBeatGauge>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _syncPulseAnimation();
  }

  @override
  void didUpdateWidget(covariant HarmonicBeatGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _syncPulseAnimation();
    }
  }

  void _syncPulseAnimation() {
    if (widget.status == null ||
        widget.status == HarmonicLockStatus.pureConsonance) {
      _pulseController.stop();
    } else if (!_pulseController.isAnimating) {
      unawaited(_pulseController.repeat());
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(double.infinity, 140),
          painter: _HarmonicBeatPainter(
            tokens: StudioThemeScope.tokensOf(context),
            centsOffset: widget.centsOffset,
            beatHz: widget.beatFrequencyHz,
            status: widget.status,
            accentColor: widget.accentColor,
            animValue: _pulseController.value,
          ),
        );
      },
    );
  }
}

class _HarmonicBeatPainter extends CustomPainter {
  final StudioDesignTokens tokens;
  final double centsOffset;
  final double beatHz;
  final HarmonicLockStatus? status;
  final Color accentColor;
  final double animValue;

  _HarmonicBeatPainter({
    this.tokens = StudioDesignTokens.studioOledMonochrome,
    required this.centsOffset,
    required this.beatHz,
    required this.status,
    required this.accentColor,
    required this.animValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.85);
    final radius = size.height * 0.75;

    // 1. Draw Gauge Arc Background
    final arcPaint = Paint()
      ..color = Colors.white10
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi,
      math.pi,
      false,
      arcPaint,
    );

    // 2. Draw Consonance Target Zone (±3.0 cents zone around top)
    final lockZonePaint = Paint()
      ..color = tokens.accentSuccess.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.0
      ..strokeCap = StrokeCap.round;

    const lockAngleWidth = (3.0 / 50.0) * (math.pi / 2.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      (1.5 * math.pi) - lockAngleWidth,
      lockAngleWidth * 2.0,
      false,
      lockZonePaint,
    );

    // 3. Compute Needle Angle
    // Cents offset clamped to [-50, +50] cents mapped across [pi, 2*pi]
    final safeCents = centsOffset.isFinite ? centsOffset : 0.0;
    final safeBeatHz = beatHz.isFinite ? beatHz : 0.0;
    final safeAnimValue = animValue.isFinite ? animValue : 0.0;
    final clampedCents = safeCents.clamp(-50.0, 50.0);
    var baseAngle = (1.5 * math.pi) + (clampedCents / 50.0) * (math.pi / 2.2);
    if (!baseAngle.isFinite) baseAngle = 1.5 * math.pi;

    // If beating is active and not locked, add wobble proportional to beatHz
    if (status != null && status != HarmonicLockStatus.pureConsonance) {
      final wobbleSpeed = (safeBeatHz.clamp(0.5, 15.0));
      final wobbleAmount = (0.04 * (wobbleSpeed / 15.0)).clamp(0.005, 0.05);
      final wobbleOffset =
          math.sin(safeAnimValue * 2.0 * math.pi * wobbleSpeed) * wobbleAmount;
      if (wobbleOffset.isFinite) {
        baseAngle += wobbleOffset;
      }
    }
    if (!baseAngle.isFinite) baseAngle = 1.5 * math.pi;

    // Determine status color
    final needleColor = status == null
        ? tokens.textMuted
        : status == HarmonicLockStatus.pureConsonance
        ? tokens
              .accentSuccess // Pure green
        : status == HarmonicLockStatus.adjusting
        ? tokens
              .accentWarning // Amber
        : tokens.accentDanger; // Red

    // 4. Draw Needle
    final needleLength = radius * 0.90;
    final needleEnd = Offset(
      center.dx + needleLength * math.cos(baseAngle),
      center.dy + needleLength * math.sin(baseAngle),
    );

    final needlePaint = Paint()
      ..color = needleColor
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(center, needleEnd, needlePaint);

    // Center pivot point
    final pivotPaint = Paint()..color = needleColor;
    canvas.drawCircle(center, 5.0, pivotPaint);

    // 5. Draw Digital Readings
    final tp = TextPainter(
      text: TextSpan(
        text: status == null
            ? 'Sin señal detectada'
            : status == HarmonicLockStatus.pureConsonance
            ? '0.0 Hz  •  LOCK'
            : '${beatHz.toStringAsFixed(1)} Hz Batimiento',
        style: TextStyle(
          color: needleColor,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    tp.paint(canvas, Offset(center.dx - (tp.width / 2), size.height * 0.05));
  }

  @override
  bool shouldRepaint(covariant _HarmonicBeatPainter oldDelegate) {
    return oldDelegate.centsOffset != centsOffset ||
        oldDelegate.beatHz != beatHz ||
        oldDelegate.status != status ||
        oldDelegate.animValue != animValue;
  }
}
