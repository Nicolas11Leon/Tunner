import 'dart:math' as math;
import 'dart:typed_data';

/// Physical stereo matrix: cue on the left, master on the right.
abstract final class DjSplitCueMatrix {
  static Float32List encode({
    required Float32List masterMono,
    required Float32List cueMono,
  }) {
    final frames = math.max(masterMono.length, cueMono.length);
    final output = Float32List(frames * 2);
    for (var i = 0; i < frames; i++) {
      final cue = i < cueMono.length ? cueMono[i] : 0.0;
      final master = i < masterMono.length ? masterMono[i] : 0.0;
      output[2 * i] = cue.isFinite ? cue.clamp(-1.0, 1.0) : 0.0;
      output[2 * i + 1] = master.isFinite ? master.clamp(-1.0, 1.0) : 0.0;
    }
    return output;
  }
}
