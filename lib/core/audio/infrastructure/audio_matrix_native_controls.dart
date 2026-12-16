import '../domain/audio_device_matrix_entity.dart';
import '../domain/studio_master_audio_mixer.dart';

/// Immutable, pure projection of matrix state consumed by native controls.
class AudioMatrixNativeControls {
  const AudioMatrixNativeControls({
    required this.masterGainDb,
    required this.isMuted,
    required this.eqLowLinear,
    required this.eqMidLinear,
    required this.eqHighLinear,
    required this.isEqBypassed,
    required this.compThresholdDb,
    required this.compRatio,
    required this.isCompBypassed,
    required this.isMono,
  });

  factory AudioMatrixNativeControls.fromMatrix(AudioDeviceMatrixEntity matrix) {
    return AudioMatrixNativeControls(
      masterGainDb: StudioMasterAudioMixer.dbFromLinearGain(
        matrix.effectiveMasterGain,
      ),
      isMuted: matrix.isMuted,
      eqLowLinear: StudioMasterAudioMixer.linearGainFromDb(matrix.eqLowDb),
      eqMidLinear: StudioMasterAudioMixer.linearGainFromDb(matrix.eqMidDb),
      eqHighLinear: StudioMasterAudioMixer.linearGainFromDb(matrix.eqHighDb),
      isEqBypassed: matrix.isEqBypassed,
      compThresholdDb: matrix.compThresholdDb,
      compRatio: matrix.compRatio,
      isCompBypassed: matrix.isCompBypassed,
      isMono: matrix.isMono,
    );
  }

  final double masterGainDb;
  final bool isMuted;
  final double eqLowLinear;
  final double eqMidLinear;
  final double eqHighLinear;
  final bool isEqBypassed;
  final double compThresholdDb;
  final double compRatio;
  final bool isCompBypassed;
  final bool isMono;
}
