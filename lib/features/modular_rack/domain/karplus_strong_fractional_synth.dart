import 'dart:math' as math;
import 'dart:typed_data';

/// Karplus-Strong plucked-string physical synthesizer with first-order
/// allpass fractional-delay tuning for accurate high-register intonation
/// (guitar & harp).
///
/// Allpass phase compensation:
/// Given exact delay `D = sampleRate / freq - 0.5` (0.5 accounts for the
/// two-point averaging lowpass loop filter), let `N = floor(D)` and
/// `frac = D - N`. The first-order Thiran allpass coefficient is
/// `a = (1 - frac) / (1 + frac)`, yielding sub-cent pitch accuracy even above
/// 1 kHz.
class KarplusStrongFractionalSynth {
  KarplusStrongFractionalSynth({
    this.sampleRate = 48000.0,
    this.damping = 0.996,
    this.brightness = 0.5,
  });

  final double sampleRate;
  final double damping;
  final double brightness;

  Float64List renderPluck({
    required double frequencyHz,
    required int numSamples,
    int seed = 1337,
  }) {
    final safeFreq = frequencyHz.clamp(27.5, 4186.0);
    // Subtract 0.5 samples for the symmetric 2-point averaging filter delay.
    final exactDelay = (sampleRate / safeFreq) - 0.5;
    final integerDelay = math.max(2, exactDelay.floor());
    final frac = (exactDelay - integerDelay).clamp(0.0, 0.9999);
    final allpassCoeff = (1.0 - frac) / (1.0 + frac);

    final ring = Float64List(integerDelay);
    final rng = math.Random(seed);
    // Band-limited noise burst excitation shaped by brightness.
    var prevNoise = 0.0;
    for (var i = 0; i < integerDelay; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      prevNoise = prevNoise * (1.0 - brightness) + white * brightness;
      ring[i] = prevNoise;
    }

    final output = Float64List(numSamples);
    var idx = 0;
    var prevSample = 0.0;
    var allpassInPrev = 0.0;
    var allpassOutPrev = 0.0;

    for (var n = 0; n < numSamples; n++) {
      final current = ring[idx];
      output[n] = current;

      // Two-point lowpass loop filter.
      final filtered = 0.5 * (current + prevSample) * damping;
      prevSample = current;

      // First-order allpass fractional-delay interpolation.
      final allpassOut =
          allpassCoeff * (filtered - allpassOutPrev) + allpassInPrev;
      allpassInPrev = filtered;
      allpassOutPrev = allpassOut;

      ring[idx] = allpassOut;
      idx = (idx + 1) % integerDelay;
    }
    return output;
  }
}
