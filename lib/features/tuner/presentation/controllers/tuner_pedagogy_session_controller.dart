import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:tunner/core/music_domain/score_tree.dart';

import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../ear_training/domain/ear_training_exercise.dart';
import '../../../ear_training/domain/musical_interval.dart';
import '../../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../guided_lessons/domain/task_taxonomy_code.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../../practice_evaluator/domain/practice_report_entity.dart';
import '../../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../../practice_recorder/domain/offline_practice_take_analyzer.dart';
import '../../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../../vocal_autotune/domain/vocal_score_converter.dart';
import 'tuner_calibration_and_drone_helper.dart';
import 'tuner_vm_context.dart';
import 'student_profile_session.dart';
import '../../../pedagogy_profiles/domain/i_student_profile_store.dart';

/// Controlador cohesivo responsable de perfiles pedagógicos, tareas guiadas,
/// repetición espaciada Ebbinghaus, modo Minus-One y Auto-Tune vocal.
class TunerPedagogySessionController {
  final TunerVmContext _ctx;

  final StudentProfileSession studentProfiles;

  TunerPedagogySessionController(
    this._ctx, [
    IStudentProfileStore store = const NoOpStudentProfileStore(),
  ]) : studentProfiles = StudentProfileSession(_ctx, store) {
    _ctx.onStudentProfilesLoad = studentProfiles.load;
    _ctx.onStudentProfilesSave = studentProfiles.persist;
  }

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

  /// Procesa un soltado sobre Vocal AutoTune (`audioFile`, `mediaClip` o `tuningPreset`):
  /// ingesta la toma vocal fuera del hilo UI, la agrega a la sesión multitrack y
  /// ejecuta corrección tonal/formantes.
  Future<StudioDropExecutionResult> handleVocalAutotuneDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    if (payload.kind == StudioDragPayloadKind.tuningPreset) {
      if (payload.referenceHz != null) {
        _ctx.referencePitch = payload.referenceHz!.clamp(415.0, 466.0);
      }
      if (!_ctx.vocalPedagogyController.isAutoTuneActive) {
        _ctx.vocalPedagogyController.toggleAutoTune();
      }
      _ctx.notifyListeners();
      return StudioDropExecutionResult.ok(
        'Referencia "${payload.title}" aplicada en Vocal AutoTune.',
        undoLabel: 'Deshacer preset AutoTune',
      );
    }

    final take = await _ingestTakeFromDropPayload(payload);
    if (take == null) {
      return StudioDropExecutionResult.failure(
        'No se pudo cargar la toma vocal "${payload.title}" en AutoTune.',
      );
    }

    if (!_ctx.vocalPedagogyController.isAutoTuneActive) {
      _ctx.vocalPedagogyController.toggleAutoTune();
    }

    PracticeTakeEntity? tunedTake;
    if (take.pitchTrack.isNotEmpty) {
      tunedTake = await applyAutoTuneToRecordingTake(take.id);
    }

