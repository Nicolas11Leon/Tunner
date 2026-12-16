import 'controllers/student_profile_session.dart';
import '../domain/tuning_session_statistics.dart';
import '../../guided_lessons/domain/i_study_plan_store.dart';
import '../../pedagogy/domain/i_practice_motivation_store.dart';
import '../../pedagogy_profiles/domain/i_student_profile_store.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:tunner/core/music_domain/score_tree.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_device_matrix_port.dart';
import '../../../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../../core/packaging/domain/i_tunner_package_codec.dart';
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../../audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../../audio_synthesizer/domain/stem_audio_synthesizer.dart';
import '../../chord_analyzer/domain/polyphonic_multitone_detector.dart';
import '../../chord_analyzer/domain/polyphonic_analysis_worker.dart';
import '../../guided_lessons/domain/guided_lesson_evaluator.dart';
import '../../instrument/domain/i_instrument_transposition_service.dart';
import '../../metronome/domain/i_metronome_service.dart';
import '../../pedagogy_report/domain/i_pedagogical_report_pdf_generator.dart';
import '../../persistence/domain/i_local_persistence_service.dart';
import '../../practice_evaluator/domain/i_practice_evaluator_service.dart';
import '../../practice_recorder/domain/i_audio_playback_service.dart';
import '../../practice_recorder/domain/i_practice_recorder_service.dart';
import '../../sheet_music/domain/score_playback_coordinator.dart';
import '../../sheet_music/domain/score_session.dart';
import '../../universal_importer/domain/i_score_parser_service.dart';
import '../../universal_importer/domain/i_omr_recognition_options_store.dart';
import '../../universal_importer/domain/omr_recognition_options.dart';
import '../../universal_importer/domain/pdf_import_options.dart';
import '../../universal_importer/domain/parsed_score_result_entity.dart';
import '../../vocal_autotune/domain/i_vocal_take_file_gateway.dart';
import '../../vocal_autotune/domain/vocal_autotune_processor.dart';
import '../domain/acoustic_echo_suppressor.dart';
import '../domain/i_pitch_detector_service.dart';
import 'controllers/tuner_audio_dsp_controller.dart';
import 'controllers/tuner_calibration_instrument_controller.dart';
import 'controllers/tuner_chord_spectral_controller.dart';
import 'controllers/tuner_metronome_practice_controller.dart';
import 'controllers/tuner_pedagogy_session_controller.dart';
import 'controllers/tuner_preferences_persistence_controller.dart';
import 'controllers/tuner_project_sync_controller.dart';
import 'controllers/tuner_score_workspace_controller.dart';
import 'controllers/tuner_vm_actions_mixin.dart';
import 'controllers/tuner_vm_base.dart';
import 'controllers/tuner_vm_context.dart';
import 'controllers/tuner_vm_getters_mixin.dart';
import 'tuner_session_ports.dart';

