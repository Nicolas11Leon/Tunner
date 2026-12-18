/// Standard musical dynamic levels mapped to normalized playback gain `[0.0, 1.0]`
/// and MIDI velocity `[1, 127]`.
enum ScoreDynamicLevel {
  ppp(0.16, 20),
  pp(0.28, 36),
  p(0.42, 53),
  mp(0.56, 71),
  mf(0.70, 89),
  f(0.84, 107),
  ff(0.95, 121),
  fff(1.00, 127);

  final double normalizedGain;
  final int midiVelocity;

  const ScoreDynamicLevel(this.normalizedGain, this.midiVelocity);

  static ScoreDynamicLevel parse(String symbol) {
    return switch (symbol.trim().toLowerCase()) {
      'ppp' => ScoreDynamicLevel.ppp,
      'pp' => ScoreDynamicLevel.pp,
      'p' => ScoreDynamicLevel.p,
      'mp' => ScoreDynamicLevel.mp,
      'mf' => ScoreDynamicLevel.mf,
      'f' => ScoreDynamicLevel.f,
      'ff' => ScoreDynamicLevel.ff,
      'fff' => ScoreDynamicLevel.fff,
      _ => ScoreDynamicLevel.mf,
    };
  }
}

/// Point dynamic marking placed at a score timeline coordinate.
class ScoreDynamicMarking {
  final int measureIndex;
  final int subTick;
  final ScoreDynamicLevel level;

  const ScoreDynamicMarking({
    required this.measureIndex,
    required this.subTick,
    required this.level,
  });
}

/// Continuous dynamic wedge (`crescendo` or `diminuendo`) spanning two positions.
class ScoreDynamicHairpin {
  final int startMeasure;
  final int startSubTick;
  final int endMeasure;
  final int endSubTick;
  final ScoreDynamicLevel startLevel;
  final ScoreDynamicLevel endLevel;

  const ScoreDynamicHairpin({
    required this.startMeasure,
    required this.startSubTick,
    required this.endMeasure,
    required this.endSubTick,
    required this.startLevel,
    required this.endLevel,
  });

  bool get isCrescendo => endLevel.normalizedGain >= startLevel.normalizedGain;
  bool get isDiminuendo => endLevel.normalizedGain < startLevel.normalizedGain;
}

/// Evaluates normalized playback velocity `[0.0, 1.0]` and MIDI velocity `[1, 127]`
/// at any `(measureIndex, subTick)` coordinate across markings and hairpins.
class ScoreDynamicsTimeline {
  final List<ScoreDynamicMarking> markings;
  final List<ScoreDynamicHairpin> hairpins;
  final ScoreDynamicLevel defaultLevel;

  const ScoreDynamicsTimeline({
    this.markings = const [],
    this.hairpins = const [],
    this.defaultLevel = ScoreDynamicLevel.mf,
  });

  static int _toGlobalTick(int measure, int subTick, int ticksPerMeasure) =>
      (measure * ticksPerMeasure) + subTick;

  /// Returns normalized velocity/gain in `[0.0, 1.0]` at `(measureIndex, subTick)`.
  double velocityAt({
    required int measureIndex,
    required int subTick,
    required int ticksPerMeasure,
  }) {
    final safeTpm = ticksPerMeasure > 0 ? ticksPerMeasure : 16;
    final pos = _toGlobalTick(measureIndex, subTick, safeTpm);

    // 1. Check active hairpins (crescendo / diminuendo) first.
    for (final h in hairpins) {
      final start = _toGlobalTick(h.startMeasure, h.startSubTick, safeTpm);
      final end = _toGlobalTick(h.endMeasure, h.endSubTick, safeTpm);
      if (pos >= start && pos <= end && end > start) {
        final t = ((pos - start) / (end - start)).clamp(0.0, 1.0);
        final g0 = h.startLevel.normalizedGain;
        final g1 = h.endLevel.normalizedGain;
        return (g0 + (g1 - g0) * t).clamp(0.0, 1.0);
      }
    }

    // 2. Otherwise use the latest point dynamic marking at or before `pos`.
    ScoreDynamicMarking? latest;
    int latestTick = -1;
    for (final m in markings) {
      final mTick = _toGlobalTick(m.measureIndex, m.subTick, safeTpm);
      if (mTick <= pos && mTick >= latestTick) {
        latest = m;
        latestTick = mTick;
      }
    }

    // If a hairpin already completed before `pos` and after `latest`, hold its endLevel.
    ScoreDynamicHairpin? latestCompletedHairpin;
    int latestHairpinEnd = latestTick;
    for (final h in hairpins) {
      final end = _toGlobalTick(h.endMeasure, h.endSubTick, safeTpm);
      if (end <= pos && end >= latestHairpinEnd) {
        latestCompletedHairpin = h;
        latestHairpinEnd = end;
      }
    }
    if (latestCompletedHairpin != null) {
      return latestCompletedHairpin.endLevel.normalizedGain;
    }

    return (latest?.level ?? defaultLevel).normalizedGain;
  }

  /// Returns standard 7-bit MIDI velocity `[1, 127]` at `(measureIndex, subTick)`.
  int midiVelocityAt({
    required int measureIndex,
    required int subTick,
    required int ticksPerMeasure,
  }) {
    final norm = velocityAt(
      measureIndex: measureIndex,
      subTick: subTick,
      ticksPerMeasure: ticksPerMeasure,
    );
    return (norm * 127.0).round().clamp(1, 127);
  }
}
