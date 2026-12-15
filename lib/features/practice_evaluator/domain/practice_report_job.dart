import '../../practice_recorder/domain/practice_recording_entity.dart';
import 'i_practice_evaluator_service.dart';
import 'note_evaluation_entity.dart';
import 'practice_report_entity.dart';

/// Captures only data and the evaluator, never the UI controller.
PracticeReportEntity Function() practiceReportJob({
  required IPracticeEvaluatorService evaluator,
  required String songTitle,
  required String instrumentName,
  required List<NoteEvaluationEntity> evaluations,
  PracticeReportEntity? previousSession,
  PracticeRecordingEntity? recording,
}) =>
    () => evaluator.generateReport(
      songTitle: songTitle,
      instrumentName: instrumentName,
      evaluations: evaluations,
      previousSession: previousSession,
      recording: recording,
    );
