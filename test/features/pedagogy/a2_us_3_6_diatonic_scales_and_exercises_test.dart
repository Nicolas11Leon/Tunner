import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/exercise_generator/domain/algorithmic_exercise_generator.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.6 Diatonic Spelling, Key Signature and Time Signature Tests', () {
    const generator = AlgorithmicExerciseGenerator();

    test(
      'Reproduces defects: D harmonic minor generating Db5 instead of C#5, F# major generating Fa5 instead of E#5, fixed key/time',
      () {
        // 1. Re menor armónica (D harmonic minor): Re4 -> Mi4 -> Fa4 -> Sol4 -> La4 -> Sib4 -> Do#5 -> Re5
        final dHarmonicMinor = generator.generate(
          rootNote: 'Re4',
          type: ExerciseType.harmonicMinorScale,
        );

        final dNotes = dHarmonicMinor.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .map((n) => n.noteName)
            .toList();

        // Defecto anterior generaba Reb5 en lugar de Do#5 (o Do# en general)
        expect(dNotes, contains('Do#5'));
        expect(dNotes, isNot(contains('Reb5')));

        // 2. Fa# mayor (F# major): F#, G#, A#, B, C#, D#, E#
        final fSharpMajor = generator.generate(
          rootNote: 'Fa#4',
          type: ExerciseType.majorScale,
        );

        final fSharpNotes = fSharpMajor.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .map((n) => n.noteName)
            .toList();

        // Defecto anterior generaba Fa5 (F5) en lugar de E#5 (Mi#5)
        expect(fSharpNotes, contains('Mi#5'));
        expect(fSharpNotes, isNot(contains('Fa5')));

        // 3. Verificamos que la armadura (key signature) y compas sean configurables y correctos
        // Por ejemplo, Si bemol mayor (Bb major) tiene key.fifths = -2
        final bbMajor = generator.generate(
          rootNote: 'Sib4',
          type: ExerciseType.majorScale,
        );
        for (final measure in bbMajor.score.measures) {
          expect(measure.timeSignature, equals(TimeSignature.commonTime44));
          expect(measure.keySignatureFifths, equals(-2));
        }

        // 4. Compas configurable (3/4) y todas las tonalidades mayores/menores
        final waltzExercise = generator.generate(
          rootNote: 'Mi4',
          type: ExerciseType.majorScale,
          timeSignature: const TimeSignature(3, 4),
        );
        expect(
          waltzExercise.score.measures.first.keySignatureFifths,
          equals(4),
        );
        expect(
          waltzExercise.score.measures.first.timeSignature,
          equals(const TimeSignature(3, 4)),
        );
      },
    );
  });
}
