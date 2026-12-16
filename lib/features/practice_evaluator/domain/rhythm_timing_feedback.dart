/// Estimación del desfase entre un ataque observado y una posición escrita.
class RhythmTimingFeedback {
  static const int toleranceMs = 80;
  // Evita asociar un ataque distante a una nota de otro grupo.
  static const int maxAssociationMs = 500;

  final int deltaMs;
  const RhythmTimingFeedback(this.deltaMs);

  bool get isOnTime => deltaMs.abs() <= toleranceMs;

  static RhythmTimingFeedback? nearest({
    required double positionMs,
    required double msPerTick,
    required Iterable<int> onsetTicks,
  }) {
    if (!positionMs.isFinite || !msPerTick.isFinite || msPerTick <= 0) {
      return null;
    }
    double? best;
    for (final tick in onsetTicks) {
      final delta = positionMs - tick * msPerTick;
      if (best == null || delta.abs() < best.abs()) best = delta;
    }
    if (best == null || best.abs() > maxAssociationMs) return null;
    return RhythmTimingFeedback(best.round());
  }
}

/// Reconoce cambios de altura y discontinuidades entre tramas de altura.
class RhythmOnsetTracker {
  // Una pausa de 120 ms entre tramas distingue un nuevo ataque estimado.
  static const int gapMicros = 120000;
  String? _lastNote;
  int? _lastMicros;

  bool observe(String note, int micros) {
    if (note.isEmpty || note == '--') {
      reset();
      return false;
    }
    final last = _lastMicros;
    final onset =
        note != _lastNote ||
        last == null ||
        micros < last ||
        micros - last >= gapMicros;
    _lastNote = note;
    _lastMicros = micros;
    return onset;
  }

  void reset() {
    _lastNote = null;
    _lastMicros = null;
  }
}
