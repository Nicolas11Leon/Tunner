import '../../../practice_evaluator/domain/practice_report_job.dart';
import '../../../practice_evaluator/domain/practice_report_entity.dart';
import 'tuner_vm_context.dart';

/// Serializes report publication so trend comparisons follow session order.
class PracticeReportCoordinator {
  final TunerVmContext _ctx;
  Future<void>? _tail;
  PracticeReportCoordinator(this._ctx);

  Future<PracticeReportEntity?> generate() {
    if (_ctx.activeEvaluations.isEmpty) {
      return Future<PracticeReportEntity?>.value();
    }
    final evaluations = List.of(_ctx.activeEvaluations);
    final title = _ctx.activePackage.title;
    final instrument = _ctx.activeInstrument.name;
    final recording = _ctx.recorderController.activeRecording;
    final operation = (_tail ?? Future<void>.value()).then((_) async {
      if (_ctx.isDisposed) return null;
      try {
        final previous = _ctx.sessionHistory.isEmpty
            ? null
            : _ctx.sessionHistory.last;
        final report = await _ctx.heavyComputeRunner.run(
          practiceReportJob(
            evaluator: _ctx.evaluatorService,
            songTitle: title,
            instrumentName: instrument,
            evaluations: evaluations,
            previousSession: previous,
            recording: recording,
          ),
        );
        if (_ctx.isDisposed) return null;
        _ctx.lastReport = report;
        _ctx.addSessionReport(report);
        _ctx.notifyListeners();
        await _ctx.triggerAutoSave();
        return report;
      } catch (e) {
        _ctx.logger.warning(
          'PracticeReportCoordinator',
          'No se pudo generar el informe: $e',
        );
        return null;
      }
    });
    _tail = operation.then((_) {});
    return operation;
  }
}
