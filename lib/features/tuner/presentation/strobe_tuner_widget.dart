import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/note_hold_detector.dart';

/// Pure phase kinematics for high-precision (0.1 cent) strobe rendering.
abstract final class StrobePhaseMath {
  /// Cycles per second per cent of pitch deviation.
  ///
  /// At 100 cents (1 semitone) bars drift at 8.0 cycles/s; at 0.1 cents
  /// bars drift at 0.008 cycles/s (~0.0503 rad/s), which remains continuous
  /// and unquantized across 120 Hz frame intervals (dt ~= 8.33 ms).
  static const double cyclesPerSecondPerCent = 0.08;

  /// Exponential smoothing rate (1/s) applied to incoming cent readings.
  static const double smoothingRatePerSecond = 15.0;

  /// Decay rate (1/s) applied to smoothed cents when audio is inactive.
  static const double decayRatePerSecond = 5.0;

  /// Upper bound on frame delta (seconds) to avoid phase jumps on resume.
  static const double maxFrameDeltaSeconds = 0.05;

  /// Advances the smoothed cents estimate for a single vsync frame.
  static double stepSmoothCents({
    required double currentCents,
    required double targetCents,
    required double dtSeconds,
    required bool isActive,
  }) {
    if (!dtSeconds.isFinite || dtSeconds <= 0.0) {
      return currentCents.isFinite ? currentCents : 0.0;
    }
    final double safeCurrent = currentCents.isFinite ? currentCents : 0.0;
    if (!isActive) {
      return safeCurrent * max(0.0, 1.0 - (dtSeconds * decayRatePerSecond));
    }
    final double safeTarget = targetCents.isFinite ? targetCents : 0.0;
    final double alpha = min(1.0, dtSeconds * smoothingRatePerSecond);
    return safeCurrent + (safeTarget - safeCurrent) * alpha;
  }

  /// Advances the strobe phase in `[0, 2 * pi)` for [smoothCents] over [dtSeconds].
  static double advancePhase({
    required double currentPhase,
    required double smoothCents,
    required double dtSeconds,
  }) {
    final double safePhase = currentPhase.isFinite ? currentPhase : 0.0;
    if (!dtSeconds.isFinite || dtSeconds <= 0.0 || !smoothCents.isFinite) {
      return safePhase % (2 * pi);
    }
    final double angularVelocity = smoothCents * cyclesPerSecondPerCent;
    return (safePhase + (angularVelocity * dtSeconds * 2 * pi)) % (2 * pi);
  }
}

class StrobeTunerWidget extends StatefulWidget {
  final double cents;
  final double frequency;
  final String noteName;
  final String? soundingNoteName;
  final bool isRecording;
  final bool? isNoteHeld;
  final VoidCallback? onPlayReferenceTone;
  final TunnerThemePalette? palette;
  final double centsTolerance;

  const StrobeTunerWidget({
    super.key,
    required this.cents,
    required this.frequency,
    required this.noteName,
    this.soundingNoteName,
    required this.isRecording,
    this.isNoteHeld,
    this.onPlayReferenceTone,
    this.palette,
    this.centsTolerance = 10.0,
  });

  @override
  State<StrobeTunerWidget> createState() => _StrobeTunerWidgetState();
}

