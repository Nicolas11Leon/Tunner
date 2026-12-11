import 'package:tunner/core/music_domain/score_tree.dart';

/// Un intervalo vacío dentro de una voz y pentagrama.
class MeasureGap {
  const MeasureGap(this.start, this.end, this.staff, this.voice);
  final int start, end, staff, voice;
}

class MeasureRhythmValidation {
  const MeasureRhythmValidation(this.gaps, this.hasInvalidEvents);
  final List<MeasureGap> gaps;
  final bool hasInvalidEvents;
  bool get isComplete => !hasInvalidEvents && gaps.isEmpty;

  static MeasureRhythmValidation inspect(MeasureEntity measure) {
    final target = measure.expectedTotalTicks;
    if (target <= 0) return const MeasureRhythmValidation([], true);
    final groups = <(int, int), List<HierarchicalNote>>{};
    for (final note in measure.notes) {
      groups.putIfAbsent((note.staff, note.voice), () => []).add(note);
    }
    if (groups.isEmpty) groups[(1, 1)] = [];
    final gaps = <MeasureGap>[];
    var invalid = false;
    for (final entry in groups.entries) {
      final notes = entry.value
        ..sort((a, b) => a.startTick.compareTo(b.startTick));
      var cursor = 0;
      var lastStart = -1;
      for (final note in notes) {
        if (note.startTick < 0 ||
            note.durationTicks <= 0 ||
            note.endTick > target) {
          invalid = true;
          continue;
        }
        if (note.startTick < cursor && note.startTick != lastStart) {
          invalid = true;
        }
        lastStart = note.startTick;
        if (note.startTick > cursor) {
          gaps.add(
            MeasureGap(cursor, note.startTick, entry.key.$1, entry.key.$2),
          );
        }
        if (note.endTick > cursor) cursor = note.endTick;
      }
      if (cursor < target) {
        gaps.add(MeasureGap(cursor, target, entry.key.$1, entry.key.$2));
      }
    }
    return MeasureRhythmValidation(List.unmodifiable(gaps), invalid);
  }

  MeasureEntity fill(MeasureEntity measure) {
    if (hasInvalidEvents || gaps.isEmpty) return measure;
    final notes = [
      ...measure.notes,
      for (final gap in gaps)
        HierarchicalNote.rest(
          startTick: gap.start,
          durationTicks: gap.end - gap.start,
          staff: gap.staff,
          voice: gap.voice,
        ),
    ];
    notes.sort((a, b) => a.startTick.compareTo(b.startTick));
    return measure.copyWith(notes: notes);
  }
}
