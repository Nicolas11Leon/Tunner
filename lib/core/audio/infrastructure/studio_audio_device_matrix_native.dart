import '../domain/audio_device_matrix_entity.dart';
import '../domain/i_native_audio_engine_port.dart';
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
}
