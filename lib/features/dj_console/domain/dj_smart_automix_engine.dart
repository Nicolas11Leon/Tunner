import 'dart:math' as math;

import 'dj_beatgrid.dart';
import 'dj_harmonic_camelot_engine.dart';

/// Direction of an automated DJ crossfade transition.
enum AutomixDirection { deckAToDeckB, deckBToDeckA }

/// Transition strategy selected by Camelot harmonic analysis.
enum AutomixTransitionStrategy {
  /// Outgoing and incoming keys are naturally compatible on the Camelot Wheel.
  harmonicBlend,

  /// Minor key clash resolved by automatic semitone pitch-shift alignment.
  harmonicPitchAligned,

  /// Severe key clash exceeding safe pitch-shift range; uses fast-cut fallback.
  nonHarmonicFallback,
}

/// Pre-computed harmonic, phrase, and tempo transition plan for Smart Automix.
class AutomixTransitionPlan {
  final CamelotCompatibility compatibility;
  final double harmonicScore;
  final AutomixTransitionStrategy strategy;
  final int recommendedSemitoneShift;
  final int effectiveDurationBars;
  final int phraseWaitMs;
  final double startBpm;
  final double targetBpm;

  const AutomixTransitionPlan({
    required this.compatibility,
    required this.harmonicScore,
    required this.strategy,
    required this.recommendedSemitoneShift,
    required this.effectiveDurationBars,
    required this.phraseWaitMs,
    required this.startBpm,
    required this.targetBpm,
  });

  bool get isHarmonic =>
      strategy != AutomixTransitionStrategy.nonHarmonicFallback;
}

/// Pure Dart immutable state and DSP curve calculator for Smart Automix
/// featuring Camelot harmonic scoring, pitch-shift alignment, phrase-boundary
/// sync, tempo ramping, and automatic Bass-Swap (prevents sub-bass collision).
class DjSmartAutomixEngine {
  static const int defaultMaxAutoSemitoneShift = 2;
  static const int defaultFallbackMaxBars = 4;

  final bool isActive;
  final AutomixDirection direction;
  final int durationBars; // 4, 8, or 16 bars
  final double progress; // [0.0, 1.0]
  final bool enableBassSwap;
  final CamelotCompatibility compatibility;
  final double harmonicScore;
  final AutomixTransitionStrategy strategy;
  final int appliedSemitoneShift;
  final int phraseWaitRemainingMs;
  final double startBpm;
  final double targetBpm;
  final bool enableTempoRamp;

  const DjSmartAutomixEngine({
    this.isActive = false,
    this.direction = AutomixDirection.deckAToDeckB,
    this.durationBars = 8,
    this.progress = 0.0,
    this.enableBassSwap = true,
    this.compatibility = CamelotCompatibility.perfectUnison,
    this.harmonicScore = 1.0,
    this.strategy = AutomixTransitionStrategy.harmonicBlend,
    this.appliedSemitoneShift = 0,
    this.phraseWaitRemainingMs = 0,
    this.startBpm = 120.0,
    this.targetBpm = 120.0,
    this.enableTempoRamp = false,
  });

  bool get isWaitingForPhrase => isActive && phraseWaitRemainingMs > 0;

  /// Current interpolated BPM along the transition [startBpm -> targetBpm].
  double get currentTransitionBpm {
    if (!enableTempoRamp || startBpm <= 0 || targetBpm <= 0) return startBpm;
    final p = progress.clamp(0.0, 1.0);
    return startBpm + ((targetBpm - startBpm) * p);
  }

  /// Pitch multiplier relative to [startBpm] for smooth tempo ramping.
  double get tempoRampPitchMultiplier {
    if (!enableTempoRamp || startBpm <= 0 || targetBpm <= 0) return 1.0;
    return currentTransitionBpm / startBpm;
  }

