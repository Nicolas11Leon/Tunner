import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_evaluator_service.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_job.dart';

void main() {
  test(
    'background report matches synchronous aggregation for a long take',
    () async {
      const evaluator = PracticeEvaluatorService();
      final evaluations = [
        for (var i = 0; i < 2000; i++)
          evaluator.evaluateNote(
            expectedNote: HierarchicalNote(
              startTick: i * 4,
              durationTicks: 4,
              noteName: 'A4',
            ),
            detectedNoteName: 'A4',
            detectedFrequency: 440,
            detectedCents: 2,
            timingDeltaMs: 5,
          ),
      ];
      final job = practiceReportJob(
        evaluator: evaluator,
        songTitle: 'Estudio',
        instrumentName: 'Flauta',
        evaluations: evaluations,
      );
      final expected = job();
      final actual = await const IsolateHeavyComputeRunner().run(job);
      expect(actual.totalNotes, expected.totalNotes);
      expect(actual.overallScore, expected.overallScore);
      expect(actual.noteAccuracyMap, expected.noteAccuracyMap);
      expect(actual.criticalNotes, expected.criticalNotes);
    },
  );
}
