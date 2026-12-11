import '../domain/audio_device_matrix_entity.dart';
import '../domain/studio_master_biquad_filter.dart';
import '../domain/studio_master_dynamics_processor.dart';

/// Builds a complete master DSP chain from immutable matrix configuration.
class StudioMasterDspChain {
  const StudioMasterDspChain({
    required this.low,
    required this.mid,
    required this.high,
    required this.dynamics,
  });

  final StudioMasterBiquadFilter low;
  final StudioMasterBiquadFilter mid;
  final StudioMasterBiquadFilter high;
  final StudioMasterDynamicsProcessor dynamics;
}

class StudioMasterDspChainFactory {
  const StudioMasterDspChainFactory._();

  static StudioMasterDspChain create(AudioDeviceMatrixEntity matrix) {
    return StudioMasterDspChain(
      low: StudioMasterBiquadFilter.lowShelf(
        frequency: 100.0,
        gainDb: matrix.eqLowDb,
        sampleRate: matrix.sampleRate,
      ),
      mid: StudioMasterBiquadFilter.peaking(
        frequency: 1000.0,
        gainDb: matrix.eqMidDb,
        q: 1.0,
        sampleRate: matrix.sampleRate,
      ),
      high: StudioMasterBiquadFilter.highShelf(
        frequency: 8000.0,
        gainDb: matrix.eqHighDb,
        sampleRate: matrix.sampleRate,
      ),
      dynamics: StudioMasterDynamicsProcessor(
        thresholdDb: matrix.compThresholdDb,
        ratio: matrix.compRatio,
        sampleRate: matrix.sampleRate,
      ),
    );
  }
}