  /// Computes the next 4/4 phrase boundary timestamp in milliseconds at or after
  /// [currentPositionMs] for a given [beatGrid] and [phraseBars].
  static int computeNextPhraseBoundaryMs({
    required DjBeatGrid beatGrid,
    required int currentPositionMs,
    int phraseBars = 8,
  }) {
    if (!beatGrid.isValid || phraseBars <= 0) return currentPositionMs;
    final phraseMs = phraseBars * 4.0 * beatGrid.periodMs;
    if (!phraseMs.isFinite || phraseMs <= 0) return currentPositionMs;

    if (currentPositionMs <= beatGrid.offsetMs) {
      return beatGrid.offsetMs.round().clamp(0, 1 << 30);
    }

    final elapsed = currentPositionMs - beatGrid.offsetMs;
    final phraseIndex = (elapsed / phraseMs).floorToDouble();
    final currentBoundary = beatGrid.offsetMs + (phraseIndex * phraseMs);
    if ((currentPositionMs - currentBoundary).abs() <= 1.0) {
      return currentPositionMs;
    }
    return (beatGrid.offsetMs + ((phraseIndex + 1.0) * phraseMs)).round();
  }

  /// Computes milliseconds to wait from [currentPositionMs] until the next
  /// phrase boundary on [beatGrid].
  static int computePhraseWaitMs({
    required DjBeatGrid beatGrid,
    required int currentPositionMs,
    int phraseBars = 8,
  }) {
    final nextBoundary = computeNextPhraseBoundaryMs(
      beatGrid: beatGrid,
      currentPositionMs: currentPositionMs,
      phraseBars: phraseBars,
    );
    return math.max(0, nextBoundary - currentPositionMs);
  }

  /// Computes a phrase-aligned entry cue position on [incomingGrid].
  static int alignIncomingCueToPhrase({
    required DjBeatGrid incomingGrid,
    int currentCueMs = 0,
    int phraseBars = 8,
    int? trackDurationMs,
  }) {
    if (!incomingGrid.isValid) {
      return trackDurationMs == null
          ? math.max(0, currentCueMs)
          : currentCueMs.clamp(0, math.max(0, trackDurationMs));
    }
    final aligned = computeNextPhraseBoundaryMs(
      beatGrid: incomingGrid,
      currentPositionMs: math.max(0, currentCueMs),
      phraseBars: phraseBars,
    );
    if (trackDurationMs == null) return aligned;
    final safeMax = math.max(0, trackDurationMs);
    if (aligned > safeMax) {
      return incomingGrid.nearestPositionMs(currentCueMs, safeMax);
    }
    return aligned;
  }

  /// Builds a deterministic harmonic and phrase-aligned transition plan.
  static AutomixTransitionPlan planTransition({
    required String outgoingCamelotKey,
    required String incomingCamelotKey,
    int requestedDurationBars = 8,
    int maxAutoSemitoneShift = defaultMaxAutoSemitoneShift,
    bool allowPitchAlign = true,
    DjBeatGrid? outgoingBeatGrid,
    int outgoingPositionMs = 0,
    int phraseBars = 8,
    bool alignToPhrase = false,
    double startBpm = 120.0,
    double targetBpm = 120.0,
  }) {
    final compat = DjHarmonicCamelotEngine.analyzeCompatibility(
      outgoingCamelotKey,
      incomingCamelotKey,
    );
    final score = DjHarmonicCamelotEngine.compatibilityScore(
      outgoingCamelotKey,
      incomingCamelotKey,
    );

    final AutomixTransitionStrategy strategy;
    final int semitoneShift;
    final int effectiveBars;

    if (compat != CamelotCompatibility.harmonicClash) {
      strategy = AutomixTransitionStrategy.harmonicBlend;
      semitoneShift = 0;
      effectiveBars = math.max(1, requestedDurationBars);
    } else {
      final optimal = DjHarmonicCamelotEngine.calculateOptimalSemitoneShift(
        incomingCamelotKey,
        outgoingCamelotKey,
      );
      if (allowPitchAlign && optimal.abs() <= maxAutoSemitoneShift) {
        strategy = AutomixTransitionStrategy.harmonicPitchAligned;
        semitoneShift = optimal;
        effectiveBars = math.max(1, requestedDurationBars);
      } else {
        strategy = AutomixTransitionStrategy.nonHarmonicFallback;
        semitoneShift = 0;
        effectiveBars = math.min(
          math.max(1, requestedDurationBars),
          defaultFallbackMaxBars,
        );
      }
    }

    final int phraseWaitMs =
        (alignToPhrase && outgoingBeatGrid != null && outgoingBeatGrid.isValid)
        ? computePhraseWaitMs(
            beatGrid: outgoingBeatGrid,
            currentPositionMs: outgoingPositionMs,
            phraseBars: phraseBars,
          )
        : 0;

    return AutomixTransitionPlan(
      compatibility: compat,
      harmonicScore: score,
      strategy: strategy,
      recommendedSemitoneShift: semitoneShift,
      effectiveDurationBars: effectiveBars,
      phraseWaitMs: phraseWaitMs,
      startBpm: startBpm,
      targetBpm: targetBpm,
    );
  }

