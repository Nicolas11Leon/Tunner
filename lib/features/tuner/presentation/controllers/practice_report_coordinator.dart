import '../../../practice_evaluator/domain/practice_report_job.dart';
import 'tuner_vm_context.dart';

/// Serializes report publication so trend comparisons follow session order.
class PracticeReportCoordinator {
  final TunerVmContext _ctx;
  Future<void> _tail = Future<void>.value();
  PracticeReportCoordinator(this._ctx);

  Future<void> generate() {
    if (_ctx.activeEvaluations.isEmpty) return Future<void>.value();
    final evaluations = List.of(_ctx.activeEvaluations);
    final title = _ctx.activePackage.title;
    final instrument = _ctx.activeInstrument.name;
    final recording = _ctx.recorderController.activeRecording;
    final operation = _tail.then((_) async {
      if (_ctx.isDisposed) return;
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
        if (_ctx.isDisposed) return;
        _ctx.lastReport = report;
        _ctx.addSessionReport(report);
        _ctx.notifyListeners();
        await _ctx.triggerAutoSave();
      } catch (e) {
        _ctx.logger.warning(
          'PracticeReportCoordinator',
          'No se pudo generar el informe: $e',
        );
      }
    });
    _tail = operation;
    return operation;
  }
}
