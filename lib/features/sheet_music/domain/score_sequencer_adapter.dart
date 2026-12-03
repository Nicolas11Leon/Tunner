import '../../../core/domain/theory/theory.dart' as theory;
import '../../audio_synthesizer/domain/i_sample_accurate_sequencer.dart';
import 'package:tunner/core/music_domain/score_tree.dart';

/// Adaptador puro de dominio que proyecta una partitura [HierarchicalScore]
/// y su [theory.TempoMap] hacia el secuenciador sample-accurate en PPQ 960.
class ScoreSequencerAdapter {
  const ScoreSequencerAdapter._();

  /// Extrae la lista ordenada de eventos de nota en resolucion canonica PPQ = 960.
  static List<SequencerNoteEvent> extractNoteEvents(HierarchicalScore score) {
    final scale = score.tickToPpq960Scale;
    final events = <SequencerNoteEvent>[];
    int measureStartTick960 = 0;

    for (final measure in score.measures) {
      final measureSpan960 = measure.expectedTotalTicks * scale;
      for (final note in measure.notes) {
        if (note.isRest || note.noteName.isEmpty || note.durationTicks <= 0) {
          continue;
        }
        final midi = theory.PitchConverter.tryNoteNameToMidi(note.noteName);
        if (midi == null || midi < 0 || midi > 127) {
          continue;
        }
        events.add(
          SequencerNoteEvent(
            startTick: measureStartTick960 + (note.startTick * scale),
            durationTicks: note.durationTicks * scale,
            midiNote: midi,
            velocity: 96,
            channel: (note.staff - 1).clamp(0, 15),
          ),
        );
      }
      measureStartTick960 += measureSpan960;
    }

    events.sort((a, b) => a.startTick.compareTo(b.startTick));
    return events;
  }

  /// Calcula la longitud total de la partitura en ticks canonicos PPQ = 960.
  static int computeTotalTicks(HierarchicalScore score) {
    final scale = score.tickToPpq960Scale;
    int total = 0;
    for (final measure in score.measures) {
      total += measure.expectedTotalTicks * scale;
    }
    return total;
  }

  /// Carga [score] (con [tempoMapOverride] opcional) en [sequencer].
  static int loadScore(
    ISampleAccurateSequencer sequencer,
    HierarchicalScore score, {
    theory.TempoMap? tempoMapOverride,
  }) {
    final effectiveTempo = tempoMapOverride ?? score.effectiveTempoMap;
    final rcTempo = sequencer.setTempoMap(effectiveTempo);
    if (rcTempo != 0) return rcTempo;

    if (score.measures.isNotEmpty) {
      final ts = score.measures.first.timeSignature;
      final rcMeter = sequencer.setMeter(ts.numerator, ts.denominator);
      if (rcMeter != 0) return rcMeter;
    }

    final notes = extractNoteEvents(score);
    final totalTicks = computeTotalTicks(score);
    return sequencer.setScoreNotes(notes, totalTicks: totalTicks);
  }
}
