import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';

/// Genre-aware tonal profile calibration for Camelot key estimation.
enum CamelotDetectionProfile {
  /// Balanced blend of Krumhansl-Kessler, Temperley (CBMS), and EDM/pop profiles.
  balanced,

  /// Electronic / club profile: emphasizes sub-bass root energy (octaves 1..2)
  /// and natural-minor (Aeolian) b7 progressions common in EDM, house, and techno.
  electronic,

  /// Acoustic / classical / live profile: emphasizes Krumhansl-Kessler and
  /// Temperley profiles with stronger harmonic-overtone compensation across
  /// mid/upper registers (octaves 2..5).
  acoustic,
}

/// Detailed Camelot key estimation result including confidence and tuning metadata.
class CamelotKeyEstimation<T> {
  final T key;
  final double confidence;
  final double correlation;
  final double runnerUpMargin;
  final double estimatedTuningCents;
  final CamelotDetectionProfile profile;
  final List<double> chromagram;

  const CamelotKeyEstimation({
    required this.key,
    required this.confidence,
    required this.correlation,
    required this.runnerUpMargin,
    required this.estimatedTuningCents,
    required this.profile,
    required this.chromagram,
  });
}

/// Pure Dart tonal profiler and calibrated chromagram extractor for Camelot
/// key detection across electronic and acoustic audio signals.
class DjCamelotTonalProfiler {
  const DjCamelotTonalProfiler._();

  // Silence floor: -80 dBFS (1e-4 linear RMS), matching 16-bit noise floor.
  static const double silenceRmsThreshold = 1e-4;

  // Candidate global tuning offsets around A440 in cents.
  // Covers A432 (-31.8c), slight flat/sharp acoustic drift, and A448 (+31.2c).
  static const List<double> _tuningCandidateCents = [
    0.0,
    -32.0,
    -16.0,
    16.0,
    32.0,
  ];

  // Krumhansl-Kessler (1990) probe-tone pitch-class profiles (normalized to sum=1).
  static const List<double> _krumhanslMajor = [
    6.35,
    2.23,
    3.48,
    2.33,
    4.38,
    4.09,
    2.52,
    5.19,
    2.39,
    3.66,
    2.29,
    2.88,
  ];
  static const List<double> _krumhanslMinor = [
    6.33,
    2.68,
    3.52,
    5.38,
    2.60,
    3.53,
    2.54,
    4.75,
    3.98,
    2.69,
    3.34,
    3.17,
  ];

  // Temperley (1999 / CBMS) corpus-derived pitch-class profiles.
  static const List<double> _temperleyMajor = [
    5.0,
    2.0,
    3.5,
    2.0,
    4.5,
    4.0,
    2.0,
    4.5,
    2.0,
    3.5,
    1.5,
    4.0,
  ];
  static const List<double> _temperleyMinor = [
    5.0,
    2.0,
    3.5,
    4.5,
    2.0,
    4.0,
    2.0,
    4.5,
    3.5,
    2.0,
    1.5,
    4.0,
  ];

  // EDM / Pop profile: emphasizes tonic, fifth, diatonic triads, and Aeolian b7
  // in minor keys (characteristic of house, techno, trance, and modern pop).
  static const List<double> _edmMajor = [
    6.50,
    1.20,
    3.40,
    1.40,
    4.80,
    3.90,
    1.50,
    5.40,
    1.40,
    3.80,
    1.80,
    3.20,
  ];
  static const List<double> _edmMinor = [
    6.50,
    1.30,
    3.30,
    5.10,
    1.50,
    3.80,
    1.40,
    5.20,
    4.10,
    1.80,
    4.30,
    2.20,
  ];

  // Pre-normalized blended profiles for each detection mode.
  static final List<double> _balancedMajor = _blendProfiles(
    [_krumhanslMajor, _temperleyMajor, _edmMajor],
    const [0.35, 0.30, 0.35],
  );
  static final List<double> _balancedMinor = _blendProfiles(
    [_krumhanslMinor, _temperleyMinor, _edmMinor],
    const [0.35, 0.30, 0.35],
  );

  static final List<double> _electronicMajor = _blendProfiles(
    [_krumhanslMajor, _temperleyMajor, _edmMajor],
    const [0.20, 0.25, 0.55],
  );
  static final List<double> _electronicMinor = _blendProfiles(
    [_krumhanslMinor, _temperleyMinor, _edmMinor],
    const [0.20, 0.25, 0.55],
  );

  static final List<double> _acousticMajor = _blendProfiles(
    [_krumhanslMajor, _temperleyMajor],
    const [0.50, 0.50],
  );
  static final List<double> _acousticMinor = _blendProfiles(
    [_krumhanslMinor, _temperleyMinor],
    const [0.50, 0.50],
  );

