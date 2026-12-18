import 'dart:typed_data';
import 'dj_camelot_tonal_profiler.dart';

export 'dj_camelot_tonal_profiler.dart'
    show CamelotDetectionProfile, CamelotKeyEstimation;

/// Harmonic compatibility classification on the Camelot Wheel.
enum CamelotCompatibility {
  perfectUnison,
  harmonicStep,
  relativeSwitch,
  energyBoost,
  harmonicClash,
}

extension CamelotCompatibilityExtension on CamelotCompatibility {
  String get label {
    switch (this) {
      case CamelotCompatibility.perfectUnison:
        return 'PERFECT MATCH';
      case CamelotCompatibility.harmonicStep:
        return 'HARMONIC STEP';
      case CamelotCompatibility.relativeSwitch:
        return 'RELATIVE KEY';
      case CamelotCompatibility.energyBoost:
        return 'ENERGY BOOST';
      case CamelotCompatibility.harmonicClash:
        return 'KEY CLASH';
    }
  }
}

/// Represents a musical key projected onto the 24-key Camelot Easymix Wheel.
class CamelotKey {
  final int number; // 1..12
  final String letter; // 'A' (Minor) or 'B' (Major)
  final String musicalName;
  final int rootPitchClass; // 0=C, 1=C#, ..., 11=B
  final bool isMinor;

  const CamelotKey({
    required this.number,
    required this.letter,
    required this.musicalName,
    required this.rootPitchClass,
    required this.isMinor,
  });

  String get code => '$number$letter';

  Map<String, dynamic> toJson() => {
    'number': number,
    'letter': letter,
    'code': code,
    'musicalName': musicalName,
    'rootPitchClass': rootPitchClass,
    'isMinor': isMinor,
  };
}

/// Result of scoring a candidate track against a reference Camelot key.
class CamelotScoredCandidate<T> {
  final T item;
  final String camelotCode;
  final CamelotCompatibility compatibility;
  final double score;
  final int optimalSemitoneShift;

  const CamelotScoredCandidate({
    required this.item,
    required this.camelotCode,
    required this.compatibility,
    required this.score,
    required this.optimalSemitoneShift,
  });
}

/// Pure Dart harmonic mixing engine implementing the Camelot Wheel (1A-12B)
/// and calibrated Krumhansl-Kessler / Temperley / EDM chromatic key estimation.
class DjHarmonicCamelotEngine {
  DjHarmonicCamelotEngine._();

