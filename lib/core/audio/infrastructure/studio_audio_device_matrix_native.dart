import 'dart:math' as math;
import 'dart:typed_data';
import '../domain/audio_device_matrix_entity.dart';
import '../domain/i_native_audio_engine_port.dart';
import '../domain/studio_master_audio_mixer.dart';
import 'audio_matrix_native_control_synchronizer.dart';
import 'studio_master_dsp_chain_factory.dart';

/// Adapta las operaciones nativas de la matriz sin usar directivas `part`.
class StudioAudioMatrixNativeIntegration {
  const StudioAudioMatrixNativeIntegration._();

  static StudioMasterDspChain createDspChain(AudioDeviceMatrixEntity matrix) =>
      StudioMasterDspChainFactory.create(matrix);

  static void syncMasterDsp(
    INativeAudioEnginePort? engine,
    AudioDeviceMatrixEntity matrix,
  ) => AudioMatrixNativeControlSynchronizer.syncMasterDsp(engine, matrix);

  static void reconfigure(
    INativeAudioEnginePort? engine,
    AudioDeviceMatrixEntity matrix,
  ) => AudioMatrixNativeControlSynchronizer.reconfigure(engine, matrix);

  static StudioStereoLevelMeterData computeStereoMeterData({
    required Float32List left,
    required Float32List right,
    required int length,
    required double gainReductionDb,
  }) {
    double sumSqL = 0.0, sumSqR = 0.0, peakL = 0.0, peakR = 0.0;
    for (int i = 0; i < length; i++) {
      final absL = left[i].abs();
      final absR = right[i].abs();
      sumSqL += absL * absL;
      sumSqR += absR * absR;
      if (absL > peakL) peakL = absL;
      if (absR > peakR) peakR = absR;
    }
    final rmsL = length > 0 ? math.sqrt(sumSqL / length) : 0.0;
    final rmsR = length > 0 ? math.sqrt(sumSqR / length) : 0.0;
    final peakDbL = StudioMasterAudioMixer.dbFromLinearGain(peakL);
    final peakDbR = StudioMasterAudioMixer.dbFromLinearGain(peakR);
    return StudioStereoLevelMeterData(
      leftRms: rmsL,
      rightRms: rmsR,
      leftPeakDb: peakDbL,
      rightPeakDb: peakDbR,
      isClipping:
          peakDbL >= StudioMasterAudioMixer.clippingThresholdDb ||
          peakDbR >= StudioMasterAudioMixer.clippingThresholdDb,
      gainReductionDb: gainReductionDb,
    );
  }
}