  /// Returns the calibrated 12-bin tonal profile for [profile] and [isMinor].
  static List<double> tonalProfileFor(
    CamelotDetectionProfile profile, {
    required bool isMinor,
  }) {
    switch (profile) {
      case CamelotDetectionProfile.balanced:
        return isMinor ? _balancedMinor : _balancedMajor;
      case CamelotDetectionProfile.electronic:
        return isMinor ? _electronicMinor : _electronicMajor;
      case CamelotDetectionProfile.acoustic:
        return isMinor ? _acousticMinor : _acousticMajor;
    }
  }

  /// Extracts a calibrated 12-bin chromagram, bass-root chromagram, and
  /// estimated A4 tuning deviation (in cents) from [samples].
  /// Returns `null` if [samples] is empty, invalid, or below [silenceRmsThreshold].
  static ({List<double> chroma, List<double> bassChroma, double tuningCents})?
  extractCalibratedChromagram(
    Float32List samples, {
    required int sampleRate,
    CamelotDetectionProfile profile = CamelotDetectionProfile.balanced,
  }) {
    if (samples.isEmpty || sampleRate <= 0) {
      return null;
    }

    final double globalRms = _computeRms(samples, 0, samples.length);
    if (globalRms < silenceRmsThreshold) {
      return null;
    }

    // 1-second analysis window provides ~1 Hz frequency resolution.
    final int windowLength = math.min(samples.length, sampleRate);
    final List<int> activeOffsets = _selectActiveWindows(
      samples,
      sampleRate: sampleRate,
      windowLength: windowLength,
    );
    if (activeOffsets.isEmpty) {
      return null;
    }

    final Float64List hannWindow = _buildHannWindow(windowLength);

    // Estimate global tuning deviation around A440 on the loudest active window.
    final int tuningWindowOffset = _pickLoudestWindow(
      samples,
      activeOffsets,
      windowLength,
    );
    final double tuningCents = _estimateTuningOffsetCents(
      samples,
      startOffset: tuningWindowOffset,
      windowLength: windowLength,
      sampleRate: sampleRate,
      hannWindow: hannWindow,
    );
    final double tunedA4Hz =
        PitchConverter.standardA4Hz * math.pow(2.0, tuningCents / 1200.0);

    final List<double> octaveWeights = _octaveWeightsFor(profile);
    final rawChroma = List<double>.filled(12, 0.0);
    final rawBassChroma = List<double>.filled(12, 0.0);
    double maxRawChroma = 0.0;

    // Aggregate pitch-class energy across octaves 1..5 (MIDI 24..83).
    for (int pitchClass = 0; pitchClass < 12; pitchClass++) {
      double classEnergy = 0.0;
      double bassEnergy = 0.0;

      for (final startOffset in activeOffsets) {
        for (int octave = 1; octave <= 5; octave++) {
          final int midiNote = (octave + 1) * 12 + pitchClass;
          final double freq = PitchConverter.midiToFrequency(
            midiNote,
            a4: tunedA4Hz,
          );
          // Guard against aliasing near Nyquist.
          if (freq <= 0.0 || freq >= sampleRate * 0.45) {
            continue;
          }

          final double magSq = _hannGoertzelMagnitudeSquared(
            samples,
            startOffset: startOffset,
            length: windowLength,
            targetFreq: freq,
            sampleRate: sampleRate,
            hannWindow: hannWindow,
          );
          final double weight = octaveWeights[octave - 1];
          classEnergy += magSq * weight;
          if (octave <= 2) {
            // Keep bass-root energy uniform across octaves 1..2 to avoid
            // pitch-class bias at the MIDI 35/36 octave boundary.
            bassEnergy += magSq;
          }
        }
      }

      final double amp = math.sqrt(classEnergy / activeOffsets.length);
      rawChroma[pitchClass] = amp;
      rawBassChroma[pitchClass] = math.sqrt(bassEnergy / activeOffsets.length);
      if (amp > maxRawChroma) {
        maxRawChroma = amp;
      }
    }

    if (maxRawChroma <= 1e-6) {
      return null;
    }

    // Harmonic overtone deconvolution: gently attenuate 3rd harmonic (+7 semitones)
    // and 5th harmonic (+4 semitones) bleed only when the candidate fundamental
    // is stronger than the target pitch class.
    final double fifthBleed;
    final double thirdBleed;
    switch (profile) {
      case CamelotDetectionProfile.electronic:
        fifthBleed = 0.08;
        thirdBleed = 0.03;
        break;
      case CamelotDetectionProfile.balanced:
        fifthBleed = 0.10;
        thirdBleed = 0.04;
        break;
      case CamelotDetectionProfile.acoustic:
        fifthBleed = 0.14;
        thirdBleed = 0.06;
        break;
    }

    final deconvolved = List<double>.filled(12, 0.0);
    double maxDeconvolved = 0.0;
    for (int p = 0; p < 12; p++) {
      final double fifthSource = rawChroma[(p + 5) % 12];
      final double thirdSource = rawChroma[(p + 8) % 12];
      final double bleed =
          (fifthSource > rawChroma[p] ? fifthBleed * fifthSource : 0.0) +
          (thirdSource > rawChroma[p] ? thirdBleed * thirdSource : 0.0);
      final double cleaned = math.max(0.0, rawChroma[p] - bleed);
      deconvolved[p] = cleaned;
      if (cleaned > maxDeconvolved) {
        maxDeconvolved = cleaned;
      }
    }

    if (maxDeconvolved <= 1e-6) {
      return null;
    }

    // Log-compression: ln(1 + gamma * norm) compresses dynamic range so
    // non-tonic chord tones remain salient alongside loud bass/root notes.
    const double logGamma = 8.0;
    final compressedChroma = List<double>.filled(12, 0.0);
    for (int p = 0; p < 12; p++) {
      compressedChroma[p] = math.log(
        1.0 + logGamma * (deconvolved[p] / maxDeconvolved),
      );
    }

    double maxBass = 0.0;
    for (int p = 0; p < 12; p++) {
      if (rawBassChroma[p] > maxBass) {
        maxBass = rawBassChroma[p];
      }
    }
    final normalizedBass = List<double>.filled(12, 0.0);
    if (maxBass > 1e-6) {
      for (int p = 0; p < 12; p++) {
        normalizedBass[p] = rawBassChroma[p] / maxBass;
      }
    }

    return (
      chroma: compressedChroma,
      bassChroma: normalizedBass,
      tuningCents: tuningCents,
    );
  }

