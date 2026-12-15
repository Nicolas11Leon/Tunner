import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/practice_evaluator/domain/note_evaluation_entity.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_evaluator_service.dart';
import 'package:tunner/features/practice_evaluator/domain/score_attack_matcher.dart';

void main() {
  final first = HierarchicalNote(
    startTick: 0,
    durationTicks: 4,
    noteName: 'Do4',
  );
  final second = HierarchicalNote(
    startTick: 4,
    durationTicks: 4,
    noteName: 'Re4',
  );

  test('asocia el primer ataque y conserva el desfase firmado', () {
    final matcher = ScoreAttackMatcher();
    final attack = matcher.observe(
      positionMs: 380,
      msPerTick: 100,
      notes: [first, second],
      noteName: 'Re4',
      frequency: 293.66,
      cents: -4,
    );
    expect(attack!.deltaMs, -20);
    matcher.observe(
      positionMs: 420,
      msPerTick: 100,
      notes: [first, second],
      noteName: 'Re4',
      frequency: 293.66,
      cents: 1,
    );
    final saved = matcher.take(second)!;
    expect(saved.cents, -4);
    expect(saved.deltaMs, -20);
    expect(matcher.take(first), isNull);
  });

  test('ignora silencio y ataques fuera de la ventana', () {
    final matcher = ScoreAttackMatcher();
    expect(
      matcher.observe(
        positionMs: 0,
        msPerTick: 100,
        notes: [first],
        noteName: '--',
        frequency: 0,
        cents: 0,
      ),
      isNull,
    );
    expect(
      matcher.observe(
        positionMs: 800,
        msPerTick: 100,
        notes: [first],
        noteName: 'Do4',
        frequency: 261,
        cents: 0,
      ),
      isNull,
    );
  });

  test('la tolerancia de tempo y perfil cambia la evaluación', () {
    expect(AdaptiveScoreTiming.toleranceMs(120), 80);
    expect(AdaptiveScoreTiming.toleranceMs(240), 40);
    expect(AdaptiveScoreTiming.toleranceMs(60), 120);
    final evaluator = PracticeEvaluatorService();
    final result = evaluator.evaluateNote(
      expectedNote: first,
      detectedNoteName: 'Do4',
      detectedFrequency: 261.63,
      detectedCents: 18,
      timingDeltaMs: 60,
      timingToleranceMs: 40,
      toleranceCents: 10,
    );
    expect(result.isPitchAccurate, isFalse);
    expect(result.timingCategory, NoteTimingCategory.late);
    expect(result.centsDeviation, 18);
    expect(result.timingDeltaMs, 60);
  });
}
