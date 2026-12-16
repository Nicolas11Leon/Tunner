import 'dart:math' as math;

/// Suavizado causal de tonos confirmados. El estado pertenece a un worker.
class PitchStabilityFilter {
  static const double maxTimeMs = 500.0;
  static const double resetJumpCents = 10.0;
  double? _logPitch;

  static double validatedTimeMs(double value) =>
      value.isFinite && value >= 0 && value <= maxTimeMs ? value : 0.0;

  void reset() => _logPitch = null;

  double process(
    double pitchHz, {
    required double timeMs,
    required int hop,
    required int sampleRate,
  }) {
    if (!pitchHz.isFinite || pitchHz <= 0 || sampleRate <= 0 || hop <= 0) {
      reset();
      return pitchHz;
    }
    final current = math.log(pitchHz);
    final previous = _logPitch;
    final validTimeMs = validatedTimeMs(timeMs);
    if (previous == null ||
        validTimeMs == 0 ||
        (current - previous).abs() * 1200 / math.ln2 > resetJumpCents) {
      _logPitch = current;
      return pitchHz;
    }
    final alpha = 1 - math.exp(-hop * 1000 / (sampleRate * validTimeMs));
    final next = previous + alpha * (current - previous);
    _logPitch = next;
    return math.exp(next);
  }
}