  /// Pearson correlation between [chroma] rotated by [rootOffset] and [profile].
  static double pearsonCorrelation(
    List<double> chroma,
    List<double> profile,
    int rootOffset,
  ) {
    double sumX = 0.0;
    double sumY = 0.0;
    for (int i = 0; i < 12; i++) {
      sumX += chroma[(rootOffset + i) % 12];
      sumY += profile[i];
    }
    final double meanX = sumX / 12.0;
    final double meanY = sumY / 12.0;

    double num = 0.0;
    double denX = 0.0;
    double denY = 0.0;
    for (int i = 0; i < 12; i++) {
      final double dx = chroma[(rootOffset + i) % 12] - meanX;
      final double dy = profile[i] - meanY;
      num += dx * dy;
      denX += dx * dx;
      denY += dy * dy;
    }

    final double den = math.sqrt(denX * denY);
    return den > 1e-9 ? (num / den) : 0.0;
  }

  static List<double> _octaveWeightsFor(CamelotDetectionProfile profile) {
    switch (profile) {
      case CamelotDetectionProfile.electronic:
        // Octaves 1..5: smooth bass-to-mid weighting without a cliff at MIDI 36.
        return const [0.75, 1.05, 1.10, 1.00, 0.75];
      case CamelotDetectionProfile.acoustic:
        // Octaves 1..5: mid/upper acoustic register emphasis.
        return const [0.40, 0.90, 1.15, 1.15, 0.85];
      case CamelotDetectionProfile.balanced:
        return const [0.70, 1.00, 1.15, 1.05, 0.75];
    }
  }

  static List<int> _selectActiveWindows(
    Float32List samples, {
    required int sampleRate,
    required int windowLength,
  }) {
    if (samples.length <= sampleRate * 2) {
      return const [0];
    }

    final int maxStart = samples.length - windowLength;
    final List<double> positions = samples.length <= sampleRate * 4
        ? const [0.05, 0.35, 0.65, 0.95]
        : const [0.05, 0.275, 0.50, 0.725, 0.95];

    final candidates = positions
        .map((ratio) => (maxStart * ratio).round().clamp(0, maxStart))
        .toList(growable: false);

    final rmsValues = <double>[];
    double maxRms = 0.0;
    for (final offset in candidates) {
      final r = _computeRms(samples, offset, windowLength);
      rmsValues.add(r);
      if (r > maxRms) maxRms = r;
    }

    if (maxRms < silenceRmsThreshold) {
      return const <int>[];
    }

    // Keep windows with meaningful signal (>= 10% of peak window RMS).
    final active = <int>[];
    for (int i = 0; i < candidates.length; i++) {
      if (rmsValues[i] >= silenceRmsThreshold &&
          rmsValues[i] >= maxRms * 0.10) {
        active.add(candidates[i]);
      }
    }
    return active.isEmpty ? candidates : active;
  }

