import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/score_editor/domain/measure_rhythm_validation.dart';

void main() {
  MeasureEntity measure(List<HierarchicalNote> notes) => MeasureEntity(
    index: 0,
    timeSignature: TimeSignature.commonTime44,
    notes: notes,
  );
  HierarchicalNote note(int start, int duration, {int voice = 1}) =>
      HierarchicalNote.note(
        startTick: start,
        durationTicks: duration,
        noteName: 'C4',
        voice: voice,
      );

  test('rellena un compás vacío', () {
    final m = measure([]);
    final result = MeasureRhythmValidation.inspect(m);
    expect(result.gaps.single.end, 16);
    final filled = result.fill(m);
    expect(filled.notes.single.isRest, isTrue);
    expect(MeasureRhythmValidation.inspect(filled).isComplete, isTrue);
  });
  test('acordes no suman duración y voces se validan separadamente', () {
    final m = measure([
      note(0, 8),
      note(0, 8),
      note(8, 8),
      note(4, 8, voice: 2),
    ]);
    final result = MeasureRhythmValidation.inspect(m);
    expect(result.gaps.map((g) => (g.start, g.end, g.voice)), [
      (0, 4, 2),
      (12, 16, 2),
    ]);
    final filled = result.fill(m);
    expect(filled.notes.length, 6);
    expect(MeasureRhythmValidation.inspect(filled).isComplete, isTrue);
  });
  test('rechaza solapamientos que no son acordes', () {
    expect(
      MeasureRhythmValidation.inspect(
        measure([note(0, 8), note(4, 8)]),
      ).hasInvalidEvents,
      isTrue,
    );
  });
  test('rechaza eventos fuera de límites y duración nula', () {
    for (final n in [note(-1, 4), note(15, 2), note(0, 0)]) {
      final m = measure([n]);
      final result = MeasureRhythmValidation.inspect(m);
      expect(result.hasInvalidEvents, isTrue);
      expect(identical(result.fill(m), m), isTrue);
    }
  });
}