  /// Starts a new Automix transition in the specified direction.
  DjSmartAutomixEngine start({
    required AutomixDirection direction,
    int durationBars = 8,
    bool enableBassSwap = true,
    String? outgoingCamelotKey,
    String? incomingCamelotKey,
    int maxAutoSemitoneShift = defaultMaxAutoSemitoneShift,
    bool allowPitchAlign = true,
    DjBeatGrid? outgoingBeatGrid,
    int outgoingPositionMs = 0,
    int phraseBars = 8,
    bool alignToPhrase = false,
    double startBpm = 120.0,
    double targetBpm = 120.0,
    bool enableTempoRamp = false,
  }) {
    final AutomixTransitionPlan? plan =
        (outgoingCamelotKey != null && incomingCamelotKey != null)
        ? planTransition(
            outgoingCamelotKey: outgoingCamelotKey,
            incomingCamelotKey: incomingCamelotKey,
            requestedDurationBars: durationBars,
            maxAutoSemitoneShift: maxAutoSemitoneShift,
            allowPitchAlign: allowPitchAlign,
            outgoingBeatGrid: outgoingBeatGrid,
            outgoingPositionMs: outgoingPositionMs,
            phraseBars: phraseBars,
            alignToPhrase: alignToPhrase,
            startBpm: startBpm,
            targetBpm: targetBpm,
          )
        : null;

    final int phraseWaitMs = plan != null
        ? plan.phraseWaitMs
        : ((alignToPhrase &&
                  outgoingBeatGrid != null &&
                  outgoingBeatGrid.isValid)
              ? computePhraseWaitMs(
                  beatGrid: outgoingBeatGrid,
                  currentPositionMs: outgoingPositionMs,
                  phraseBars: phraseBars,
                )
              : 0);

    return DjSmartAutomixEngine(
      isActive: true,
      direction: direction,
      durationBars: plan?.effectiveDurationBars ?? math.max(1, durationBars),
      progress: 0.0,
      enableBassSwap: enableBassSwap,
      compatibility: plan?.compatibility ?? CamelotCompatibility.perfectUnison,
      harmonicScore: plan?.harmonicScore ?? 1.0,
      strategy: plan?.strategy ?? AutomixTransitionStrategy.harmonicBlend,
      appliedSemitoneShift: plan?.recommendedSemitoneShift ?? 0,
      phraseWaitRemainingMs: phraseWaitMs,
      startBpm: startBpm,
      targetBpm: targetBpm,
      enableTempoRamp: enableTempoRamp,
    );
  }

  /// Cancels Automix immediately (e.g. when DJ manually grabs the crossfader).
  DjSmartAutomixEngine cancel() {
    return DjSmartAutomixEngine(
      isActive: false,
      direction: direction,
      durationBars: durationBars,
      progress: progress,
      enableBassSwap: enableBassSwap,
      compatibility: compatibility,
      harmonicScore: harmonicScore,
      strategy: strategy,
      appliedSemitoneShift: appliedSemitoneShift,
      phraseWaitRemainingMs: 0,
      startBpm: startBpm,
      targetBpm: targetBpm,
      enableTempoRamp: enableTempoRamp,
    );
  }