  static int _pickLoudestWindow(
    Float32List samples,
    List<int> offsets,
    int windowLength,
  ) {
    int bestOffset = offsets.first;
    double bestRms = -1.0;
    for (final offset in offsets) {
      final rms = _computeRms(samples, offset, windowLength);
      if (rms > bestRms) {
        bestRms = rms;
        bestOffset = offset;
      }
    }
    return bestOffset;
  }

  static double _estimateTuningOffsetCents(
    Float32List samples, {
    required int startOffset,
    required int windowLength,
    required int sampleRate,
    required Float64List hannWindow,
  }) {
    // Use up to 16384 samples (~0.37s at 44.1kHz) for fast tuning scanning.
    final int scanLen = math.min(windowLength, 16384);
    final Float64List scanHann = scanLen == windowLength
        ? hannWindow
        : _buildHannWindow(scanLen);

    double bestCents = 0.0;
    double bestEnergy = -1.0;

    for (final cents in _tuningCandidateCents) {
      final double a4Hz =
          PitchConverter.standardA4Hz * math.pow(2.0, cents / 1200.0);
      double totalEnergy = 0.0;

      for (int pitchClass = 0; pitchClass < 12; pitchClass++) {
        for (int octave = 3; octave <= 4; octave++) {
          final int midiNote = (octave + 1) * 12 + pitchClass;
          final double freq = PitchConverter.midiToFrequency(
            midiNote,
            a4: a4Hz,
          );
          if (freq <= 0.0 || freq >= sampleRate * 0.45) continue;
          totalEnergy += _hannGoertzelMagnitudeSquared(
            samples,
            startOffset: startOffset,
            length: scanLen,
            targetFreq: freq,
            sampleRate: sampleRate,
            hannWindow: scanHann,
          );
        }
      }

      // Require a 0.5% energy advantage to deviate from standard A440.
      if (bestEnergy < 0.0 ||
          (cents != 0.0 && totalEnergy > bestEnergy * 1.005)) {
        bestEnergy = totalEnergy;
        bestCents = cents;
      }
    }

    return bestCents;
  }

  static Float64List _buildHannWindow(int length) {
    final w = Float64List(length);
    if (length <= 1) {
      if (length == 1) w[0] = 1.0;
      return w;
    }
    final double factor = (2.0 * math.pi) / (length - 1);
    for (int i = 0; i < length; i++) {
      w[i] = 0.5 * (1.0 - math.cos(factor * i));
    }
    return w;
  }

  /// Generalized Hann-windowed Goertzel using exact fractional angular frequency
  /// `omega = 2 * pi * targetFreq / sampleRate` (zero integer-bin rounding error).
  static double _hannGoertzelMagnitudeSquared(
    Float32List samples, {
    required int startOffset,
    required int length,
    required double targetFreq,
    required int sampleRate,
    required Float64List hannWindow,
  }) {
    final double omega = (2.0 * math.pi * targetFreq) / sampleRate;
    final double coeff = 2.0 * math.cos(omega);

    double q1 = 0.0;
    double q2 = 0.0;
    for (int i = 0; i < length; i++) {
      final double windowed = samples[startOffset + i] * hannWindow[i];
      final double q0 = coeff * q1 - q2 + windowed;
      q2 = q1;
      q1 = q0;
    }

    return (q1 * q1) + (q2 * q2) - (q1 * q2 * coeff);
  }

  static double _computeRms(Float32List samples, int startOffset, int length) {
    if (length <= 0) return 0.0;
    double sumSq = 0.0;
    final int end = startOffset + length;
    for (int i = startOffset; i < end; i++) {
      final double s = samples[i];
      sumSq += s * s;
    }
    return math.sqrt(sumSq / length);
  }

  static List<double> _blendProfiles(
    List<List<double>> profiles,
    List<double> weights,
  ) {
    final blended = List<double>.filled(12, 0.0);
    for (int pIdx = 0; pIdx < profiles.length; pIdx++) {
      final profile = profiles[pIdx];
      final weight = weights[pIdx];
      double sum = 0.0;
      for (final v in profile) {
        sum += v;
      }
      final invSum = sum > 0.0 ? 1.0 / sum : 1.0;
      for (int i = 0; i < 12; i++) {
        blended[i] += weight * (profile[i] * invSum);
      }
    }
    return List<double>.unmodifiable(blended);
  }
}
