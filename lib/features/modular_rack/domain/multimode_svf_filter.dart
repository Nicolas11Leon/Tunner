import 'dart:math' as math;

/// Filter response modes for the Zero-Delay Feedback State Variable Filter (ZDF/SVF).
enum MultimodeFilterType { lowPass, bandPass, highPass, notch }

/// Zero-Delay Feedback State Variable Filter (Cytomic / Vadim Zavalishin topology)
/// supporting stable self-oscillation across the audible spectrum `[20 Hz, 20 kHz]`.
class MultimodeSvfFilter {
  MultimodeFilterType mode;
  double cutoffHz;
  double resonance; // [0.0, 1.0], where >= 0.98 self-oscillates cleanly
  final double sampleRate;

  double _ic1eq = 0.0;
  double _ic2eq = 0.0;

  MultimodeSvfFilter({
    this.mode = MultimodeFilterType.lowPass,
    double cutoffHz = 1200.0,
    double resonance = 0.35,
    this.sampleRate = 48000.0,
  }) : cutoffHz = cutoffHz.clamp(20.0, 20000.0),
       resonance = resonance.clamp(0.0, 1.0);

  void reset() {
    _ic1eq = 0.0;
    _ic2eq = 0.0;
  }

  /// Processes a single audio sample in-place with zero heap allocations.
  double processSample(double input) {
    final safeIn = input.isFinite ? input : 0.0;
    final maxCutoff = math.min(20000.0, sampleRate * 0.45);
    final fc = cutoffHz.clamp(20.0, maxCutoff);

    // Prewarped bilinear integrator gain g = tan(pi * fc / fs)
    final g = math.tan(math.pi * fc / sampleRate);
    // Damping k = 2 * (1 - resonance), reaching near-zero for self-oscillation
    final k = 2.0 * (1.0 - resonance.clamp(0.0, 0.998));

    final a1 = 1.0 / (1.0 + g * (g + k));
    final a2 = g * a1;
    final a3 = g * a2;

    final v3 = safeIn - _ic2eq;
    final v1 = a1 * _ic1eq + a2 * v3;
    final v2 = _ic2eq + a2 * _ic1eq + a3 * v3;

    _ic1eq = 2.0 * v1 - _ic1eq;
    _ic2eq = 2.0 * v2 - _ic2eq;

    // Soft-clip state feedback only at extreme self-oscillation to keep energy bounded
    if (_ic1eq.abs() > 4.0) _ic1eq = _ic1eq.clamp(-4.0, 4.0);
    if (_ic2eq.abs() > 4.0) _ic2eq = _ic2eq.clamp(-4.0, 4.0);

    final low = v2;
    final band = v1;
    final high = safeIn - (k * v1) - v2;
    final notch = low + high;

    return switch (mode) {
      MultimodeFilterType.lowPass => low,
      MultimodeFilterType.bandPass => band,
      MultimodeFilterType.highPass => high,
      MultimodeFilterType.notch => notch,
    };
  }

  /// Processes a buffer in-place.
  void processBlock(List<double> buffer) {
    for (int i = 0; i < buffer.length; i++) {
      buffer[i] = processSample(buffer[i]);
    }
  }
}
