import '../../../practice_evaluator/domain/practice_report_entity.dart';
import 'tuner_vm_context.dart';

/// Evalúa una pasada completa en el límite de la obra.
class SlowPracticeSessionController {
  final TunerVmContext _ctx;
  final void Function(int) _updateBpm;
  SlowPracticeSessionController(this._ctx, this._updateBpm);

  void recordCompletedPass(PracticeReportEntity? report, bool valid) {
    final progression = _ctx.slowPractice;
    if (progression == null) return;
    final expected = _ctx.activePackage.score.measures
        .expand((measure) => measure.notes)
        .where((note) => !note.isRest && !note.isTied)
        .toList();
    final observed = <Object, int>{};
    if (report != null) {
      for (final evaluation in report.evaluations) {
        observed.update(
          evaluation.expectedNote,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    var allObserved = true;
    for (final note in expected) {
      final count = observed[note] ?? 0;
      if (count == 0) {
        allObserved = false;
        break;
      }
      observed[note] = count - 1;
    }
    final clean =
        valid &&
        expected.isNotEmpty &&
        allObserved &&
        report != null &&
        report.totalNotes > 0 &&
        report.hitNotes == report.totalNotes &&
        report.overallScore >= 90;
    final nextBpm = progression.recordRun(clean: clean);
    if (nextBpm != _ctx.bpm) _updateBpm(nextBpm);
  }
}
