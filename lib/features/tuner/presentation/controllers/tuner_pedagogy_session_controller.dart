import 'dart:async';

import '../../../ear_training/domain/ear_training_exercise.dart';
import '../../../ear_training/domain/musical_interval.dart';
import '../../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../guided_lessons/domain/task_taxonomy_code.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../../vocal_autotune/domain/vocal_score_converter.dart';
import 'tuner_calibration_and_drone_helper.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable de perfiles pedagógicos, tareas guiadas,
/// repetición espaciada Ebbinghaus, modo Minus-One y Auto-Tune vocal.
class TunerPedagogySessionController {
  final TunerVmContext _ctx;

  TunerPedagogySessionController(this._ctx);

  void setLearnerProfileType(LearnerProfileType type) {
    switch (type) {
      case LearnerProfileType.childPlayful:
        _ctx.learnerProfile = LearnerProfileEntity.child();
        _ctx.isSmartWaitEnabled = true;
        break;
      case LearnerProfileType.adultDeliberate:
        _ctx.learnerProfile = LearnerProfileEntity.adult();
        _ctx.isSmartWaitEnabled = true;
        break;
      case LearnerProfileType.conservatoryMastery:
        _ctx.learnerProfile = LearnerProfileEntity.conservatory();
        _ctx.isSmartWaitEnabled = false;
        break;
      case LearnerProfileType.custom:
        _ctx.learnerProfile = _ctx.learnerProfile.copyWith(
          type: LearnerProfileType.custom,
        );
        break;
    }
    _ctx.consecutiveSuccesses = 0;
    _ctx.consecutiveErrors = 0;
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void updateLearnerProfile(LearnerProfileEntity profile) {
    _ctx.learnerProfile = profile;
    _ctx.isSmartWaitEnabled = profile.enableSmartWait;
    _ctx.consecutiveSuccesses = 0;
    _ctx.consecutiveErrors = 0;
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void recordEarTrainingAnswer(
    MusicalInterval targetInterval,
    EarTrainingAnswerResult result,
  ) {
    final itemId = TunerCalibrationAndDroneHelper.mapIntervalToEbbinghausId(
      targetInterval,
    );
    if (_ctx.ebbinghausEngine.getItem(itemId) != null) {
      _ctx.ebbinghausEngine.submitAnswer(
        itemId,
        isCorrect: result.isCorrect,
        centsError: result.centsDeviation,
        responseTimeSeconds: (result.responseTimeMs / 1000.0).clamp(0.1, 30.0),
      );
      unawaited(_ctx.triggerAutoSave());
      _ctx.notifyListeners();
    }
  }

  void startPedagogicalTask(PedagogicalTaskEntity task) {
    _ctx.activePedagogicalTask = task;
    _ctx.taskStatuses[task.code.formatted] =
        TaskCompletionStatus.inProgress.name;
    if (task.code.domain == TaskDomain.rhythm) {
      _ctx.isPracticeMode = true;
    } else if (task.steps.isNotEmpty) {
      _ctx.vocalPedagogyController.adaptActiveLessonToInstrument(
        _ctx.activeInstrument,
        toleranceCents: task.steps.first.toleranceCents,
      );
    }
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void markLessonCompleted(String lessonId) {
    if (!_ctx.completedLessonIds.contains(lessonId)) {
      _ctx.completedLessonIds.add(lessonId);
    }
    if (_ctx.activePedagogicalTask != null) {
      _ctx.taskStatuses[_ctx.activePedagogicalTask!.code.formatted] =
          TaskCompletionStatus.completed.name;
    }
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  Future<PracticeTakeEntity?> applyAutoTuneToRecordingTake(
    String takeId,
  ) async {
    final res = await _ctx.vocalPedagogyController.applyAutoTuneToRecordingTake(
      session: _ctx.recorderController.multiTrackSession,
      takeId: takeId,
    );
    if (res == null) return null;
    _ctx.recorderController.setMultiTrackSession(res.session);
    _ctx.notifyListeners();
    await _ctx.triggerAutoSave();
    return res.tunedTake;
  }

  VocalScoreConversionResult? convertActiveRecordingToScorePackage({
    String? takeId,
    bool preferCorrectedPitch = true,
    bool autoLoadAsActivePackage = true,
  }) {
    final result = _ctx.vocalPedagogyController
        .convertActiveRecordingToScorePackage(
          session: _ctx.recorderController.multiTrackSession,
          currentPitchTrack: _ctx.recorderController.rawCurrentPitchTrack,
          bpm: _ctx.bpm,
          timeSignature: _ctx.currentMeasureTimeSignature,
          takeId: takeId,
          preferCorrectedPitch: preferCorrectedPitch,
        );
    if (result == null) return null;

    if (autoLoadAsActivePackage) {
      _ctx.scoreEditorController.recordUndoSnapshot(_ctx.activePackage);
      _ctx.activePackage = result.package;
      _ctx.currentMeasureIndex = 0;
      _ctx.currentSubTick = -1;
      _ctx.measureHistory.clear();
    }

    _ctx.notifyListeners();
    return result;
  }

  void snapActiveScoreToScale({int? rootKey, VocalScaleType? scaleType}) {
    _ctx.scoreEditorController.recordUndoSnapshot(_ctx.activePackage);
    _ctx.activePackage = _ctx.vocalPedagogyController.snapActiveScoreToScale(
      activePackage: _ctx.activePackage,
      rootKey: rootKey,
      scaleType: scaleType,
    );
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleMinusOneMode({String? targetTrackId}) {
    _ctx.mixerConsole = _ctx.vocalPedagogyController.toggleMinusOneMode(
      activePackage: _ctx.activePackage,
      activeInstrument: _ctx.activeInstrument,
      mixerConsole: _ctx.mixerConsole,
      targetTrackId: targetTrackId,
    );
    _ctx.notifyListeners();
  }

  void setMinusOneUserTrack(String trackId) {
    _ctx.mixerConsole = _ctx.vocalPedagogyController.setMinusOneUserTrack(
      activePackage: _ctx.activePackage,
      mixerConsole: _ctx.mixerConsole,
      trackId: trackId,
    );
    _ctx.notifyListeners();
  }

  void setMinusOneGuideVolume(double volume) {
    final nextMixer = _ctx.vocalPedagogyController.setMinusOneGuideVolume(
      mixerConsole: _ctx.mixerConsole,
      volume: volume,
    );
    if (nextMixer != null) {
      _ctx.mixerConsole = nextMixer;
      _ctx.notifyListeners();
    }
  }
}
