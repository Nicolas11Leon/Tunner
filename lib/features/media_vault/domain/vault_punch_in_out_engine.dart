import 'dart:math' as math;
import 'dart:typed_data';

/// Non-destructive automatic Punch-In / Punch-Out splicer with equal-power
/// cosine crossfades at markers A and B.
class VaultPunchInOutEngine {
  const VaultPunchInOutEngine({this.crossfadeSamples = 256});

  final int crossfadeSamples;

  Float64List applyPunch({
    required Float64List original,
    required Float64List punchTake,
    required int markerA,
    required int markerB,
  }) {
    final len = original.length;
    final a = markerA.clamp(0, len);
    final b = markerB.clamp(a, len);
    final out = Float64List.fromList(original);
    final fade = math.min(crossfadeSamples, math.max(0, (b - a) ~/ 2));

    for (var i = a; i < b; i++) {
      final takeIdx = i - a;
      final takeSample = takeIdx < punchTake.length ? punchTake[takeIdx] : 0.0;
      double mix = 1.0;
      if (fade > 0 && i - a < fade) {
        final t = (i - a) / fade;
        mix = 0.5 - 0.5 * math.cos(math.pi * t);
      } else if (fade > 0 && b - i <= fade) {
        final t = (b - i) / fade;
        mix = 0.5 - 0.5 * math.cos(math.pi * t);
      }
      out[i] = original[i] * (1.0 - mix) + takeSample * mix;
    }
    return out;
  }
}
