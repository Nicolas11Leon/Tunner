import '../domain/audio_device_matrix_entity.dart';

/// Pure routing-to-volume projection; the caller performs engine I/O.
class AudioMatrixChannelGainPlan {
  const AudioMatrixChannelGainPlan._();

  static Map<String, double> fromMatrix(AudioDeviceMatrixEntity matrix) {
    final effectiveGain = matrix.effectiveMasterGain;
    return {
      for (final entry in matrix.channelRoutings.entries)
        entry.key: switch (entry.value) {
          'mute' => 0.0,
          'cue' => 0.85,
          _ => (1.0 * effectiveGain).clamp(0.0, 1.0),
        },
    };
  }
}
