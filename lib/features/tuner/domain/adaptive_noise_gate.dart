import 'dart:math' as math;

/// RMS gate with a bounded noise estimate and separate open and close levels.
class AdaptiveNoiseGate {
  // 20 log10(2.2) = 6.85 dB headroom over the estimated noise.
  static const double noiseMargin = 2.2;
  // Closing 20% below opening prevents chatter near the boundary.
  static const double closeRatio = 0.8;
  // Time constants in seconds for rising and falling background noise.
  static const double riseSeconds = 1.5;
  static const double fallSeconds = 0.3;
  // Limit each observation to twice the floor to reject isolated transients.
  static const double observationLimit = 2.0;

  double _minimum;
  double _floor;
  bool _open = false;

  AdaptiveNoiseGate({double minimum = 0.005})
    : _minimum = _validMinimum(minimum),
      _floor = _validMinimum(minimum) / noiseMargin;

  static double _validMinimum(double value) =>
      value.isFinite && value > 0 ? value : 0.005;

  double get noiseFloor => _floor;
  double get openThreshold => math.max(_minimum, _floor * noiseMargin);
  bool get isOpen => _open;

  void reset({double? minimum}) {
    if (minimum != null) _minimum = _validMinimum(minimum);
    _floor = _minimum / noiseMargin;
    _open = false;
  }

  /// [elapsedSeconds] is the duration of newly consumed audio, not window size.
  bool process({
    required double rms,
    required bool tonal,
    required double elapsedSeconds,
  }) {
    if (!rms.isFinite ||
        rms < 0 ||
        !elapsedSeconds.isFinite ||
        elapsedSeconds <= 0) {
      _open = false;
      return false;
    }
    if (!tonal) {
      final observed = math.min(rms, _floor * observationLimit);
      final tau = observed > _floor ? riseSeconds : fallSeconds;
      final alpha = 1.0 - math.exp(-elapsedSeconds / tau);
      _floor += (observed - _floor) * alpha;
      // Silence must not collapse the estimator to zero permanently.
      _floor = math.max(_floor, _minimum / noiseMargin);
    }
    final threshold = openThreshold;
    _open = rms >= (_open ? threshold * closeRatio : threshold);
    return _open;
  }
}
