part of 'native_audio_engine_ffi.dart';

mixin _NativeEngineControls on _NativeEngineBindings {
  @override
  int setGainRampMs(int milliseconds) {
    if (!GainRampPreferences.accepts(milliseconds)) return -1;
    return _enqueue(
      TunnerEngineCommandType.setGainRampMs,
      0,
      0,
      0,
      milliseconds.toDouble(),
      0,
    );
  }

  int setTrackGainDb(int trackIndex, double gainDb, {double rampMs = 0.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackGainDb,
      trackIndex,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  int setTrackPan(int trackIndex, double pan, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackPan,
      trackIndex,
      0,
      0,
      pan,
      rampMs,
    );
  }

  int setTrackMute(int trackIndex, bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setTrackMute,
      trackIndex,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackPaused(int trackIndex, bool paused) {
    return _enqueue(
      TunnerEngineCommandType.setTrackPaused,
      trackIndex,
      0,
      paused ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackSolo(int trackIndex, bool solo) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSolo,
      trackIndex,
      0,
      solo ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackRouteBus(int trackIndex, int busIndex) {
    final unassign = busIndex < 0 ? 0xFFFFFFFF : 0;
    return _enqueue(
      TunnerEngineCommandType.setTrackRouteBus,
      trackIndex,
      busIndex < 0 ? 0 : busIndex,
      unassign,
      0.0,
      0.0,
    );
  }

  int setTrackSendDb(
    int trackIndex,
    int busIndex,
    double sendDb, {
    double rampMs = 0.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSendDb,
      trackIndex,
      busIndex,
      0,
      sendDb,
      rampMs,
    );
  }

  /// Configura o deshabilita la pista clave que atenúa [targetTrack].
  int setTrackSidechainRoute(
    int targetTrack,
    int keyTrack, {
    required bool enabled,
  }) {
    if (targetTrack < 0 || targetTrack >= maxTracks) return -1;
    if (enabled &&
        (keyTrack < 0 || keyTrack >= maxTracks || keyTrack == targetTrack)) {
      return -1;
    }
    return _enqueue(
      TunnerEngineCommandType.setTrackSidechainRoute,
      targetTrack,
      keyTrack < 0 ? 0 : keyTrack,
      enabled ? 1 : 0,
      0.0,
      0.0,
    );
  }

  /// Ajusta umbral dBFS y ratio para la reducción sidechain de una pista.
  int setTrackSidechainDynamics(
    int targetTrack, {
    required double thresholdDb,
    required double ratio,
  }) {
    if (targetTrack < 0 ||
        targetTrack >= maxTracks ||
        !thresholdDb.isFinite ||
        thresholdDb < TunnerSidechainControlRange.minThresholdDb ||
        thresholdDb > TunnerSidechainControlRange.maxThresholdDb ||
        !ratio.isFinite ||
        ratio < TunnerSidechainControlRange.minRatio ||
        ratio > TunnerSidechainControlRange.maxRatio) {
      return -1;
    }
    return _enqueue(
      TunnerEngineCommandType.setTrackSidechainDynamics,
      targetTrack,
      0,
      0,
      thresholdDb,
      ratio,
    );
  }

  /// Ajusta ataque y release en ms para la reducción sidechain de una pista.
  int setTrackSidechainTimes(
    int targetTrack, {
    required double attackMs,
    required double releaseMs,
  }) {
    if (targetTrack < 0 ||
        targetTrack >= maxTracks ||
        !attackMs.isFinite ||
        attackMs < TunnerSidechainControlRange.minAttackMs ||
        attackMs > TunnerSidechainControlRange.maxAttackMs ||
        !releaseMs.isFinite ||
        releaseMs < TunnerSidechainControlRange.minReleaseMs ||
        releaseMs > TunnerSidechainControlRange.maxReleaseMs) {
      return -1;
    }
    return _enqueue(
      TunnerEngineCommandType.setTrackSidechainTimes,
      targetTrack,
      0,
      0,
      attackMs,
      releaseMs,
    );
  }

  int setTrackSineSource(
    int trackIndex, {
    required double frequencyHz,
    double amplitude = 1.0,
    bool active = true,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSourceSine,
      trackIndex,
      0,
      active ? 1 : 0,
      frequencyHz,
      amplitude,
    );
  }

  int setBusGainDb(int busIndex, double gainDb, {double rampMs = 0.0}) {
    return _enqueue(
      TunnerEngineCommandType.setBusGainDb,
      busIndex,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  int setBusPan(int busIndex, double pan, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setBusPan,
      busIndex,
      0,
      0,
      pan,
      rampMs,
    );
  }

  int setBusMute(int busIndex, bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setBusMute,
      busIndex,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setBusSolo(int busIndex, bool solo) {
    return _enqueue(
      TunnerEngineCommandType.setBusSolo,
      busIndex,
      0,
      solo ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterGainDb(double gainDb, {double rampMs = 0.0}) {
    return _enqueue(
      TunnerEngineCommandType.setMasterGainDb,
      0,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  @override
  int setMasterMute(bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setMasterMute,
      0,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterLimiter({
    required bool enabled,
    double thresholdDb = -0.3,
    double releaseMs = 50.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setMasterLimiter,
      0,
      0,
      enabled ? 1 : 0,
      thresholdDb,
      releaseMs,
    );
  }

  @override
  int setMasterLimiterMultiband(bool enabled) {
    return _enqueue(
      TunnerEngineCommandType.setMasterLimiterMultiband,
      0,
      0,
      enabled ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterEqBand(
    int band, {
    required double gainLinear,
    bool kill = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setMasterEqBand,
      0,
      band.clamp(0, 2),
      kill ? 1 : 0,
      gainLinear,
      rampMs,
    );
  }

  @override
  int setMasterEqBypass(bool bypassed, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setMasterEqBypass,
      0,
      0,
      bypassed ? 1 : 0,
      rampMs,
      0.0,
    );
  }

  @override
  int setMasterCompThreshold(double thresholdDb) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompThreshold,
      0,
      0,
      0,
      thresholdDb,
      0.0,
    );
  }

  @override
  int setMasterCompRatio(double ratio) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompRatio,
      0,
      0,
      0,
      ratio,
      0.0,
    );
  }

  @override
  int setMasterCompBypass(bool bypassed) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompBypass,
      0,
      0,
      bypassed ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterMono(bool mono) {
    return _enqueue(
      TunnerEngineCommandType.setMasterMono,
      0,
      0,
      mono ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackEqBand(
    int trackIndex,
    int band, {
    required double gainLinear,
    bool kill = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackEqBand,
      trackIndex,
      band.clamp(0, 2),
      kill ? 1 : 0,
      gainLinear,
      rampMs,
    );
  }

  int setTrackEqBypass(int trackIndex, bool bypassed, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackEqBypass,
      trackIndex,
      0,
      bypassed ? 1 : 0,
      rampMs,
      0.0,
    );
  }

  /// Enables or bypasses the analytic binaural panner for a track.
  ///
  /// The signal is spatialized as a mono source; [rampMs] is bounded to one
  /// second to keep the render-side sample counter within a deterministic range.
  int setTrackBinauralPanner(
    int trackIndex, {
    required bool enabled,
    required double azimuthDegrees,
    double rampMs = 5.0,
  }) {
    if (!isNativeAvailable ||
        trackIndex < 0 ||
        trackIndex >= kTunnerEngineMaxTracks ||
        !azimuthDegrees.isFinite ||
        !rampMs.isFinite ||
        rampMs < 0.0 ||
        rampMs > 1000.0) {
      return -1;
    }
    return _enqueue(
      TunnerEngineCommandType.setTrackBinauralPanner,
      trackIndex,
      0,
      enabled ? 1 : 0,
      azimuthDegrees,
      rampMs,
    );
  }

  int setTrackFilter(
    int trackIndex,
    double position, {
    bool bypassed = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackFilter,
      trackIndex,
      0,
      bypassed ? 1 : 0,
      position,
      rampMs,
    );
  }

  int setTrackDelay(
    int trackIndex, {
    required bool active,
    required int delaySamples,
    double feedback = 0.4,
    double dryWet = 0.5,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackDelay,
      trackIndex,
      delaySamples.clamp(1, 65535),
      active ? 1 : 0,
      feedback,
      dryWet,
    );
  }

  int setTrackBeatFx(
    int trackIndex, {
    required int effectType,
    required bool active,
    double dryWet = 0.5,
    double param = 0.45,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackBeatFx,
      trackIndex,
      effectType.clamp(0, 5),
      active ? 1 : 0,
      dryWet.clamp(0.0, 1.0),
      param.clamp(0.0, 1.0),
    );
  }

  int setTrackBeatFxTiming(
    int trackIndex, {
    required double bpm,
    required double beatFactor,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackBeatFxTiming,
      trackIndex,
      0,
      0,
      bpm.clamp(40.0, 240.0),
      beatFactor.clamp(0.03125, 8.0),
    );
  }

  int setTrackTimePitch(
    int trackIndex, {
    required bool keyLock,
    required double tempoRatio,
    double pitchSemitones = 0.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackTimePitch,
      trackIndex,
      0,
      keyLock ? 1 : 0,
      tempoRatio,
      pitchSemitones,
    );
  }

  int setTrackLoop(int trackIndex, bool loopEnabled) {
    return _enqueue(
      TunnerEngineCommandType.setTrackLoop,
      trackIndex,
      0,
      loopEnabled ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setBusReverb(
    int busIndex, {
    required bool active,
    double roomSize = 0.5,
    double damping = 0.5,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setBusReverb,
      busIndex,
      0,
      active ? 1 : 0,
      roomSize,
      damping,
    );
  }

  int setBusReverbMix(
    int busIndex, {
    required double wet,
    double width = 1.0,
    bool bypassed = false,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setBusReverbMix,
      busIndex,
      0,
      bypassed ? 1 : 0,
      wet,
      width,
    );
  }
}
