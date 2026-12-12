part of 'stem_audio_synthesizer.dart';

mixin _StemTimingOperations {
  /// Calcula la duración total en segundos de una partitura jerárquica a un tempo dado.
  double calculateScoreDurationSeconds({
    required HierarchicalScore score,
    required int bpm,
    TempoMap? tempoMap,
  }) {
    if (score.measures.isEmpty) return 2.0;
    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        tempoMap ??
        ((score.tempoMap != null && bpm == score.baseBpm)
            ? score.tempoMap!
            : TempoMap.constant(safeBpm.toDouble()));
    int totalTicks960 = 0;
    for (final m in score.measures) {
      totalTicks960 += m.timeSignature.totalTicks960;
    }
    return math.max(1.0, ticksToMs(totalTicks960, effectiveTempoMap) / 1000.0);
  }
}
