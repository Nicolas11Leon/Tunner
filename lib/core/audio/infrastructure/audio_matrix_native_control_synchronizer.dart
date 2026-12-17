import '../domain/audio_device_matrix_entity.dart';
import '../domain/i_native_audio_engine_port.dart';
import 'audio_matrix_native_controls.dart';

/// Applies a pure matrix projection to the native control port synchronously.
/// These methods are configuration paths and are never called per audio sample.
class AudioMatrixNativeControlSynchronizer {
  const AudioMatrixNativeControlSynchronizer._();

  static void syncMasterState(
    INativeAudioEnginePort? native,
    AudioDeviceMatrixEntity matrix,
  ) {
    if (native == null || !native.isNativeAvailable) return;
    final controls = AudioMatrixNativeControls.fromMatrix(matrix);
    native.setMasterGainDb(controls.masterGainDb);
    native.setMasterMute(controls.isMuted);
  }

  static void syncMasterDsp(
    INativeAudioEnginePort? native,
    AudioDeviceMatrixEntity matrix,
  ) {
    if (native == null || !native.isNativeAvailable) return;
    final controls = AudioMatrixNativeControls.fromMatrix(matrix);
    native.setMasterEqBand(0, gainLinear: controls.eqLowLinear);
    native.setMasterEqBand(1, gainLinear: controls.eqMidLinear);
    native.setMasterEqBand(2, gainLinear: controls.eqHighLinear);
    native.setMasterEqBypass(controls.isEqBypassed);
    native.setMasterCompThreshold(controls.compThresholdDb);
    native.setMasterCompRatio(controls.compRatio);
    native.setMasterCompBypass(controls.isCompBypassed);
    native.setMasterMono(controls.isMono);
    native.setMasterLimiter(
      enabled: controls.masterLimiterEnabled,
      thresholdDb: controls.masterLimiterThresholdDb,
      releaseMs: controls.masterLimiterReleaseMs,
    );
    native.setMasterLimiterMultiband(controls.masterLimiterMultibandEnabled);
    _syncPracticeBinauralPanner(native, matrix);
  }

  static void _syncPracticeBinauralPanner(
    INativeAudioEnginePort native,
    AudioDeviceMatrixEntity matrix,
  ) {
    for (final channelId in const ['instrument_note', 'practice_take']) {
      native.setChannelBinauralPanner(
        channelId,
        enabled: matrix.binauralPannerEnabled,
        azimuthDegrees: matrix.binauralPannerAzimuthDegrees,
      );
    }
  }

  static void reconfigure(
    INativeAudioEnginePort? native,
    AudioDeviceMatrixEntity matrix,
  ) {
    native?.reconfigure(
      sampleRate: matrix.sampleRate,
      blockSize: matrix.bufferSize,
    );
  }
}
