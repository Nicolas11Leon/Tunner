import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/pedagogy/domain/slow_practice_progression.dart';
import 'package:tunner/features/practice_evaluator/domain/note_evaluation_entity.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/tuner/presentation/controllers/slow_practice_session_controller.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_vm_context.dart';

PracticeReportEntity _report(
  List<HierarchicalNote> expectedNotes, {
  double score = 95,
}) {
  final evaluations = expectedNotes.map((note) {
    return NoteEvaluationEntity(
      expectedNote: note,
      soundingExpectedNoteName: note.noteName,
      detectedNoteName: note.noteName,
      detectedFrequency: 440,
      centsDeviation: 0,
      timingCategory: NoteTimingCategory.onTime,
      timingDeltaMs: 0,
      sustainRatioPercentage: 100,
      isPitchAccurate: true,
      pitchScore: 100,
      rhythmScore: 100,
      sustainScore: 100,
      overallScore: 100,
    );
  }).toList();
  return PracticeReportEntity(
    songTitle: 'Pass test',
    timestamp: DateTime.utc(2026),
    totalNotes: evaluations.length,
    hitNotes: evaluations.length,
    pitchAccuracyPercentage: 100,
    averageCentsDeviation: 0,
    rhythmAccuracyPercentage: 100,
    overallScore: score,
    grade: PerformanceGrade.a,
    evaluations: evaluations,
    noteAccuracyMap: const {},
    criticalNotes: const [],
    masteredNotes: const [],
  );
}

void main() {
  test(
    'ignores reports without active progression and rejects incomplete passes',
    () {
      final context = TunerVmContext();
      addTearDown(context.dispose);
      final appliedBpms = <int>[];
      final controller = SlowPracticeSessionController(
        context,
        appliedBpms.add,
      );

      controller.recordCompletedPass(null, true);
      expect(appliedBpms, isEmpty);

      context.slowPractice = SlowPracticeProgression(100);
      context.bpm = 60;
      final expected = context.activePackage.score.measures
          .expand((measure) => measure.notes)
          .where((note) => !note.isRest && !note.isTied)
          .toList();
      expect(expected, isNotEmpty);
      final cleanReport = _report(expected);

      controller.recordCompletedPass(null, true);
      controller.recordCompletedPass(cleanReport, false);
      controller.recordCompletedPass(_report(expected, score: 89.9), true);
      expect(context.slowPractice!.stage, 0);
      expect(context.slowPractice!.cleanRuns, 0);
      expect(appliedBpms, isEmpty);
    },
  );

  test('advances after three complete clean runs and reports new bpm once', () {
    final context = TunerVmContext();
    addTearDown(context.dispose);
    context.slowPractice = SlowPracticeProgression(100);
    context.bpm = 60;
    final expected = context.activePackage.score.measures
        .expand((measure) => measure.notes)
        .where((note) => !note.isRest && !note.isTied)
        .toList();
    expect(expected, isNotEmpty);
    final cleanReport = _report(expected);
    final appliedBpms = <int>[];
    final controller = SlowPracticeSessionController(context, appliedBpms.add);

    controller.recordCompletedPass(cleanReport, true);
    controller.recordCompletedPass(cleanReport, true);
    expect(context.slowPractice!.cleanRuns, 2);
    expect(context.slowPractice!.stage, 0);

    controller.recordCompletedPass(cleanReport, true);
    expect(context.slowPractice!.stage, 1);
    expect(context.slowPractice!.cleanRuns, 0);
    expect(appliedBpms, [70]);

    context.bpm = 70;
    controller.recordCompletedPass(cleanReport, true);
    expect(appliedBpms, [70]);
  });
}
