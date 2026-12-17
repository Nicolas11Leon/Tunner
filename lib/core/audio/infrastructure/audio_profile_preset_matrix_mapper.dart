import '../domain/audio_device_matrix_entity.dart';
import '../domain/audio_profile_preset_entity.dart';

/// Pure mapping of the matrix fields controlled by an audio profile preset.
class AudioProfilePresetMatrixMapper {
  const AudioProfilePresetMatrixMapper._();

  static AudioDeviceMatrixEntity apply(
    AudioDeviceMatrixEntity matrix,
    AudioProfilePresetEntity preset,
  ) => matrix.copyWith(
    gainRamp: matrix.gainRamp.select(preset.id),
    sampleRate: preset.sampleRate,
    bufferSize: preset.bufferSize,
    masterGain: preset.masterGain,
    isMuted: preset.isMuted,
    isDimmed: preset.isDimmed,
    isMono: preset.isMono,
    channelRoutings: preset.channelRoutings,
    eqLowDb: preset.eqLowDb,
    eqMidDb: preset.eqMidDb,
    eqHighDb: preset.eqHighDb,
    isEqBypassed: preset.isEqBypassed,
    compThresholdDb: preset.compThresholdDb,
    compRatio: preset.compRatio,
    isCompBypassed: preset.isCompBypassed,
    masterLimiterEnabled: preset.masterLimiterEnabled,
    masterLimiterThresholdDb: preset.masterLimiterThresholdDb,
    masterLimiterReleaseMs: preset.masterLimiterReleaseMs,
    masterLimiterMultibandEnabled: preset.masterLimiterMultibandEnabled,
    binauralPannerEnabled: preset.binauralPannerEnabled,
    binauralPannerAzimuthDegrees: preset.binauralPannerAzimuthDegrees,
  );
}
