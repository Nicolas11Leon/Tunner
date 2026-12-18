import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import 'dj_cached_custom_paint.dart';

/// Highly responsive, vector-rendered DJ Jog Wheel platter with vinyl grooves,
/// true polar angle rotation tracking, mouse wheel scrubbing, and linear swipe fallback.
class VectorJogWheel extends StatefulWidget {
  final String deckLabel; // 'A' or 'B'
  final Color accentColor;
  final bool isPlaying;
  final double rotationAngle; // in radians
  final bool isSlipModeActive;
  final double? slipRotationAngle; // background ghost angle when slipping
  final ValueChanged<double>? onScratch; // delta radians
  final VoidCallback? onScratchStart;
  final VoidCallback? onScratchEnd;
  final VoidCallback? onTap;
  final double diameter;

  const VectorJogWheel({
    super.key,
    required this.deckLabel,
    required this.accentColor,
    required this.isPlaying,
    required this.rotationAngle,
    this.isSlipModeActive = false,
    this.slipRotationAngle,
    this.onScratch,
    this.onScratchStart,
    this.onScratchEnd,
    this.onTap,
    this.diameter = 160.0,
  });

  @override
  State<VectorJogWheel> createState() => _VectorJogWheelState();
}

class _VectorJogWheelState extends State<VectorJogWheel> {
  double? _lastAngle;
  Offset? _lastPanPos;

  void _onPanStart(DragStartDetails details, Offset center) {
    final dx = details.localPosition.dx - center.dx;
    final dy = details.localPosition.dy - center.dy;
    _lastAngle = math.atan2(dy, dx);
    _lastPanPos = details.localPosition;
    widget.onScratchStart?.call();
  }

  void _onPanUpdate(DragUpdateDetails details, Offset center) {
    if (widget.onScratch == null) return;
    final dx = details.localPosition.dx - center.dx;
    final dy = details.localPosition.dy - center.dy;
    final currentAngle = math.atan2(dy, dx);

    if (_lastAngle != null) {
      var delta = currentAngle - _lastAngle!;
      // Normalizar discontinuidad angular [-pi, pi]
      if (delta > math.pi) delta -= 2 * math.pi;
      if (delta < -math.pi) delta += 2 * math.pi;

      if (delta.abs() > 0.002) {
        widget.onScratch!(delta * 1.6);
      } else if (_lastPanPos != null) {
        // Fallback intuitivo lineal: arrastre horizontal (izquierda = rebobinar, derecha = avanzar)
        final linearDx = details.localPosition.dx - _lastPanPos!.dx;
        if (linearDx.abs() > 0.8) {
          widget.onScratch!(linearDx * 0.035);
        }
      }
    }
    _lastAngle = currentAngle;
    _lastPanPos = details.localPosition;
  }