  /// Advances transition progress given elapsed milliseconds and reference BPM.
  DjSmartAutomixEngine advance({
    required int elapsedMs,
    required double referenceBpm,
  }) {
    if (!isActive || referenceBpm <= 0 || elapsedMs <= 0) return this;

    int activeElapsedMs = elapsedMs;
    int nextPhraseWait = phraseWaitRemainingMs;
    if (nextPhraseWait > 0) {
      if (activeElapsedMs <= nextPhraseWait) {
        return DjSmartAutomixEngine(
          isActive: true,
          direction: direction,
          durationBars: durationBars,
          progress: progress,
          enableBassSwap: enableBassSwap,
          compatibility: compatibility,
          harmonicScore: harmonicScore,
          strategy: strategy,
          appliedSemitoneShift: appliedSemitoneShift,
          phraseWaitRemainingMs: nextPhraseWait - activeElapsedMs,
          startBpm: startBpm,
          targetBpm: targetBpm,
          enableTempoRamp: enableTempoRamp,
        );
      }
      activeElapsedMs -= nextPhraseWait;
      nextPhraseWait = 0;
    }

    // 1 bar in 4/4 = 4 beats
    final totalDurationMs = durationBars * 4.0 * (60000.0 / referenceBpm);
    final deltaProgress = activeElapsedMs / totalDurationMs;
    final nextProgress = (progress + deltaProgress).clamp(0.0, 1.0);

    return DjSmartAutomixEngine(
      isActive: nextProgress < 1.0,
      direction: direction,
      durationBars: durationBars,
      progress: nextProgress,
      enableBassSwap: enableBassSwap,
      compatibility: compatibility,
      harmonicScore: harmonicScore,
      strategy: strategy,
      appliedSemitoneShift: appliedSemitoneShift,
      phraseWaitRemainingMs: nextPhraseWait,
      startBpm: startBpm,
      targetBpm: targetBpm,
      enableTempoRamp: enableTempoRamp,
    );
  }

  /// Resulting crossfader position in [-1.0 (Deck A), +1.0 (Deck B)].
  ///
  /// For [AutomixTransitionStrategy.nonHarmonicFallback], uses a fast-center
  /// cut-swap curve to minimize simultaneous overlap of clashing tonalities.
  double get crossfaderPosition {
    final p = progress.clamp(0.0, 1.0);
    final double shaped;
    if (strategy == AutomixTransitionStrategy.nonHarmonicFallback) {
      // Fast center cut across [0.35, 0.65] to minimize dissonant overlap
      if (p <= 0.35) {
        shaped = (p / 0.35) * 0.15;
      } else if (p >= 0.65) {
        shaped = 0.85 + ((p - 0.65) / 0.35) * 0.15;
      } else {
        shaped = 0.15 + ((p - 0.35) / 0.30) * 0.70;
      }
    } else {
      shaped = p;
    }

    if (direction == AutomixDirection.deckAToDeckB) {
      return -1.0 + (2.0 * shaped);
    } else {
      return 1.0 - (2.0 * shaped);
    }
  }

  /// Computed Low EQ gain for Deck A during Smart Bass-Swap transition.
  ///
  /// When crossing midpoint (p = 0.45..0.55), outgoing deck bass smoothly drops
  /// to 0.25 while incoming deck bass rises from 0.25 to 1.0, preventing mud.
  double get bassSwapGainLowA {
    if (!enableBassSwap) return 1.0;
    final p = progress.clamp(0.0, 1.0);
    if (direction == AutomixDirection.deckAToDeckB) {
      if (p <= 0.45) return 1.0;
      if (p >= 0.55) return 0.25;
      final t = (p - 0.45) / 0.10;
      return 1.0 - (0.75 * t);
    } else {
      if (p <= 0.45) return 0.25;
      if (p >= 0.55) return 1.0;
      final t = (p - 0.45) / 0.10;
      return 0.25 + (0.75 * t);
    }
  }

  /// Computed Low EQ gain for Deck B during Smart Bass-Swap transition.
  double get bassSwapGainLowB {
    if (!enableBassSwap) return 1.0;
    final p = progress.clamp(0.0, 1.0);
    if (direction == AutomixDirection.deckAToDeckB) {
      if (p <= 0.45) return 0.25;
      if (p >= 0.55) return 1.0;
      final t = (p - 0.45) / 0.10;
      return 0.25 + (0.75 * t);
    } else {
      if (p <= 0.45) return 1.0;
      if (p >= 0.55) return 0.25;
      final t = (p - 0.45) / 0.10;
      return 1.0 - (0.75 * t);
    }
  }
}
