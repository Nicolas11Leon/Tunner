import '../../../core/music_domain/score_tree.dart';
import 'rhythm_timing_feedback.dart';

/// Ataque observado asociado a una nota escrita.
class ScoreAttack {
  final int deltaMs;
  final String noteName;
  final double frequency;
  final double cents;
  const ScoreAttack(this.deltaMs, this.noteName, this.frequency, this.cents);
}

/// Conserva el primer ataque de cada nota de la medida activa.
class ScoreAttackMatcher {
  final Map<HierarchicalNote, ScoreAttack> _attacks = Map.identity();

  ScoreAttack? observe({
    required double positionMs,
    required double msPerTick,
    required Iterable<HierarchicalNote> notes,
    required String noteName,
    required double frequency,
    required double cents,
  }) {
    if (noteName == '--' ||
        noteName.isEmpty ||
        !frequency.isFinite ||
        frequency <= 0 ||
        !cents.isFinite ||
        !positionMs.isFinite ||
        !msPerTick.isFinite ||
        msPerTick <= 0) {
      return null;
    }
    HierarchicalNote? best;
    double? delta;
    for (final note in notes) {
      if (note.isRest || note.isTied) continue;
      final difference = positionMs - note.startTick * msPerTick;
      if (delta == null || difference.abs() < delta.abs()) {
        best = note;
        delta = difference;
      }
    }
    if (best == null ||
        delta == null ||
        delta.abs() > RhythmTimingFeedback.maxAssociationMs) {
      return null;
    }
    final attack = ScoreAttack(delta.round(), noteName, frequency, cents);
    _attacks.putIfAbsent(best, () => attack);
    return _attacks[best];
  }

  ScoreAttack? take(HierarchicalNote note) => _attacks.remove(note);
  void clear() => _attacks.clear();
}

/// Ventana rítmica relativa al pulso: 80 ms a 120 BPM equivalen al 16%.
/// Los límites preservan una ventana utilizable entre tempos extremos.
class AdaptiveScoreTiming {
  const AdaptiveScoreTiming._();
  static int toleranceMs(int bpm) {
    if (bpm <= 0) throw RangeError.value(bpm, 'bpm');
    return (60000 / bpm * 0.16).round().clamp(40, 120);
  }
}
