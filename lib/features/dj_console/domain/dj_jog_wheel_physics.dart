import 'dart:math' as math;

/// Tactile behavior mode for a DJ jog wheel platter.
enum DjJogMode {
  /// Turntable platter physics: touching stops/holds the platter (touch-stop),
  /// dragging scrubs directly, and releasing with velocity coasts with inertia
  /// (supports backspin and motor-torque recovery).
  vinyl,

  /// CDJ-style platter physics: touching does not hard-stop playback while
  /// playing; dragging applies smooth tempo pitch-bend when playing or
  /// frame-accurate cueing when paused, with tight release damping.
  cdj,
}

/// Mutable per-deck physical state for jog wheel touch and inertia coasting.
class DjJogDeckState {
  bool isTouching = false;
  double angularVelocityRadPerSec = 0.0;
  bool heldPlaybackOnTouch = false;

  bool get isCoasting => !isTouching && angularVelocityRadPerSec != 0.0;

  void reset() {
    isTouching = false;
    angularVelocityRadPerSec = 0.0;
    heldPlaybackOnTouch = false;
  }
}

/// Result of advancing jog wheel inertia for a single simulation step.
class DjJogInertiaStep {
  final double deltaRadians;
  final double nextAngularVelocityRadPerSec;
  final bool settled;

  const DjJogInertiaStep({
    required this.deltaRadians,
    required this.nextAngularVelocityRadPerSec,
    required this.settled,
  });
}

/// Pure-Dart physics model for DJ jog wheel sensitivity, torque, touch-stop,
/// backspin inertia decay, and CDJ pitch-bend response.
class DjJogWheelPhysics {
  DjJogWheelPhysics._();

  /// Minimum and maximum jog sensitivity multipliers matching AUDIO-US-4.3
  /// (`AppUserSettingsEntity.jogSensitivity` valid range `[0.1, 10.0]`).
  static const double minSensitivity = 0.1;
  static const double maxSensitivity = 10.0;
  static const double defaultSensitivity = 1.0;

  /// Normalized torque bounds: 0.2 = low-torque loose platter (long backspin),
  /// 1.0 = standard direct-drive torque, 2.5 = high-torque tight braking.
  static const double minTorque = 0.2;
  static const double maxTorque = 2.5;
  static const double defaultTorque = 1.0;

  /// Maximum angular velocity cap in rad/s (~7.16 rev/s, preventing extreme
  /// numeric jumps from synthetic gesture spikes).
  static const double maxAngularVelocityRadPerSec = 45.0;

  /// Minimum release velocity in rad/s required to enter inertia coasting.
  static const double minCoastingThresholdRadPerSec = 0.35;

  /// Velocity threshold in rad/s below which coasting snaps to rest (0.0).
  static const double stopVelocityThresholdRadPerSec = 0.08;

  /// Exponential damping coefficient (1/s) at unit torque (`torque = 1.0`).
  /// Vinyl mode: tau = 1 / 2.8 ~= 0.357 s time constant (~1.1 s to 5% speed).
  /// CDJ mode: tau = 1 / 9.0 ~= 0.111 s time constant (~0.33 s crisp settle).
  static const double vinylBaseDampingPerSec = 2.8;
  static const double cdjBaseDampingPerSec = 9.0;

  /// Milliseconds of track position scrubbed per radian of platter rotation.
  /// At 33.33 RPM (1.8 s per revolution = 2*pi rad), 1 rev ~= 1800 ms -> ~286 ms/rad;
  /// scaled up to 800 ms/rad for responsive touch-screen scrubbing.
  static const double scrubMsPerRadian = 800.0;

  /// Angular delta threshold (rad) separating fine beat-nudge from coarse scrub.
  static const double nudgeThresholdRadians = 0.6;

  static double clampSensitivity(double value) {
    if (!value.isFinite) return defaultSensitivity;
    return value.clamp(minSensitivity, maxSensitivity).toDouble();
  }

  static double clampTorque(double value) {
    if (!value.isFinite) return defaultTorque;
    return value.clamp(minTorque, maxTorque).toDouble();
  }

  static double clampAngularVelocity(double value) {
    if (!value.isFinite) return 0.0;
    return value
        .clamp(-maxAngularVelocityRadPerSec, maxAngularVelocityRadPerSec)
        .toDouble();
  }

