import 'package:flutter/material.dart';

/// ADSR envelope stage.
enum AdsrStage { idle, attack, decay, sustain, release }

/// Real-time linear/exponential ADSR envelope generator routable as CV in SignalBus.
class AdsrEnvelopeModule {
  double attackSeconds;
  double decaySeconds;
  double sustainLevel; // [0.0, 1.0]
  double releaseSeconds;

  AdsrStage _stage = AdsrStage.idle;
  double _level = 0.0;

  AdsrEnvelopeModule({
    double attackSeconds = 0.02,
    double decaySeconds = 0.15,
    double sustainLevel = 0.7,
    double releaseSeconds = 0.25,
  }) : attackSeconds = attackSeconds.clamp(0.001, 10.0),
       decaySeconds = decaySeconds.clamp(0.001, 10.0),
       sustainLevel = sustainLevel.clamp(0.0, 1.0),
       releaseSeconds = releaseSeconds.clamp(0.001, 10.0);

  AdsrStage get stage => _stage;
  double get currentLevel => _level;

  void noteOn() {
    _stage = AdsrStage.attack;
  }

  void noteOff() {
    if (_stage != AdsrStage.idle) {
      _stage = AdsrStage.release;
    }
  }

  /// Advances the envelope by [dtSeconds] and returns CV output in `[0.0, 1.0]`.
  double step(double dtSeconds) {
    if (!dtSeconds.isFinite || dtSeconds <= 0.0) return _level;
    switch (_stage) {
      case AdsrStage.idle:
        _level = 0.0;
      case AdsrStage.attack:
        _level += dtSeconds / attackSeconds;
        if (_level >= 1.0) {
          _level = 1.0;
          _stage = AdsrStage.decay;
        }
      case AdsrStage.decay:
        _level -= (1.0 - sustainLevel) * (dtSeconds / decaySeconds);
        if (_level <= sustainLevel) {
          _level = sustainLevel;
          _stage = AdsrStage.sustain;
        }
      case AdsrStage.sustain:
        _level = sustainLevel;
      case AdsrStage.release:
        _level -=
            (sustainLevel > 0.05 ? sustainLevel : 1.0) *
            (dtSeconds / releaseSeconds);
        if (_level <= 0.0) {
          _level = 0.0;
          _stage = AdsrStage.idle;
        }
    }
    return _level.clamp(0.0, 1.0);
  }
}

/// Interactive visual ADSR curve painter for modular rack cards.
class AdsrCurvePainter extends CustomPainter {
  final double attackSeconds;
  final double decaySeconds;
  final double sustainLevel;
  final double releaseSeconds;
  final Color lineColor;
  final Color fillColor;

  const AdsrCurvePainter({
    required this.attackSeconds,
    required this.decaySeconds,
    required this.sustainLevel,
    required this.releaseSeconds,
    required this.lineColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final totalTime = attackSeconds + decaySeconds + 0.35 + releaseSeconds;
    final ax = (attackSeconds / totalTime) * size.width;
    final dx = ((attackSeconds + decaySeconds) / totalTime) * size.width;
    final sx = ((attackSeconds + decaySeconds + 0.35) / totalTime) * size.width;
    final sustainY = size.height * (1.0 - sustainLevel.clamp(0.0, 1.0));

    final stroke = Path()
      ..moveTo(0, size.height)
      ..lineTo(ax, 2.0)
      ..lineTo(dx, sustainY)
      ..lineTo(sx, sustainY)
      ..lineTo(size.width, size.height);

    final fill = Path.from(stroke)..close();
    canvas.drawPath(
      fill,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      stroke,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant AdsrCurvePainter oldDelegate) =>
      oldDelegate.attackSeconds != attackSeconds ||
      oldDelegate.decaySeconds != decaySeconds ||
      oldDelegate.sustainLevel != sustainLevel ||
      oldDelegate.releaseSeconds != releaseSeconds ||
      oldDelegate.lineColor != lineColor;
}