class _StrobeTunerWidgetState extends State<StrobeTunerWidget>
    with SingleTickerProviderStateMixin {
  final _fallbackHold = NoteHoldDetector();
  final _holdClock = Stopwatch()..start();
  late final Ticker _ticker;
  final ValueNotifier<double> _phaseNotifier = ValueNotifier<double>(0.0);
  double _smoothCents = 0.0;
  Duration _lastElapsed = Duration.zero;

  bool get _hasActiveSound =>
      (widget.isRecording || widget.frequency > 0) && widget.noteName != "--";

  @override
  void initState() {
    super.initState();
    _observeHold();
    _ticker = createTicker(_onRenderTick);
    if (_hasActiveSound) {
      _startTickerIfNeeded();
    }
  }

  void _startTickerIfNeeded() {
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      unawaited(_ticker.start());
    }
  }

  void _stopTickerIfNeeded() {
    if (_ticker.isActive) {
      _ticker.stop();
      _lastElapsed = Duration.zero;
    }
  }

  @override
  void didUpdateWidget(covariant StrobeTunerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _observeHold();
    if (_hasActiveSound) {
      _startTickerIfNeeded();
    } else {
      _stopTickerIfNeeded();
    }
  }

  void _observeHold() {
    if (widget.isNoteHeld != null ||
        !widget.isRecording ||
        widget.frequency <= 0) {
      _fallbackHold.reset();
      return;
    }
    _fallbackHold.observe(
      note: widget.soundingNoteName ?? widget.noteName,
      cents: widget.cents,
      elapsed: _holdClock.elapsed,
    );
  }

  void _onRenderTick(Duration elapsed) {
    final Duration delta = elapsed - _lastElapsed;
    _lastElapsed = elapsed;
    final double rawDt = delta.inMicroseconds / 1000000.0;
    final double dt = rawDt.clamp(0.0, StrobePhaseMath.maxFrameDeltaSeconds);
    if (dt <= 0.0) {
      return;
    }

    final bool active =
        widget.isRecording && widget.noteName != "--" && widget.frequency > 20;
    _smoothCents = StrobePhaseMath.stepSmoothCents(
      currentCents: _smoothCents,
      targetCents: widget.cents,
      dtSeconds: dt,
      isActive: active,
    );
    if (active) {
      _phaseNotifier.value = StrobePhaseMath.advancePhase(
        currentPhase: _phaseNotifier.value,
        smoothCents: _smoothCents,
        dtSeconds: dt,
      );
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phaseNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool hasSound =
        (widget.isRecording || widget.frequency > 0) && widget.noteName != "--";
    final double deadCenterThreshold = (widget.centsTolerance * 0.4).clamp(
      1.5,
      10.0,
    );
    final bool isDeadCenter =
        hasSound && widget.cents.abs() <= deadCenterThreshold;
    final bool isFairlyTuned =
        hasSound && widget.cents.abs() <= widget.centsTolerance;

    final p = widget.palette ?? TunnerThemePalette.obsidianStudio;

    final Color statusColor = isDeadCenter
        ? p.correctPitchColor
        : isFairlyTuned
        ? p.correctPitchColor.withValues(alpha: 0.8)
        : widget.cents < 0
        ? StudioThemeScope.tokensOf(context).accentPrimary
        : p.warningPitchColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: p.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDeadCenter
              ? p.correctPitchColor.withValues(alpha: 0.75)
              : p.staffLinesColor.withValues(alpha: 0.25),
          width: isDeadCenter ? 2.0 : 1.0,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        "NOTA FUNDAMENTAL",
                        style: TextStyle(
                          color: p.textMutedColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                      if (widget.onPlayReferenceTone != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: widget.onPlayReferenceTone,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.correctPitchColor.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: p.correctPitchColor.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StudioIcon(
                                  StudioIconId.audioVolumeOn,
                                  size: 10,
                                  color: p.correctPitchColor,
                                  tintCustomAsset: true,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  "ESCUCHAR A4",
                                  style: TextStyle(
                                    fontSize: 8,
                                    color: p.correctPitchColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.noteName,
                    style: TextStyle(
                      color: hasSound ? statusColor : p.textMutedColor,
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -1,
                    ),
                  ),
                  if ((widget.isNoteHeld ?? _fallbackHold.isLocked) &&
                      hasSound) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Nota estable',
                      style: TextStyle(
                        color: p.correctPitchColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                  if (widget.soundingNoteName != null &&
                      widget.soundingNoteName != "--" &&
                      hasSound) ...[
                    const SizedBox(height: 2),
                    Text(
                      "Real: ${widget.soundingNoteName}",
                      style: TextStyle(
                        color: p.secondaryAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    hasSound
                        ? "${widget.frequency.toStringAsFixed(1)} Hz"
                        : "-- Hz",
                    style: TextStyle(
                      color: p.textColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      hasSound
                          ? "${widget.cents >= 0 ? '+' : ''}${widget.cents.toStringAsFixed(1)} cents"
                          : "-- cents",
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            width: double.infinity,
            child: RepaintBoundary(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CustomPaint(
                  painter: _StrobePainter(
                    phaseListenable: _phaseNotifier,
                    hasSound: hasSound,
                    cents: widget.cents,
                    statusColor: statusColor,
                    palette: p,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "-50",
                style: TextStyle(color: p.textMutedColor, fontSize: 10),
              ),
              Text(
                "-25",
                style: TextStyle(color: p.textMutedColor, fontSize: 10),
              ),
              Text(
                "PERFECTO (0)",
                style: TextStyle(
                  color: isDeadCenter ? p.correctPitchColor : p.textMutedColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                "+25",
                style: TextStyle(color: p.textMutedColor, fontSize: 10),
              ),
              Text(
                "+50",
                style: TextStyle(color: p.textMutedColor, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StrobePainter extends CustomPainter {
  final ValueListenable<double> phaseListenable;
  final bool hasSound;
  final double cents;
  final Color statusColor;
  final TunnerThemePalette palette;

  _StrobePainter({
    required this.phaseListenable,
    required this.hasSound,
    required this.cents,
    required this.statusColor,
    required this.palette,
  }) : super(repaint: phaseListenable);

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final double phase = phaseListenable.value;
    final double safePhase = phase.isFinite ? phase : 0.0;
    final double safeCents = cents.isFinite ? cents : 0.0;

    final bgPaint = Paint()
      ..color = palette.brightness == Brightness.dark
          ? StudioDesignTokens.studioOledMonochrome.inputSurface
          : StudioDesignTokens.studioLight.canvasBackground;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final double barWidth = 14.0;
    final double gap = 10.0;
    final double cycle = barWidth + gap;
    final int count = (size.width / cycle).ceil() + 4;

    final double normalizedOffset = (safePhase / (2 * pi)) * cycle;

    final barPaint = Paint()
      ..color = hasSound
          ? statusColor.withValues(alpha: 0.85)
          : palette.textMutedColor.withValues(alpha: 0.2)
      ..style = PaintingStyle.fill;

    final double barTop = size.height >= 8.0 ? 4.0 : 0.0;
    final double barHeight = max(0.0, size.height - (barTop * 2.0));

    if (barHeight > 0.0) {
      for (int i = -2; i < count; i++) {
        final double x = (i * cycle) + normalizedOffset;
        if (x + barWidth >= 0 && x <= size.width) {
          final rrect = RRect.fromRectAndRadius(
            Rect.fromLTWH(x, barTop, barWidth, barHeight),
            const Radius.circular(3),
          );
          canvas.drawRRect(rrect, barPaint);
        }
      }
    }

    final double centerX = size.width / 2;
    final centerLinePaint = Paint()
      ..color = hasSound && safeCents.abs() <= 3.0
          ? palette.correctPitchColor
          : palette.textColor
      ..strokeWidth = 2.5;

    canvas.drawLine(
      Offset(centerX, 0),
      Offset(centerX, size.height),
      centerLinePaint,
    );

    final trianglePaint = Paint()
      ..color = hasSound && safeCents.abs() <= 3.0
          ? palette.correctPitchColor
          : palette.textMutedColor
      ..style = PaintingStyle.fill;

    final double triH = min(5.0, size.height / 2.0);
    final topPath = Path()
      ..moveTo(centerX - 5, 0)
      ..lineTo(centerX + 5, 0)
      ..lineTo(centerX, triH)
      ..close();
    canvas.drawPath(topPath, trianglePaint);

    final bottomPath = Path()
      ..moveTo(centerX - 5, size.height)
      ..lineTo(centerX + 5, size.height)
      ..lineTo(centerX, size.height - triH)
      ..close();
    canvas.drawPath(bottomPath, trianglePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StrobePainter oldDelegate) {
    return oldDelegate.phaseListenable != phaseListenable ||
        oldDelegate.cents != cents ||
        oldDelegate.hasSound != hasSound ||
        oldDelegate.statusColor != statusColor ||
        oldDelegate.palette != palette;
  }
}
