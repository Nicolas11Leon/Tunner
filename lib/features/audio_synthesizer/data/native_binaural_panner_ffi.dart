part of 'native_audio_engine_ffi.dart';

/// Native per-track ITD/ILD panning controls, kept separate from the large FFI
/// binding so the platform ABI wrapper remains small and auditable.
extension NativeAudioEngineBinauralPanner on NativeAudioEngineFfi {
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
}
