/// Quantized beat fractions supported by the Pro DJ Auto-Loop engine.
const List<double> kSupportedLoopBeatFractions = [
  0.03125, // 1/32 beat
  0.0625, // 1/16 beat
  0.125, // 1/8 beat
  0.25, // 1/4 beat
  0.5, // 1/2 beat
  1.0, // 1 beat
  2.0, // 2 beats
  4.0, // 4 beats (1 bar)
  8.0, // 8 beats (2 bars)
  16.0, // 16 beats (4 bars)
  32.0, // 8 bars
  64.0, // 16 bars
  128.0, // 32 bars
];

/// Pure Dart quantized Auto-Loop, Beat Jump, and Slip Mode timeline engine.
class DjLoopAndSlipEngine {
  DjLoopAndSlipEngine._();

  /// Computes exact loop duration in milliseconds for [beats] at [effectiveBpm].
  ///
  /// Formula: T_loop = beats * (60000 / effectiveBpm).
  /// Rounded to the nearest millisecond for the UI timeline.
  static int computeLoopDurationMs({
    required double beats,
    required double effectiveBpm,
  }) {
    if (!effectiveBpm.isFinite ||
        effectiveBpm <= 0 ||
        !beats.isFinite ||
        beats <= 0) {
      return 1;
    }
    final rawMs = (beats * (60000.0 / effectiveBpm)).round();
    return rawMs.clamp(1, 36000000);
  }

  /// Quantizes a millisecond position to the nearest beat boundary.
  static int quantizeToNearestBeatMs({
    required int positionMs,
    required double effectiveBpm,
  }) {
    if (effectiveBpm <= 0) return positionMs;
    final beatMs = 60000.0 / effectiveBpm;
    final beatIndex = (positionMs / beatMs).round();
    return (beatIndex * beatMs).round().clamp(0, 36000000);
  }

  /// Halves the current beat fraction down to the 1/32 beat floor.
  static double halveBeats(double currentBeats) {
    final halved = currentBeats / 2.0;
    return halved < 0.03125 ? 0.03125 : halved;
  }

  /// Doubles the current beat fraction up to the 128-beat ceiling.
  static double doubleBeats(double currentBeats) {
    final doubled = currentBeats * 2.0;
    return doubled > 128.0 ? 128.0 : doubled;
  }

  /// Computes a jump in track time; playback speed does not change beat spacing.
  static int computeBeatJumpPositionMs({
    required int currentPositionMs,
    required double beatDelta,
    required double trackBpm,
    required int durationMs,
  }) {
    if (!trackBpm.isFinite ||
        trackBpm <= 0 ||
        !beatDelta.isFinite ||
        durationMs <= 0) {
      return currentPositionMs;
    }
    final deltaMs = beatDelta * (60000.0 / trackBpm);
    if (!deltaMs.isFinite) return currentPositionMs;
    return (currentPositionMs + deltaMs).clamp(0, durationMs).round();
  }

  /// Wraps playhead inside [loopStartMs, loopEndMs) when looping is active.
  static int wrapLoopPosition({
    required int nextPositionMs,
    required int loopStartMs,
    required int loopEndMs,
  }) {
    final loopLen = loopEndMs - loopStartMs;
    if (loopLen <= 0) return nextPositionMs;
    if (nextPositionMs >= loopEndMs) {
      final overflow = (nextPositionMs - loopStartMs) % loopLen;
      return loopStartMs + overflow;
    }
    if (nextPositionMs < loopStartMs) {
      return loopStartMs;
    }
    return nextPositionMs;
  }

  /// Resolves the target position when releasing a slip-capable performance
  /// gesture (scratch, hot-cue hold, or loop exit).
  static int resolveSlipReleasePositionMs({
    required bool isSlipModeActive,
    required int slipPositionMs,
    required int currentPositionMs,
    required int durationMs,
  }) {
    final maxMs = durationMs < 0 ? 0 : durationMs;
    final target = isSlipModeActive ? slipPositionMs : currentPositionMs;
    return target.clamp(0, maxMs);
  }

  /// Formats a beat fraction into clean DJ hardware notation (e.g. '1/4', '4').
  static String formatBeatLabel(double beats) {
    if (beats >= 1.0) return '${beats.toInt()}';
    final denom = (1.0 / beats).round();
    return '1/$denom';
  }
}