    _ctx.notifyListeners();
    final tunedSuffix = tunedTake != null
        ? ' y procesada con AutoTune (${take.pitchTrack.length} muestras)'
        : '';
    return StudioDropExecutionResult.ok(
      'Toma vocal "${take.name}" cargada en Vocal AutoTune$tunedSuffix.',
      undoLabel: 'Deshacer carga vocal',
    );
  }

  /// Procesa un soltado sobre Practice Evaluator (`audioFile` o `mediaClip`):
  /// analiza la toma vocal fuera del hilo UI y genera un [PracticeReportEntity]
  /// evaluando afinación contra la partitura activa.
  Future<({PracticeReportEntity? report, StudioDropExecutionResult result})>
  handlePracticeEvaluatorDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final take = await _ingestTakeFromDropPayload(payload);
    if (take == null) {
      return (
        report: null,
        result: StudioDropExecutionResult.failure(
          'No se pudo analizar la toma "${payload.title}" en el evaluador.',
        ),
      );
    }

    final report = _evaluateTakeAgainstActiveScore(take);
    _ctx.lastReport = report;
    _ctx.addSessionReport(report);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();

    return (
      report: report,
      result: StudioDropExecutionResult.ok(
        'Toma "${take.name}" evaluada: ${report.overallScore.toStringAsFixed(1)}% (Grado ${report.grade.letter}).',
        undoLabel: 'Deshacer evaluación',
      ),
    );
  }

  Future<PracticeTakeEntity?> _ingestTakeFromDropPayload(
    StudioDragPayload payload,
  ) async {
    final existingId = payload.metadata['takeId'] as String? ?? payload.id;
    for (final existing in _ctx.recorderController.multiTrackSession.takes) {
      if (existing.id == existingId) {
        return existing;
      }
    }

    Uint8List? bytes = payload.hasBinaryContent ? payload.bytes : null;
    if (bytes == null && _ctx.workspaceFileSystem != null) {
      final relativePath =
          (payload.metadata['relativePath'] as String?)?.trim() ??
          payload.filePath;
      if (relativePath != null && relativePath.isNotEmpty) {
        try {
          final fsBytes = await _ctx.workspaceFileSystem!.fileSystemRepository
              .readFile(relativePath);
          if (fsBytes.isNotEmpty) {
            bytes = fsBytes;
          }
        } catch (_) {
          // Continuar con platformFileGateway si no existe en el FS virtual
        }
      }
    }
    if (bytes == null &&
        payload.hasFilePath &&
        _ctx.platformFileGateway is IStudioFileBytesReader) {
      try {
        final reader = _ctx.platformFileGateway as IStudioFileBytesReader;
        bytes = await reader.readFileBytes(payload.filePath!);
      } catch (e) {
        _ctx.logger.warning(
          'TunerPedagogySessionController',
          'Error leyendo audio para toma vocal "${payload.filePath}": $e',
        );
      }
    }

    final takeId =
        'take_drop_${DateTime.now().microsecondsSinceEpoch}_${payload.id}';
    final takeName = payload.title;
    final filePath = payload.filePath ?? '';

    if (bytes != null && bytes.isNotEmpty) {
      Uint8List wavBytes = bytes;
      final ext = payload.resolvedExtension ?? '';
      if (ext.isNotEmpty &&
          _ctx.audioTranscoder.isSupportedCompressedExtension(ext)) {
        final transcoded = await _ctx.audioTranscoder.transcodeToWav16BitPcm(
          bytes,
          fileExtension: ext,
        );
        if (transcoded != null && transcoded.isNotEmpty) {
          wavBytes = transcoded;
        }
      }

      final referenceHz = _ctx.referencePitch;
      try {
        final analyzed = await Isolate.run(
          () => _analyzeTakeWavInIsolate(
            wavBytes: wavBytes,
            takeId: takeId,
            takeName: takeName,
            filePath: filePath,
            referenceHz: referenceHz,
          ),
        );
        _ctx.recorderController.addPracticeTake(analyzed);
        return analyzed;
      } catch (_) {
        // Fallback determinista cuando el buffer no es WAV válido
      }
    }

    final durationMs = (payload.metadata['durationMs'] as int?) ?? 4000;
    final fallbackTake = PracticeTakeEntity(
      id: takeId,
      name: takeName,
      timestamp: DateTime.now(),
      duration: Duration(milliseconds: durationMs > 0 ? durationMs : 4000),
      filePath: filePath,
      pitchTrack: const <TimedPitchSample>[],
    );
    _ctx.recorderController.addPracticeTake(fallbackTake);
    return fallbackTake;
  }

  static PracticeTakeEntity _analyzeTakeWavInIsolate({
    required Uint8List wavBytes,
    required String takeId,
    required String takeName,
    required String filePath,
    required double referenceHz,
  }) {
    final analyzer = OfflinePracticeTakeAnalyzer(a4ReferenceHz: referenceHz);
    return analyzer.analyzeWavBytes(
      wavBytes,
      takeId: takeId,
      takeName: takeName,
      filePath: filePath,
    );
  }

  PracticeReportEntity _evaluateTakeAgainstActiveScore(
    PracticeTakeEntity take,
  ) {
    final expectedNotes = <HierarchicalNote>[
      for (final measure in _ctx.activePackage.score.measures)
        for (final note in measure.notes)
          if (!note.isRest && note.noteName != '--') note,
    ];
    final voicedSamples = take.pitchTrack
        .where((s) => !s.isSilent && s.frequencyHz > 0.0)
        .toList(growable: false);

    final evaluations = <NoteEvaluationEntity>[];
    if (expectedNotes.isNotEmpty && voicedSamples.isNotEmpty) {
      for (var i = 0; i < expectedNotes.length; i++) {
        final sampleIndex = ((i * voicedSamples.length) ~/ expectedNotes.length)
            .clamp(0, voicedSamples.length - 1);
        final sample = voicedSamples[sampleIndex];
        evaluations.add(
          _ctx.evaluatorService.evaluateNote(
            expectedNote: expectedNotes[i],
            detectedNoteName: sample.targetNoteName,
            detectedFrequency: sample.frequencyHz,
            detectedCents: sample.centsDeviation,
            timingDeltaMs: 0,
            toleranceCents: _ctx.centsTolerance,
          ),
        );
      }
    } else if (voicedSamples.isNotEmpty) {
      for (var i = 0; i < voicedSamples.length; i++) {
        final sample = voicedSamples[i];
        evaluations.add(
          _ctx.evaluatorService.evaluateNote(
            expectedNote: HierarchicalNote(
              startTick: i * 4,
              durationTicks: 4,
              noteName: sample.targetNoteName,
            ),
            detectedNoteName: sample.targetNoteName,
            detectedFrequency: sample.frequencyHz,
            detectedCents: sample.centsDeviation,
            timingDeltaMs: 0,
            toleranceCents: _ctx.centsTolerance,
          ),
        );
      }
    }

    return _ctx.evaluatorService.generateReport(
      songTitle: take.name,
      instrumentName: _ctx.activeInstrument.name,
      evaluations: evaluations,
      previousSession: _ctx.lastReport,
    );
  }
}
