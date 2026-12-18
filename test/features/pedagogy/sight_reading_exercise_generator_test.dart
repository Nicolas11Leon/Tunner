import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/sight_reading_exercise_generator.dart';

void main() {
  test(
    'SightReadingExerciseGenerator respects tessitura and level rhythms',
    () {
      final notes = SightReadingExerciseGenerator.generate(
        level: SightReadingLevel.beginner,
        minMidi: 60,
        maxMidi: 72,
        noteCount: 12,
        seed: 7,
      );
      expect(notes.length, 12);
      expect(notes.every((n) => n.midiNote >= 60 && n.midiNote <= 72), isTrue);
      expect(
        notes.every((n) => n.durationBeats == 1.0 || n.durationBeats == 2.0),
        isTrue,
      );
    },
  );
}