/// ViewModel principal orquestador del estudio interactivo.
/// Diseñado bajo Clean Architecture con Inversión de Dependencias (DIP) y
/// composición modular de controladores cohesivos bajo `controllers/`.
class TunerViewModel extends TunerVmBase
    with TunerVmGettersMixin, TunerVmActionsMixin
    implements
        IGuidedLessonSessionPort,
        IChordAnalyzerSessionPort,
        IScoreEditorSessionPort {
  static const double autoRecordRmsThreshold = 0.03;

  final TunerVmContext _ctx;
  final IOmrRecognitionOptionsStore _omrRecognitionOptionsStore;
  late final TunerAudioDspController _audioDsp;
  late final TunerChordSpectralController _chordSpectral;
  late final TunerCalibrationInstrumentController _calibrationInstrument;
  late final TunerMetronomePracticeController _metronomePractice;
  late final TunerScoreWorkspaceController _scoreWorkspace;
  late final TunerProjectSyncController _projectSync;
  late final TunerPreferencesPersistenceController _preferencesPersistence;
  late final TunerPedagogySessionController _pedagogySession;

  @override
  @protected
  TunerVmContext get vmCtx => _ctx;
  @override
  @protected
  TunerAudioDspController get audioDspCtrl => _audioDsp;
  @override
  @protected
  TunerChordSpectralController get chordSpectralCtrl => _chordSpectral;
  @override
  @protected
  TunerCalibrationInstrumentController get calibrationInstrumentCtrl =>
      _calibrationInstrument;
  @override
  @protected
  TunerMetronomePracticeController get metronomePracticeCtrl =>
      _metronomePractice;
  @override
  @protected
  TunerScoreWorkspaceController get scoreWorkspaceCtrl => _scoreWorkspace;
  @override
  @protected
  TunerProjectSyncController get projectSyncCtrl => _projectSync;
  @override
  @protected
  TunerPreferencesPersistenceController get preferencesPersistenceCtrl =>
      _preferencesPersistence;
  StudentProfileSession get studentProfileSession =>
      _pedagogySession.studentProfiles;

  @override
  @protected
  TunerPedagogySessionController get pedagogySessionCtrl => _pedagogySession;

  TunerViewModel({
    IPitchDetectorService? pitchService,
    IMetronomeService? metronomeService,
    IPracticeEvaluatorService? evaluatorService,
    IInstrumentTranspositionService? transpositionService,
    IPracticeRecorderService? recorderService,
    IAudioPlaybackService? playbackService,
    ILocalPersistenceService? persistenceService,
    IScoreParserService? scoreImporterService,
    IAudioSynthesizerService? audioSynthesizerService,
    AcousticEchoSuppressor? echoSuppressor,
    StemAudioSynthesizer? stemSynthesizer,
    IStemExportPersistenceService? exportPersistenceService,
    PolyphonicMultiToneDetector? multiToneDetector,
    IPolyphonicAnalysisWorker? polyphonicWorker,
    GuidedLessonEvaluator? guidedLessonEvaluator,
    VocalAutoTuneProcessor? autoTuneProcessor,
    IVocalTakeFileGateway? vocalTakeFileGateway,
    ISoundFontSynthesizerService? soundFontSynthesizer,
    PolyphonicVoicePool? polyphonicVoicePool,
    ScorePlaybackCoordinator? scorePlaybackCoordinator,
    ScoreSession? scoreSession,
    void Function(HierarchicalScore score, {String? scoreId, String? composer})?
    onScoreSessionUpdated,
    ITunnerPackageCodec? packageCodec,
    IHeavyComputeRunner? heavyComputeRunner,
    IPedagogicalReportPdfGenerator? pedagogicalPdfGenerator,
    IStudioAudioDeviceMatrixPort? audioDeviceMatrixService,
    bool ownsSynthesizer = false,
    IPlatformFileGateway? platformFileGateway,
    IStudyPlanStore? studyPlanStore,
    IPracticeMotivationStore? motivationStore,
    ITuningStatisticsStore? tuningStatisticsStore,
    IStudentProfileStore studentProfileStore = const NoOpStudentProfileStore(),
    IAudioTranscoderPort? audioTranscoder,
    IStudioWorkspaceFileSystem? workspaceFileSystem,
    void Function(String themeId)? onStudioThemeIdChanged,
    IStudioLogger? logger,
    Future<String> Function()? documentsDirectoryProvider,
    Future<String> Function()? recordingPathProvider,
    bool seedDefaults = false,
    IOmrRecognitionOptionsStore? omrRecognitionOptionsStore,
  }) : _omrRecognitionOptionsStore =
           omrRecognitionOptionsStore ?? InMemoryOmrRecognitionOptionsStore(),
       _ctx = TunerVmContext(
         pitchService: pitchService,
         metronomeService: metronomeService,
         evaluatorService: evaluatorService,
         transpositionService: transpositionService,
         recorderService: recorderService,
         playbackService: playbackService,
         persistenceService: persistenceService,
         scoreImporterService: scoreImporterService,
         audioSynthesizerService: audioSynthesizerService,
         echoSuppressor: echoSuppressor,
         stemSynthesizer: stemSynthesizer,
         exportPersistenceService: exportPersistenceService,
         multiToneDetector: multiToneDetector,
         polyphonicWorker: polyphonicWorker,
         guidedLessonEvaluator: guidedLessonEvaluator,
         autoTuneProcessor: autoTuneProcessor,
         vocalTakeFileGateway: vocalTakeFileGateway,
         soundFontSynthesizer: soundFontSynthesizer,
         polyphonicVoicePool: polyphonicVoicePool,
         scorePlaybackCoordinator: scorePlaybackCoordinator,
         scoreSession: scoreSession,
         onScoreSessionUpdated: onScoreSessionUpdated,
         packageCodec: packageCodec,
         heavyComputeRunner: heavyComputeRunner,
         pedagogicalPdfGenerator: pedagogicalPdfGenerator,
         audioDeviceMatrixService: audioDeviceMatrixService,
         ownsSynthesizer: ownsSynthesizer,
         platformFileGateway: platformFileGateway,
         studyPlanStore: studyPlanStore,
         motivationStore: motivationStore,
         audioTranscoder: audioTranscoder,
         workspaceFileSystem: workspaceFileSystem,
         onStudioThemeIdChanged: onStudioThemeIdChanged,
         logger: logger,
         recordingPathProvider: recordingPathProvider,
         shouldSeedDefaults: seedDefaults,
       ) {
    _audioDsp = TunerAudioDspController(
      _ctx,
      tuningStatisticsStore ?? MemoryTuningStatisticsStore(),
    );
    _chordSpectral = TunerChordSpectralController(_ctx);
    _calibrationInstrument = TunerCalibrationInstrumentController(_ctx);
    _metronomePractice = TunerMetronomePracticeController(_ctx);
    _scoreWorkspace = TunerScoreWorkspaceController(_ctx);
    _projectSync = TunerProjectSyncController(_ctx);
    _preferencesPersistence = TunerPreferencesPersistenceController(_ctx);
    _pedagogySession = TunerPedagogySessionController(
      _ctx,
      studentProfileStore,
    );

    _wireContextCallbacks();
    _audioDsp.initListeners();
    _calibrationInstrument.syncInstrumentAcousticFilter();
    if (_ctx.shouldSeedDefaults) {
      _preferencesPersistence.seedDefaultWorkspaceIfEmpty();
    }
    unawaited(loadPersistedState());
  }

  void _wireContextCallbacks() {
    _ctx.onNotifyListeners = () => super.notifyListeners();
    _ctx.onAutoSave = _preferencesPersistence.triggerAutoSave;
    _ctx.onUpdateTelemetry = _audioDsp.updateTelemetry;
    _ctx.onPublishPitchTelemetry = _audioDsp.publishPitchTelemetry;
    _ctx.onPublishChordTelemetry = _audioDsp.publishChordTelemetry;
    _ctx.onPublishSpectrumTelemetry = _audioDsp.publishSpectrumTelemetry;
    _ctx.onRecalculatePitchForActiveTemperament =
        _audioDsp.recalculatePitchForActiveTemperament;
    _ctx.onToggleRecording = _audioDsp.toggleRecording;
    _ctx.onRefreshDronePlayback = _calibrationInstrument.refreshDronePlayback;
    _ctx.onSyncInstrumentAcousticFilter =
        _calibrationInstrument.syncInstrumentAcousticFilter;
    _ctx.onToggleDrone = _calibrationInstrument.toggleDrone;
    _ctx.onEvaluateSmartInstrumentFromPitch =
        _calibrationInstrument.evaluateSmartInstrumentFromPitch;
    _ctx.onMetronomeSubTick = _metronomePractice.handleMetronomeSubTick;
    _ctx.onToggleMetronome = _metronomePractice.toggleMetronome;
    _ctx.onValidatePerformance = _metronomePractice.validatePerformance;
    _ctx.onRhythmPitchFrame = _metronomePractice.handleRhythmPitchFrame;
    _ctx.onUpdateExpectedNoteForTick =
        _metronomePractice.updateExpectedNoteForTick;
    _ctx.onCommitActiveScoreMutation =
        _scoreWorkspace.commitActiveScoreMutation;
    _ctx.onSyncActivePackageToScoreSession =
        _scoreWorkspace.syncActivePackageToScoreSession;
    _ctx.onLoadSongPackage = _scoreWorkspace.loadSongPackage;
    _ctx.onMarkLessonCompleted = _pedagogySession.markLessonCompleted;
    _ctx.onUpdateChordFromPitch = _chordSpectral.updateChordFromPitch;
    _ctx.onHandleWorkerSpectralAnalysis = (frame) => _chordSpectral
        .handleWorkerSpectralAnalysis(frame as DspSpectralAnalysisFrame);
  }

  Future<OmrRecognitionOptions> loadOmrRecognitionOptions() =>
      _omrRecognitionOptionsStore.loadActive();

  Future<void> saveOmrRecognitionOptions(OmrRecognitionOptions options) =>
      _omrRecognitionOptionsStore.save(options.sanitized());

  Future<ParsedScoreResult?> importScoreWithReview(
    Uint8List bytes,
    String fileName, {
    PdfImportOptions? pdfOptions,
    Future<ParsedScoreResult?> Function(ParsedScoreResult)? beforeCommit,
  }) => _scoreWorkspace.importScoreFromBytes(
    bytes,
    fileName,
    pdfOptions: pdfOptions,
    beforeCommit: beforeCommit,
  );

  @override
  void notifyListeners() {
    if (!_ctx.isDisposed) {
      super.notifyListeners();
    }
  }

  Future<List<TuningSessionStatistics>> loadTuningStatistics() =>
      _audioDsp.statisticsStore.load();

  @override
  void dispose() {
    unawaited(_audioDsp.finishStatistics());
    _ctx.dispose();
    super.dispose();
  }
}
