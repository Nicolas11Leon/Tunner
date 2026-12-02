import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// Pure Dart algorithmic engine for estimating musical tempo (BPM) from raw PCM audio buffers.
///
/// Employs an Onset Energy Flux function coupled with temporal autocorrelation within the
/// canonical club and classical dance range [60.0, 180.0] BPM.
class BpmBeatTrackerEngine {
  final int sampleRate;
  final int windowSize;
  final int hopSize;

  const BpmBeatTrackerEngine({
    this.sampleRate = 44100,
    this.windowSize = 512,
    this.hopSize = 128,
  });

  /// Convenience static estimation method.
  static double estimateBpm({
    required Float32List samples,
    int sampleRate = 44100,
  }) {
    return BpmBeatTrackerEngine(sampleRate: sampleRate).estimate(samples);
  }

  /// Truthful static estimation method returning `null` when tempo cannot be
  /// reliably determined (buffer too short, silence, or no transients).
  static double? estimateBpmOrNull({
    required Float32List samples,
    int sampleRate = 44100,
  }) {
    return BpmBeatTrackerEngine(sampleRate: sampleRate).estimateOrNull(samples);
  }

  /// Estimates BPM off the UI thread using [Isolate.run].
  static Future<double> estimateBpmAsync({
    required Float32List samples,
    int sampleRate = 44100,
  }) {
    return Isolate.run(
      () => estimateBpm(samples: samples, sampleRate: sampleRate),
    );
  }

  /// Estimates the dominant tempo (BPM) from the supplied mono or single-channel audio buffer.
  ///
  /// Returns a value clamped within [60.0, 180.0] BPM. If the buffer is unvoiced or
  /// contains insufficient temporal energy, returns fallback tempo 120.0 BPM.
  double estimate(Float32List buffer) => estimateOrNull(buffer) ?? 120.0;

  /// Estimates the dominant tempo (BPM) or returns `null` when the buffer is
  /// silent, shorter than 1 second, or lacks perceptible rhythmic transients.
  double? estimateOrNull(Float32List buffer) {
    if (sampleRate <= 0 || buffer.length < sampleRate) {
      // Less than 1 second of audio: insufficient for reliable beat estimation
      return null;
    }

    // 1. Compute Windowed Energy Envelope
    final numFrames = (buffer.length - windowSize) ~/ hopSize;
    if (numFrames < 4) return null;

    final energy = Float64List(numFrames);
    for (int m = 0; m < numFrames; m++) {
      final offset = m * hopSize;
      double sumSquares = 0.0;
      for (int k = 0; k < windowSize; k++) {
        final val = buffer[offset + k];
        sumSquares += val * val;
      }
      energy[m] = math.sqrt(sumSquares / windowSize);
    }

    // 2. Compute Onset Detection Curve (Half-Wave Rectified First Difference)
    final onsets = Float64List(numFrames);
    double maxOnset = 0.0;
    for (int m = 1; m < numFrames; m++) {
      final diff = energy[m] - energy[m - 1];
      final onsetVal = diff > 0.0 ? diff : 0.0;
      onsets[m] = onsetVal;
      if (onsetVal > maxOnset) maxOnset = onsetVal;
    }

    if (maxOnset < 0.001) {
      // Signal contains no perceptible transients (near-silence or continuous sine)
      return null;
    }

    // 3. Autocorrelation over the plausible tempo range [60, 180] BPM with unbiased normalization by (N - lag)
    final frameRate = sampleRate / hopSize; // frames per second
    final minLag = (frameRate * 60.0 / 180.0).round(); // ~180 BPM
    final maxLag = (frameRate * 60.0 / 60.0).round(); // ~60 BPM

    if (maxLag >= numFrames || minLag <= 0) {
      return null;
    }

    final corr = Float64List(maxLag + 1);
    for (int lag = minLag; lag <= maxLag; lag++) {
      double sum = 0.0;
      final limit = numFrames - lag;
      if (limit <= 0) continue;
      for (int m = 0; m < limit; m++) {
        sum += onsets[m] * onsets[m + lag];
      }
      corr[lag] = sum / limit;
    }

    // Apply musical tempo prior centered at 120 BPM and octave correction
    double bestScore = -1.0;
    int bestLag = (frameRate * 60.0 / 120.0).round();

    for (int lag = minLag; lag <= maxLag; lag++) {
      final bpm = (frameRate * 60.0) / lag;
      if (bpm < 60.0 || bpm > 180.0) continue;

      // Gaussian tempo prior centered at 120 BPM
      final prior = math.exp(-math.pow(bpm - 120.0, 2) / (2.0 * 35.0 * 35.0));

      // Octave error protection: penalize half-tempo subharmonics
      double octaveBonus = 1.0;
      final fastLag = lag ~/ 2;
      if (fastLag >= minLag && corr[fastLag] > corr[lag] * 0.6) {
        octaveBonus = 0.4;
      }

      final score = corr[lag] * prior * octaveBonus;
      if (score > bestScore) {
        bestScore = score;
        bestLag = lag;
      }
    }

    if (bestLag <= 0 || bestScore <= 0.0) return null;

    // 4. Parabolic interpolation around bestLag for sub-sample precision
    double exactLag = bestLag.toDouble();
    if (bestLag > minLag && bestLag < maxLag) {
      final y1 = corr[bestLag - 1];
      final y2 = corr[bestLag];
      final y3 = corr[bestLag + 1];
      final denom = (y1 - 2.0 * y2 + y3);
      if (denom != 0.0) {
        final delta = 0.5 * (y1 - y3) / denom;
        if (delta.abs() <= 1.0) {
          exactLag = bestLag + delta;
        }
      }
    }

    if (exactLag <= 0.0) return null;

    final estimatedBpm = (frameRate * 60.0) / exactLag;
    return estimatedBpm.clamp(60.0, 180.0);
  }
}