  /// Canonical 24-key Camelot Wheel table ordered by Camelot number & mode.
  static const List<CamelotKey> wheel = [
    // Minor keys (Inner wheel - A)
    CamelotKey(
      number: 1,
      letter: 'A',
      musicalName: 'Abm',
      rootPitchClass: 8,
      isMinor: true,
    ),
    CamelotKey(
      number: 2,
      letter: 'A',
      musicalName: 'Ebm',
      rootPitchClass: 3,
      isMinor: true,
    ),
    CamelotKey(
      number: 3,
      letter: 'A',
      musicalName: 'Bbm',
      rootPitchClass: 10,
      isMinor: true,
    ),
    CamelotKey(
      number: 4,
      letter: 'A',
      musicalName: 'Fm',
      rootPitchClass: 5,
      isMinor: true,
    ),
    CamelotKey(
      number: 5,
      letter: 'A',
      musicalName: 'Cm',
      rootPitchClass: 0,
      isMinor: true,
    ),
    CamelotKey(
      number: 6,
      letter: 'A',
      musicalName: 'Gm',
      rootPitchClass: 7,
      isMinor: true,
    ),
    CamelotKey(
      number: 7,
      letter: 'A',
      musicalName: 'Dm',
      rootPitchClass: 2,
      isMinor: true,
    ),
    CamelotKey(
      number: 8,
      letter: 'A',
      musicalName: 'Am',
      rootPitchClass: 9,
      isMinor: true,
    ),
    CamelotKey(
      number: 9,
      letter: 'A',
      musicalName: 'Em',
      rootPitchClass: 4,
      isMinor: true,
    ),
    CamelotKey(
      number: 10,
      letter: 'A',
      musicalName: 'Bm',
      rootPitchClass: 11,
      isMinor: true,
    ),
    CamelotKey(
      number: 11,
      letter: 'A',
      musicalName: 'F#m',
      rootPitchClass: 6,
      isMinor: true,
    ),
    CamelotKey(
      number: 12,
      letter: 'A',
      musicalName: 'Dbm',
      rootPitchClass: 1,
      isMinor: true,
    ),

    // Major keys (Outer wheel - B)
    CamelotKey(
      number: 1,
      letter: 'B',
      musicalName: 'B',
      rootPitchClass: 11,
      isMinor: false,
    ),
    CamelotKey(
      number: 2,
      letter: 'B',
      musicalName: 'F#',
      rootPitchClass: 6,
      isMinor: false,
    ),
    CamelotKey(
      number: 3,
      letter: 'B',
      musicalName: 'Db',
      rootPitchClass: 1,
      isMinor: false,
    ),
    CamelotKey(
      number: 4,
      letter: 'B',
      musicalName: 'Ab',
      rootPitchClass: 8,
      isMinor: false,
    ),
    CamelotKey(
      number: 5,
      letter: 'B',
      musicalName: 'Eb',
      rootPitchClass: 3,
      isMinor: false,
    ),
    CamelotKey(
      number: 6,
      letter: 'B',
      musicalName: 'Bb',
      rootPitchClass: 10,
      isMinor: false,
    ),
    CamelotKey(
      number: 7,
      letter: 'B',
      musicalName: 'F',
      rootPitchClass: 5,
      isMinor: false,
    ),
    CamelotKey(
      number: 8,
      letter: 'B',
      musicalName: 'C',
      rootPitchClass: 0,
      isMinor: false,
    ),
    CamelotKey(
      number: 9,
      letter: 'B',
      musicalName: 'G',
      rootPitchClass: 7,
      isMinor: false,
    ),
    CamelotKey(
      number: 10,
      letter: 'B',
      musicalName: 'D',
      rootPitchClass: 2,
      isMinor: false,
    ),
    CamelotKey(
      number: 11,
      letter: 'B',
      musicalName: 'A',
      rootPitchClass: 9,
      isMinor: false,
    ),
    CamelotKey(
      number: 12,
      letter: 'B',
      musicalName: 'E',
      rootPitchClass: 4,
      isMinor: false,
    ),
  ];

  /// Finds a CamelotKey by code (e.g. '8A', '11B'). Falls back to '8A' (A minor).
  static CamelotKey findByCode(String code) {
    final normalized = code.trim().toUpperCase();
    for (final k in wheel) {
      if (k.code == normalized) return k;
    }
    return wheel[7]; // 8A (Am)
  }

  /// Transposes a Camelot key by [semitones] in [-12, +12].
  /// On the circle of fifths, +1 semitone corresponds to +7 steps on the 12-hour wheel.
  static CamelotKey transpose(String camelotCode, int semitones) {
    final base = findByCode(camelotCode);
    final newPitchClass = (base.rootPitchClass + semitones) % 12;
    final positivePitchClass = newPitchClass < 0
        ? newPitchClass + 12
        : newPitchClass;

    for (final k in wheel) {
      if (k.rootPitchClass == positivePitchClass && k.isMinor == base.isMinor) {
        return k;
      }
    }
    return base;
  }

  /// Evaluates harmonic compatibility between two Camelot codes.
  static CamelotCompatibility analyzeCompatibility(String codeA, String codeB) {
    final keyA = findByCode(codeA);
    final keyB = findByCode(codeB);

    if (keyA.number == keyB.number && keyA.letter == keyB.letter) {
      return CamelotCompatibility.perfectUnison;
    }

    if (keyA.number == keyB.number && keyA.letter != keyB.letter) {
      return CamelotCompatibility.relativeSwitch;
    }

    final wheelDiff = (keyB.number - keyA.number) % 12;
    final positiveDiff = wheelDiff < 0 ? wheelDiff + 12 : wheelDiff;

    if (keyA.letter == keyB.letter &&
        (positiveDiff == 1 || positiveDiff == 11)) {
      return CamelotCompatibility.harmonicStep;
    }

    // Energy boost (+1 semitone = +7 steps, or +2 semitones = +2 steps on Camelot wheel)
    if (keyA.letter == keyB.letter &&
        (positiveDiff == 2 || positiveDiff == 7)) {
      return CamelotCompatibility.energyBoost;
    }

    return CamelotCompatibility.harmonicClash;
  }