  /// Scales raw gesture/scroll radians by persisted [sensitivity].
  static double scaleDelta(
    double rawDeltaRadians, {
    double sensitivity = defaultSensitivity,
  }) {
    if (!rawDeltaRadians.isFinite) return 0.0;
    return rawDeltaRadians * clampSensitivity(sensitivity);
  }

  /// Returns true when touching the jog wheel should hold normal playback
  /// (Vinyl touch-stop behavior) rather than letting the track keep playing.
  static bool shouldHoldPlaybackOnTouch({
    required DjJogMode mode,
    required bool isPlaying,
  }) {
    return mode == DjJogMode.vinyl && isPlaying;
  }

  /// Transitions [state] into active touch, cancelling any prior inertia coast.
  static void beginTouch(
    DjJogDeckState state, {
    required DjJogMode mode,
    required bool isPlaying,
  }) {
    state.isTouching = true;
    state.angularVelocityRadPerSec = 0.0;
    state.heldPlaybackOnTouch = shouldHoldPlaybackOnTouch(
      mode: mode,
      isPlaying: isPlaying,
    );
  }

  /// Releases touch on [state] and seeds initial coasting velocity when the
  /// release velocity exceeds [minCoastingThresholdRadPerSec].
  static void endTouch(
    DjJogDeckState state, {
    required double releaseAngularVelocityRadPerSec,
    required DjJogMode mode,
    double sensitivity = defaultSensitivity,
  }) {
    state.isTouching = false;
    state.heldPlaybackOnTouch = false;

    final scaledVelocity = clampAngularVelocity(
      releaseAngularVelocityRadPerSec * clampSensitivity(sensitivity),
    );

    if (scaledVelocity.abs() < minCoastingThresholdRadPerSec) {
      state.angularVelocityRadPerSec = 0.0;
      return;
    }

    // CDJ jogs have lighter flywheel momentum than heavy vinyl platters.
    final modeFactor = mode == DjJogMode.vinyl ? 1.0 : 0.35;
    state.angularVelocityRadPerSec = clampAngularVelocity(
      scaledVelocity * modeFactor,
    );
  }

  /// Advances exponential inertia decay by [dtSeconds] and updates [state].
  static DjJogInertiaStep stepInertia({
    required DjJogDeckState state,
    required DjJogMode mode,
    required double torque,
    required double dtSeconds,
  }) {
    if (state.isTouching ||
        state.angularVelocityRadPerSec == 0.0 ||
        !dtSeconds.isFinite ||
        dtSeconds <= 0.0) {
      return DjJogInertiaStep(
        deltaRadians: 0.0,
        nextAngularVelocityRadPerSec: state.angularVelocityRadPerSec,
        settled: state.angularVelocityRadPerSec == 0.0,
      );
    }

    final clampedTorque = clampTorque(torque);
    final baseDamping = mode == DjJogMode.vinyl
        ? vinylBaseDampingPerSec
        : cdjBaseDampingPerSec;
    final dampingRate = baseDamping * clampedTorque;
    final decayFactor = math.exp(-dampingRate * dtSeconds);

    final v0 = state.angularVelocityRadPerSec;
    final v1 = v0 * decayFactor;

    // Trapezoidal integration over [0, dtSeconds] for smooth angular displacement.
    final deltaRadians = 0.5 * (v0 + v1) * dtSeconds;

    if (v1.abs() < stopVelocityThresholdRadPerSec) {
      state.angularVelocityRadPerSec = 0.0;
      return DjJogInertiaStep(
        deltaRadians: deltaRadians,
        nextAngularVelocityRadPerSec: 0.0,
        settled: true,
      );
    }

    state.angularVelocityRadPerSec = v1;
    return DjJogInertiaStep(
      deltaRadians: deltaRadians,
      nextAngularVelocityRadPerSec: v1,
      settled: false,
    );
  }

  /// Computes temporary playback rate modulation for scrub/pitch-bend feel.
  /// In [DjJogMode.cdj] while playing, modulation is gentle pitch-bend;
  /// in [DjJogMode.vinyl], modulation tracks platter velocity more aggressively.
  static double computePlaybackRate({
    required double basePitchMultiplier,
    required double deltaRadians,
    required DjJogMode mode,
    required bool isPlaying,
  }) {
    final gain = (mode == DjJogMode.cdj && isPlaying) ? 0.65 : 2.0;
    return (basePitchMultiplier + (deltaRadians * gain)).clamp(0.2, 3.0);
  }
}
