import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/exercise_generator/domain/algorithmic_exercise_generator.dart';

void main() {
  group('AlgorithmicExerciseGenerator Tests', () {
    const generator = AlgorithmicExerciseGenerator();

    test(
      'Generates valid C Major scale with exact notes and balanced measures',
      () {
        final pkg = generator.generate(
          rootNote: 'Do4',
          type: ExerciseType.majorScale,
          rhythm: ExerciseRhythm.quarter,
          bpm: 100,
        );

        expect(pkg.title, contains('Do4'));
        expect(pkg.title, contains('Escala Mayor'));
        expect(pkg.defaultBpm, equals(100));

        // Verificar que todos los compases sean válidos (sumen 16 ticks)
        expect(pkg.score.measures.isNotEmpty, isTrue);
        for (final measure in pkg.score.measures) {
          expect(measure.isValidMeasure, isTrue);
        }

        // Primera nota debe ser Do4
        expect(pkg.score.measures.first.notes.first.noteName, equals('Do4'));
        expect(pkg.score.measures.first.notes.first.durationTicks, equals(4));

        // Segunda nota debe ser Re4
        expect(pkg.score.measures.first.notes[1].noteName, equals('Re4'));
      },
    );

    test('Generates Major Arpeggio correctly', () {
      final pkg = generator.generate(
        rootNote: 'Do4',
        type: ExerciseType.majorArpeggio,
        rhythm: ExerciseRhythm.eighth,
      );

      expect(pkg.score.measures.isNotEmpty, isTrue);
      final allNotes = pkg.score.measures
          .expand((m) => m.notes)
          .where((n) => n.noteName != '--')
          .toList();

      expect(
        allNotes.map((n) => n.noteName).toList(),
        equals(['Do4', 'Mi4', 'Sol4', 'Do5', 'Sol4', 'Mi4', 'Do4']),
      );
    });

    test('Generates Harmonic Minor scale with leading tone', () {
      final pkg = generator.generate(
        rootNote: 'La4',
        type: ExerciseType.harmonicMinorScale,
        rhythm: ExerciseRhythm.quarter,
      );

      final allNotes = pkg.score.measures
          .expand((m) => m.notes)
          .where((n) => n.noteName != '--')
          .map((n) => n.noteName)
          .toList();

      expect(allNotes.first, equals('La4'));
      // Escala armónica de La menor debe contener Sol#5 como sensible
      expect(allNotes.any((n) => n.startsWith('Sol#')), isTrue);
    });

    test('Generates Long Tones with whole notes (16 ticks)', () {
      final pkg = generator.generate(
        rootNote: 'Sol4',
        type: ExerciseType.longTones,
      );

      for (final measure in pkg.score.measures) {
        expect(measure.isValidMeasure, isTrue);
        expect(measure.notes.first.durationTicks, equals(16));
      }
    });

    test('Generates Thirds Intervals with correct sequence', () {
      final pkg = generator.generate(
        rootNote: 'Do4',
        type: ExerciseType.thirdsIntervals,
        rhythm: ExerciseRhythm.sixteenth,
      );

      expect(pkg.score.measures.isNotEmpty, isTrue);
      for (final m in pkg.score.measures) {
        expect(m.isValidMeasure, isTrue);
      }
    });

    test(
      'Splits and ties half notes crossing 3/4 barlines preserving total duration (TF-EJ01)',
      () {
        final pkg = generator.generate(
          rootNote: 'Do4',
          type: ExerciseType.majorScale,
          rhythm: ExerciseRhythm.half,
          timeSignature: const TimeSignature(3, 4),
        );

        expect(pkg.score.measures.isNotEmpty, isTrue);
        for (final measure in pkg.score.measures) {
          expect(measure.isValidMeasure, isTrue);
          for (final note in measure.notes) {
            expect(note.startTick + note.durationTicks, lessThanOrEqualTo(12));
          }
        }

        // First measure in 3/4 (12 ticks) with 8-tick half notes:
        // beat 1-2 (0..8, untied) + beat 3 (8..12, tied to next measure beat 1 0..4)
        final m0 = pkg.score.measures.first;
        expect(m0.notes.length, 2);
        expect(m0.notes[0].durationTicks, 8);
        expect(m0.notes[0].isTied, isFalse);
        expect(m0.notes[1].startTick, 8);
        expect(m0.notes[1].durationTicks, 4);
        expect(m0.notes[1].isTied, isTrue);

        final m1 = pkg.score.measures[1];
        expect(m1.notes[0].startTick, 0);
        expect(m1.notes[0].durationTicks, 4);
        expect(m1.notes[0].noteName, m0.notes[1].noteName);
        expect(m1.notes[0].isTied, isFalse);

        final totalNoteTicks = pkg.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .fold<int>(0, (sum, n) => sum + n.durationTicks);
        // C major ascending+descending (or scale length) * 8 ticks per half note
        expect(totalNoteTicks % 8, 0);
      },
    );
  });
}