  /// Returns a normalized harmonic compatibility score in [0.0, 1.0] on the
  /// Camelot Wheel (1.0 = same key, 0.90 = +/-1 hour, 0.85 = relative A/B,
  /// 0.75 = +2/+7 energy boost, 0.0 = harmonic clash).
  static double compatibilityScore(String codeA, String codeB) {
    switch (analyzeCompatibility(codeA, codeB)) {
      case CamelotCompatibility.perfectUnison:
        return 1.0;
      case CamelotCompatibility.harmonicStep:
        return 0.90;
      case CamelotCompatibility.relativeSwitch:
        return 0.85;
      case CamelotCompatibility.energyBoost:
        return 0.75;
      case CamelotCompatibility.harmonicClash:
        return 0.0;
    }
  }

  /// Returns true when [codeA] and [codeB] are harmonically compatible
  /// (any relationship other than [CamelotCompatibility.harmonicClash]).
  static bool isHarmonicMatch(String codeA, String codeB) =>
      analyzeCompatibility(codeA, codeB) != CamelotCompatibility.harmonicClash;

  /// Scores and sorts [candidates] against [sourceCode] by Camelot compatibility
  /// score (descending), breaking ties by minimal semitone shift distance.
  static List<CamelotScoredCandidate<T>> scoreAndSortCandidates<T>({
    required String sourceCode,
    required List<T> candidates,
    required String Function(T item) keyOf,
    bool includeClashes = true,
  }) {
    final scored = <CamelotScoredCandidate<T>>[];
    for (final item in candidates) {
      final candidateKey = keyOf(item);
      final compatibility = analyzeCompatibility(sourceCode, candidateKey);
      if (!includeClashes &&
          compatibility == CamelotCompatibility.harmonicClash) {
        continue;
      }
      scored.add(
        CamelotScoredCandidate<T>(
          item: item,
          camelotCode: candidateKey,
          compatibility: compatibility,
          score: compatibilityScore(sourceCode, candidateKey),
          optimalSemitoneShift: calculateOptimalSemitoneShift(
            candidateKey,
            sourceCode,
          ),
        ),
      );
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.optimalSemitoneShift.abs().compareTo(
        b.optimalSemitoneShift.abs(),
      );
    });
    return scored;
  }

  /// Selects the highest-scoring Camelot candidate for [sourceCode], or `null`
  /// when no eligible candidate exists.
  static CamelotScoredCandidate<T>? selectBestCandidate<T>({
    required String sourceCode,
    required List<T> candidates,
    required String Function(T item) keyOf,
    bool includeClashes = true,
  }) {
    final ranked = scoreAndSortCandidates<T>(
      sourceCode: sourceCode,
      candidates: candidates,
      keyOf: keyOf,
      includeClashes: includeClashes,
    );
    return ranked.isEmpty ? null : ranked.first;
  }

  /// Computes the minimal semitone shift in [-6, +6] needed to align [sourceCode]
  /// into harmonic compatibility (matching pitch center) with [targetCode].
  static int calculateOptimalSemitoneShift(
    String sourceCode,
    String targetCode,
  ) {
    final src = findByCode(sourceCode);
    final dst = findByCode(targetCode);

    // If they share the same mode (both A or both B), align root pitch classes directly.
    // If relative modes differ (A vs B), align to the relative major/minor equivalent first.
    final targetRoot = dst.isMinor == src.isMinor
        ? dst.rootPitchClass
        : wheel
              .firstWhere(
                (k) => k.number == dst.number && k.isMinor == src.isMinor,
              )
              .rootPitchClass;

    int delta = (targetRoot - src.rootPitchClass) % 12;
    if (delta > 6) delta -= 12;
    if (delta < -6) delta += 12;
    return delta;
  }

  /// Estimates the musical key in Camelot notation from raw PCM samples,
  /// returning `wheel[7]` (`8A`) as a fallback if the signal is silent or unvoiced.
  static CamelotKey estimateCamelotKeyFromSamples(
    Float32List samples, {
    int sampleRate = 44100,
    CamelotDetectionProfile profile = CamelotDetectionProfile.balanced,
  }) {
    return estimateCamelotKeyOrNull(
          samples,
          sampleRate: sampleRate,
          profile: profile,
        ) ??
        wheel[7];
  }

  /// Truthful key estimation returning `null` when the buffer is silent
  /// (RMS below $-80\text{ dBFS} = 10^{-4}$), empty, or exhibits zero tonal
  /// pitch-class correlation against all 24 calibrated Camelot profiles.
  static CamelotKey? estimateCamelotKeyOrNull(
    Float32List samples, {
    int sampleRate = 44100,
    CamelotDetectionProfile profile = CamelotDetectionProfile.balanced,
  }) {
    return estimateCamelotKeyWithConfidence(
      samples,
      sampleRate: sampleRate,
      profile: profile,
    )?.key;
  }

  /// Estimates the Camelot key together with confidence score, runner-up margin,
  /// estimated A4 tuning deviation (cents), and calibrated 12-bin chromagram.
  /// Returns `null` when the buffer is silent, empty, or lacks tonal correlation.
  static CamelotKeyEstimation<CamelotKey>? estimateCamelotKeyWithConfidence(
    Float32List samples, {
    int sampleRate = 44100,
    CamelotDetectionProfile profile = CamelotDetectionProfile.balanced,
  }) {
    final extracted = DjCamelotTonalProfiler.extractCalibratedChromagram(
      samples,
      sampleRate: sampleRate,
      profile: profile,
    );
    if (extracted == null) {
      return null;
    }

    final majorProfile = DjCamelotTonalProfiler.tonalProfileFor(
      profile,
      isMinor: false,
    );
    final minorProfile = DjCamelotTonalProfiler.tonalProfileFor(
      profile,
      isMinor: true,
    );

    final double bassWeight;
    switch (profile) {
      case CamelotDetectionProfile.electronic:
        bassWeight = 0.08;
        break;
      case CamelotDetectionProfile.balanced:
        bassWeight = 0.07;
        break;
      case CamelotDetectionProfile.acoustic:
        bassWeight = 0.02;
        break;
    }

    double bestScore = -double.infinity;
    double secondBestScore = -double.infinity;
    double bestCorrelation = -double.infinity;
    CamelotKey? bestKey;

    for (final candidate in wheel) {
      final tonalProfile = candidate.isMinor ? minorProfile : majorProfile;
      final corr = DjCamelotTonalProfiler.pearsonCorrelation(
        extracted.chroma,
        tonalProfile,
        candidate.rootPitchClass,
      );
      final bassBonus =
          bassWeight * extracted.bassChroma[candidate.rootPitchClass];
      final score = corr + bassBonus;

      if (score > bestScore) {
        secondBestScore = bestScore;
        bestScore = score;
        bestCorrelation = corr;
        bestKey = candidate;
      } else if (score > secondBestScore) {
        secondBestScore = score;
      }
    }

    if (bestKey == null || bestCorrelation <= 1e-6) {
      return null;
    }

    final double margin = secondBestScore.isFinite
        ? (bestScore - secondBestScore).clamp(0.0, 1.0)
        : 0.20;
    final double normCorr = bestCorrelation.clamp(0.0, 1.0);
    final double normMargin = (margin / 0.20).clamp(0.0, 1.0);
    final double confidence = (0.70 * normCorr + 0.30 * normMargin).clamp(
      0.0,
      1.0,
    );

    return CamelotKeyEstimation<CamelotKey>(
      key: bestKey,
      confidence: confidence,
      correlation: bestCorrelation,
      runnerUpMargin: margin,
      estimatedTuningCents: extracted.tuningCents,
      profile: profile,
      chromagram: List<double>.unmodifiable(extracted.chroma),
    );
  }
}