  void _onPanEnd(DragEndDetails details) {
    _lastAngle = null;
    _lastPanPos = null;
    widget.onScratchEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final size = Size(widget.diameter, widget.diameter);
    final center = Offset(widget.diameter / 2, widget.diameter / 2);

    final tokens = StudioThemeScope.tokensOf(context);
    return Semantics(
      container: true,
      label:
          'Rueda del deck ${widget.deckLabel}, ${widget.isPlaying ? 'reproduciendo' : 'pausado'}',
      onTap: widget.onTap,
      onIncrease: widget.onScratch == null
          ? null
          : () => widget.onScratch!(1 / 70),
      onDecrease: widget.onScratch == null
          ? null
          : () => widget.onScratch!(-1 / 70),
      child: Listener(
        onPointerSignal: (pointerSignal) {
          if (pointerSignal is PointerScrollEvent && widget.onScratch != null) {
            // Scroll hacia arriba (dy < 0) => avanzar en la pista
            // Scroll hacia abajo (dy > 0) => rebobinar en la pista
            final scrollDelta = -pointerSignal.scrollDelta.dy;
            final radiansDelta = (scrollDelta / 70.0).clamp(-2.5, 2.5);
            widget.onScratch!(radiansDelta);
          }
        },
        child: GestureDetector(
          onTap: widget.onTap,
          onPanStart: (d) => _onPanStart(d, center),
          onPanUpdate: (d) => _onPanUpdate(d, center),
          onPanEnd: _onPanEnd,
          onPanCancel: () {
            _lastAngle = null;
            _lastPanPos = null;
            widget.onScratchEnd?.call();
          },
          behavior: HitTestBehavior.opaque,
          child: RepaintBoundary(
            child: DjCachedCustomPaint(
              size: size,
              painterBuilder: (textLayoutCache) => _JogWheelPainter(
                tokens: tokens,
                deckLabel: widget.deckLabel,
                accentColor: widget.accentColor,
                rotationAngle: widget.rotationAngle,
                isSlipModeActive: widget.isSlipModeActive,
                slipRotationAngle: widget.slipRotationAngle,
                isPlaying: widget.isPlaying,
                textLayoutCache: textLayoutCache,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JogWheelPainter extends CustomPainter {
  final StudioDesignTokens tokens;
  final String deckLabel;
  final Color accentColor;
  final double rotationAngle;
  final bool isSlipModeActive;
  final double? slipRotationAngle;
  final bool isPlaying;
  final DjTextLayoutCache? textLayoutCache;

  _JogWheelPainter({
    required this.tokens,
    required this.deckLabel,
    required this.accentColor,
    required this.rotationAngle,
    this.isSlipModeActive = false,
    this.slipRotationAngle,
    required this.isPlaying,
    this.textLayoutCache,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    final radius = math.min(size.width, size.height) / 2;
    if (radius <= 0) return;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final center = Offset(size.width / 2, size.height / 2);
    final safeAngle = rotationAngle.isFinite ? rotationAngle : 0.0;

    // 1. Platter Outer Ring (Dark metallic rim)
    final rimPaint = Paint()
      ..color = tokens.elevatedSurface
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, rimPaint);

    final borderPaint = Paint()
      ..color = isPlaying ? accentColor.withValues(alpha: 0.6) : Colors.white10
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, math.max(0.0, radius - 1), borderPaint);

    // 2. Vinyl Grooves (Concentric textured circles)
    final groovePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (double r = radius * 0.45; r < radius * 0.90; r += 5.0) {
      canvas.drawCircle(center, r, groovePaint);
    }

    // 3. Center Vinyl Label
    final labelRadius = radius * 0.38;
    final labelPaint = Paint()
      ..color = tokens.panelBackground
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, labelRadius, labelPaint);

    final labelBorder = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, labelRadius, labelBorder);

    // 4. Center Spindle
    final spindlePaint = Paint()
      ..color = tokens.textPrimary
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.08, spindlePaint);

    // 5. Slip Mode Ghost Marker (if active and diverging)
    if (isSlipModeActive) {
      final slipRingPaint = Paint()
        ..color = tokens.accentWarning.withValues(alpha: 0.45)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(center, math.max(0.0, radius - 4), slipRingPaint);
      final ghostAngle = slipRotationAngle;
      if (ghostAngle != null && ghostAngle.isFinite) {
        final ghostPaint = Paint()
          ..color = tokens.accentWarning
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        final gx1 = center.dx + (radius * 0.48) * math.cos(ghostAngle);
        final gy1 = center.dy + (radius * 0.48) * math.sin(ghostAngle);
        final gx2 = center.dx + (radius * 0.90) * math.cos(ghostAngle);
        final gy2 = center.dy + (radius * 0.90) * math.sin(ghostAngle);
        canvas.drawLine(Offset(gx1, gy1), Offset(gx2, gy2), ghostPaint);
      }
    }

    // 6. Angular Position Marker (Needle / Strobe notch)
    final markerPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    final markerX1 = center.dx + (radius * 0.45) * math.cos(safeAngle);
    final markerY1 = center.dy + (radius * 0.45) * math.sin(safeAngle);
    final markerX2 = center.dx + (radius * 0.92) * math.cos(safeAngle);
    final markerY2 = center.dy + (radius * 0.92) * math.sin(safeAngle);
    canvas.drawLine(
      Offset(markerX1, markerY1),
      Offset(markerX2, markerY2),
      markerPaint,
    );

    // 6. Deck Label Text ('A' or 'B')
    final label = 'DECK $deckLabel';
    final style = TextStyle(
      color: Colors.white.withValues(alpha: 0.9),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.0,
    );
    final textPainter =
        textLayoutCache?.obtain(
          text: label,
          style: style,
          direction: TextDirection.ltr,
        ) ??
        (TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
        )..layout());
    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2, center.dy - labelRadius * 0.55),
    );
    if (textLayoutCache == null) textPainter.dispose();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _JogWheelPainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.deckLabel != deckLabel ||
        oldDelegate.rotationAngle != rotationAngle ||
        oldDelegate.isSlipModeActive != isSlipModeActive ||
        oldDelegate.slipRotationAngle != slipRotationAngle ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.accentColor != accentColor;
  }
}
