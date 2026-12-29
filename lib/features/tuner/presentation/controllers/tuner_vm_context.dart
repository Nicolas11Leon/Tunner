import '../../../guided_lessons/domain/i_study_plan_store.dart';
import '../../../pedagogy/domain/i_practice_motivation_store.dart';
import '../../../pedagogy/domain/slow_practice_progression.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/music_domain/temperament_engine.dart';
import '../../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../../core/audio/domain/i_studio_audio_device_matrix_port.dart';
import '../../../../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../../core/logging/domain/i_studio_logger.dart';
import '../../../../core/packaging/domain/i_tunner_package_codec.dart';
import '../../../../core/theme/tunner_theme.dart';
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../../../audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import '../../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../../../audio_synthesizer/domain/stem_audio_synthesizer.dart';
import '../../../chord_analyzer/domain/chord_entity.dart';
import '../../../chord_analyzer/domain/chroma_vector_calculator.dart';
import '../../../chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../../../chord_analyzer/domain/polyphonic_multitone_detector.dart';
import '../../../chord_analyzer/domain/polyphonic_analysis_worker.dart';
import '../../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../../../drone/domain/harmonic_drone_config.dart';
import '../../../drone/domain/harmonic_drone_synthesizer.dart';
import '../../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../instrument/domain/i_instrument_transposition_service.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../instrument/domain/instrument_transposition_service.dart';
import '../../../instrument/domain/smart_instrument_detector.dart';
import '../../../metronome/domain/i_metronome_service.dart';
import '../../../metronome/domain/tap_tempo_engine.dart';
import '../../../metronome/domain/tap_tempo_result.dart';
import '../../../pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../../pedagogy_profiles/domain/adaptive_scaffolding_engine.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../pedagogy_report/domain/i_pedagogical_report_pdf_generator.dart';
import '../../../persistence/domain/app_user_settings_entity.dart';
import '../../../persistence/domain/i_local_persistence_service.dart';
import '../../../practice_evaluator/domain/i_practice_evaluator_service.dart';
import '../../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../../practice_evaluator/domain/practice_evaluator_service.dart';
import '../../../practice_evaluator/domain/practice_report_entity.dart';
import '../../../practice_recorder/domain/i_audio_playback_service.dart';
import '../../../practice_recorder/domain/i_practice_recorder_service.dart';
import '../../../practice_recorder/presentation/practice_recorder_controller.dart';
import '../../../project_format/domain/tunner_project_package_transfer.dart';
import '../../../score_editor/presentation/score_editor_controller.dart';
import '../../../sheet_music/domain/score_playback_coordinator.dart';
import '../../../sheet_music/domain/score_session.dart';
import '../../../sheet_music/presentation/real_sheet_music_painter.dart';
import '../../../song_library/domain/song_decomposer_service.dart';
import '../../../universal_importer/domain/i_score_parser_service.dart';
import '../../../vocal_autotune/domain/i_vocal_take_file_gateway.dart';
import '../../../vocal_autotune/domain/vocal_autotune_processor.dart';
import '../../../vocal_autotune/presentation/vocal_pedagogy_controller.dart';
import '../../../guided_lessons/domain/guided_lesson_evaluator.dart';
import '../../../workspaces/domain/workspace_type.dart';
import '../../domain/acoustic_echo_suppressor.dart';
import '../../domain/acoustic_rigor_profile.dart';
import '../../domain/i_pitch_detector_service.dart';
import '../../domain/microphone_calibration_models.dart';
import '../../domain/tuning_preset_entity.dart';
import '../acoustic_telemetry_bus.dart';
import 'tuner_calibration_and_drone_helper.dart';

/// Contexto compartido y contenedor de estado para los controladores cohesivos
/// extraídos de `TunerViewModel` (US-10).
///
/// Evita dependencias circulares entre controladores exponiendo callbacks
/// desacoplados registrados durante la composición en `TunerViewModel`.
class TunerVmContext {
  final IPitchDetectorService pitchService;
  final IMetronomeService metronomeService;
  final IPracticeEvaluatorService evaluatorService;
  final IInstrumentTranspositionService transpositionService;
  final IPracticeRecorderService recorderService;
  final IAudioPlaybackService playbackService;
  final ILocalPersistenceService persistenceService;
  final IScoreParserService scoreImporterService;
  final IAudioSynthesizerService audioSynthesizer;
  final bool ownsSynthesizer;
  final AcousticEchoSuppressor echoSuppressor;
  final IPlatformFileGateway platformFileGateway;
  final IStudyPlanStore? studyPlanStore;
  final IPracticeMotivationStore motivationStore;
  final IAudioTranscoderPort audioTranscoder;
  final ISoundFontSynthesizerService soundFontSynthesizer;
  final PolyphonicVoicePool polyphonicVoicePool;
  final ScoreSession scoreSession;
  final IHeavyComputeRunner heavyComputeRunner;
  final IStudioAudioDeviceMatrixPort? audioDeviceMatrixService;
  final IStudioWorkspaceFileSystem? workspaceFileSystem;
  final IStudioLogger logger;
  final void Function(String themeId)? onStudioThemeIdChanged;
  final bool shouldSeedDefaults;

  late final PracticeRecorderController recorderController;
  late final ScoreEditorController scoreEditorController;
  late final VocalPedagogyController vocalPedagogyController;
  late final ScorePlaybackCoordinator scorePlaybackCoordinator;

  final AcousticTelemetryBus telemetryBus = AcousticTelemetryBus();

  StreamSubscription<double>? amplitudeSubscription;
  StreamSubscription<Duration>? positionSubscription;
  StreamSubscription<Duration>? durationSubscription;
  StreamSubscription<void>? completeSubscription;

  double frequency = 0.0;
  String noteName = '--';
  double cents = 0.0;
  bool isRecording = false;
  bool isVirtualLessonInputActive = false;
  Timer? silenceTimer;
  int consecutiveSilenceChecks = 0;
  bool isDisposed = false;

  bool isMetronomePlaying = false;
  bool isAdaptiveAecEnabled = false;
  int currentSubTick = -1;
  int currentMeasureIndex = 0;
  int bpm = 75;
  bool isScorePlaybackEnabled = true;
  bool isCountingIn = false;
  int countInBeat = 0;

  final List<SongPackage> curatedLibrary =
      SongDecomposerService.getCuratedLibrary();
  late SongPackage activePackage;
  String? selectedPartId;
  int workspaceIdSequence = 0;
  final List<SongPackage> workspaceScores = [];
  final List<TuningPresetEntity> tuningPresets = [];

  HierarchicalNote? expectedNote;
  HierarchicalNote? lastEvaluatedNote;
  bool isNoteCorrect = false;
  static const int maxMeasureHistoryEntries = 256;
  static const int maxSessionHistoryEntries = 50;

  final Map<int, PlayedRecord> measureHistory = {};

  /// Añade un registro de compás limitando el tamaño máximo a [maxMeasureHistoryEntries].
  void addMeasureRecord(int key, PlayedRecord record) {
    final previous = measureHistory[key];
    measureHistory[key] = PlayedRecord(
      record.noteName,
      record.cents,
      record.isCorrect,
      isRest: record.isRest,
      timingDeltaMs: record.timingDeltaMs ?? previous?.timingDeltaMs,
      timingObservedAt: record.timingObservedAt ?? previous?.timingObservedAt,
    );
    if (measureHistory.length > maxMeasureHistoryEntries) {
      final oldestKey = measureHistory.keys.first;
      measureHistory.remove(oldestKey);
    }
  }

  InstrumentProfileEntity activeInstrument = InstrumentProfileEntity.flute;

  bool isPracticeMode = false;
  SlowPracticeProgression? slowPractice;
  bool slowPracticePreviousMode = false;
  bool slowPracticePassValid = true;
  bool isSmartWaitEnabled = false;
  final List<NoteEvaluationEntity> activeEvaluations = [];
  PracticeReportEntity? lastReport;
  final List<PracticeReportEntity> sessionHistory = [];

  /// Añade un reporte de sesión limitando el tamaño máximo a [maxSessionHistoryEntries].
  void addSessionReport(PracticeReportEntity report) {
    sessionHistory.add(report);
    if (sessionHistory.length > maxSessionHistoryEntries) {
      sessionHistory.removeAt(0);
    }
    if (report.totalNotes > 0) {
      final seeds = [
        for (final item in sessionHistory)
          if (item.totalNotes > 0) item.timestamp,
      ];
      unawaited(
        motivationStore
            .record(report.timestamp, seeds)
            .then(
              (_) => notifyListeners(),
              onError: (Object _) => notifyListeners(),
            ),
      );
    }
  }

  TunnerThemeMode themeMode = TunnerThemeMode.obsidianStudio;
  TunnerThemePalette currentPalette = TunnerThemePalette.obsidianStudio;
  String activeStudioThemeId = 'studio_oled_monochrome';
  final List<TunnerThemePalette> customPalettes = [];
  TimeSignature? customTimeSignatureOverride;
  AppDisplayMode displayMode = AppDisplayMode.essential;

  MixerConsoleEntity mixerConsole = MixerConsoleEntity.defaultSetup();
  double referencePitch = 440.0;

  final TemperamentEngine temperamentEngine = const TemperamentEngine();
  MusicalTemperament selectedTemperament =
      TemperamentEngine.allTemperaments.first;
  int temperamentRootKey = 0;
  bool anchorA4 = false;
  final HarmonicDroneSynthesizer droneSynthesizer =
      const HarmonicDroneSynthesizer();
  final TunerCalibrationAndDroneHelper calibrationAndDroneHelper =
      const TunerCalibrationAndDroneHelper();
  HarmonicDroneConfig droneConfig = const HarmonicDroneConfig();

  final PolyphonicChordRecognizer chordRecognizer = PolyphonicChordRecognizer();
  final ChromaVectorCalculator chromaCalculator =
      const ChromaVectorCalculator();
  final PolyphonicMultiToneDetector multiToneDetector;
  late final IPolyphonicAnalysisWorker polyphonicWorker;
  ChordEntity recognizedChord = ChordEntity.none;
  PolyphonicMultiToneAnalysisResult multiToneResult =
      PolyphonicMultiToneAnalysisResult.empty;
  bool isChordRecognitionActive = false;
  List<double> activeChromaVector = List<double>.filled(12, 0.0);
  TimbreAnalysisResult activeTimbreAnalysis = TimbreAnalysisResult.empty;
  double effectiveSampleRateHz = 44100.0;
  bool hasWorkerSpectralTelemetry = false;
  int timbreAsyncGeneration = 0;
  bool isComputingTimbreAsync = false;
  List<double>? latestAudioSamples;
  double lastClarity = 0.0;
  final List<ChordEntity> chordHistory = [];

  final TapTempoEngine tapTempoEngine = TapTempoEngine();
  final HarmonicSeriesAnalyzer harmonicAnalyzer =
      const HarmonicSeriesAnalyzer();
  int pendingFirstAttackTick = -1;
  int pendingInTuneTicks = 0;
  double pendingLastFreq = 0.0;
  double pendingLastCents = 0.0;
  String pendingLastNoteName = '--';
  TapTempoResult? lastTapTempoResult;

  LearnerProfileEntity learnerProfile = LearnerProfileEntity.adult();
  final AdaptiveScaffoldingEngine scaffoldingEngine =
      const AdaptiveScaffoldingEngine();
  final EbbinghausSpacedRepetitionEngine ebbinghausEngine =
      EbbinghausSpacedRepetitionEngine();
  final Map<String, String> taskStatuses = {};
  final List<String> completedLessonIds = [];
  PedagogicalTaskEntity? activePedagogicalTask;
  int consecutiveSuccesses = 0;
  int consecutiveErrors = 0;
  PedagogicalDiagnosticResult? lastPedagogicalDiagnostic;

  WorkspaceType activeWorkspace = WorkspaceType.learning;
  WorkspaceConfigurationEntity workspaceConfiguration =
      WorkspaceConfigurationEntity.defaultFor(WorkspaceType.learning);
  String dspEngineName = 'Tartini DSP 2.1';
  int targetRenderFps = 60;
  double centsPrecision = 0.1;

  void Function(HierarchicalScore score, {String? scoreId, String? composer})?
  onScoreSessionUpdated;
  bool isApplyingRemoteScoreSync = false;
  int? selectedScoreNoteIndex;

  ITunnerPackageCodec packageCodec;
  static const TunnerProjectPackageTransfer packageTransfer =
      TunnerProjectPackageTransfer();

  String? lastImportError;
  bool isImportingFile = false;
  String? lastCaptureErrorMessage;

  MicrophoneCalibrationProfile micProfile =
      const MicrophoneCalibrationProfile();
  double currentMicRmsLevel = 0.0;
  bool isCalibratingNoiseFloor = false;
  List<String> availableAudioDevices = [];
  NoiseProfileReport? lastNoiseReport;

  bool isInstrumentIsolationActive = true;
  AcousticRigorProfile acousticRigorProfile = const AcousticRigorProfile();

  final SmartInstrumentDetector smartInstrumentDetector =
      SmartInstrumentDetector();
  bool isSmartInstrumentTuningActive = false;
  bool autoSwitchInstrumentEnabled = false;
  SmartInstrumentMatch? lastDetectedMatch;

  Timer? bpmRampTimer;
  bool isBpmRampActive = false;
  bool isWarmupActive = false;
  Timer? warmupTimer;
  int warmupRemainingSeconds = 0;
  int warmupStepIndex = 0;
  bool isAutoRecordArmed = false;

  // Callbacks cruzados registrados por TunerViewModel para DAG acíclico
  VoidCallback? onNotifyListeners;
  Future<void> Function()? onAutoSave;
  Future<void> Function()? onStudentProfilesLoad;
  Future<void> Function()? onStudentProfilesSave;
  void Function({bool immediate})? onUpdateTelemetry;
  void Function({bool immediate})? onPublishPitchTelemetry;
  void Function({bool immediate})? onPublishChordTelemetry;
  void Function(
    List<double> samples, {
    required double sampleRateHz,
    required TimbreAnalysisResult timbreAnalysis,
  })?
  onPublishSpectrumTelemetry;
  Future<void> Function()? onRefreshDronePlayback;
  VoidCallback? onSyncInstrumentAcousticFilter;
  VoidCallback? onRecalculatePitchForActiveTemperament;
  VoidCallback? onCommitActiveScoreMutation;
  VoidCallback? onSyncActivePackageToScoreSession;
  void Function(SongPackage package)? onLoadSongPackage;
  void Function(String lessonId)? onMarkLessonCompleted;
  Future<void> Function()? onToggleRecording;
  Future<void> Function()? onToggleDrone;
  void Function()? onToggleMetronome;
  void Function(int subTick)? onMetronomeSubTick;
  void Function(int tick)? onUpdateExpectedNoteForTick;
  void Function()? onValidatePerformance;
  void Function()? onRhythmPitchFrame;
  void Function(double pitch)? onEvaluateSmartInstrumentFromPitch;
  void Function(double pitchHz)? onUpdateChordFromPitch;
  void Function(dynamic frame)? onHandleWorkerSpectralAnalysis;

  TunerVmContext({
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
    this.onScoreSessionUpdated,
    ITunnerPackageCodec? packageCodec,
    IHeavyComputeRunner? heavyComputeRunner,
    IPedagogicalReportPdfGenerator? pedagogicalPdfGenerator,
    this.audioDeviceMatrixService,
    this.ownsSynthesizer = false,
    IPlatformFileGateway? platformFileGateway,
    this.studyPlanStore,
    IPracticeMotivationStore? motivationStore,
    IAudioTranscoderPort? audioTranscoder,
    this.workspaceFileSystem,
    this.onStudioThemeIdChanged,
    IStudioLogger? logger,
    Future<String> Function()? recordingPathProvider,
    this.shouldSeedDefaults = false,
  }) : pitchService = pitchService ?? NoOpPitchDetectorService(),
       metronomeService = metronomeService ?? NoOpMetronomeService(),
       evaluatorService = evaluatorService ?? const PracticeEvaluatorService(),
       transpositionService =
           transpositionService ?? const InstrumentTranspositionService(),
       recorderService = recorderService ?? const NoOpPracticeRecorderService(),
       playbackService = playbackService ?? const NoOpAudioPlaybackService(),
       persistenceService =
           persistenceService ?? InMemoryLocalPersistenceService(),
       scoreImporterService =
           scoreImporterService ?? const NoOpScoreParserService(),
       audioSynthesizer =
           audioSynthesizerService ?? const NoOpAudioSynthesizerService(),
       echoSuppressor = echoSuppressor ?? AcousticEchoSuppressor(),
       platformFileGateway =
           platformFileGateway ?? const NoOpPlatformFileGateway(),
       motivationStore = motivationStore ?? MemoryPracticeMotivationStore(),
       audioTranscoder = audioTranscoder ?? const NoOpAudioTranscoderPort(),
       multiToneDetector = multiToneDetector ?? PolyphonicMultiToneDetector(),
       soundFontSynthesizer =
           soundFontSynthesizer ?? const NoOpSoundFontSynthesizerService(),
       polyphonicVoicePool = polyphonicVoicePool ?? PolyphonicVoicePool(),
       scoreSession = scoreSession ?? ScoreSession(),
       packageCodec = packageCodec ?? const NoOpTunnerPackageCodec(),
       heavyComputeRunner =
           heavyComputeRunner ?? const InlineHeavyComputeRunner(),
       logger = logger ?? const NoOpStudioLogger() {
    this.polyphonicWorker =
        polyphonicWorker ??
        InlinePolyphonicAnalysisWorker(this.multiToneDetector);
    activePackage = curatedLibrary.first;
    bpm = activePackage.defaultBpm;
    recorderController = PracticeRecorderController(
      recorderService: this.recorderService,
      playbackService: this.playbackService,
      persistenceService: this.persistenceService,
      platformFileGateway: this.platformFileGateway,
      initialTitle: activePackage.title,
      initialBpm: bpm,
      onNotify: notifyListeners,
      onAutoSave: () => onAutoSave?.call() ?? Future<void>.value(),
      recordingPathProvider: recordingPathProvider,
      heavyComputeRunner: this.heavyComputeRunner,
      logger: this.logger,
    );
    scoreEditorController = ScoreEditorController(
      audioSynthesizer: audioSynthesizer,
      scoreImporterService: this.scoreImporterService,
      stemSynthesizer: stemSynthesizer ?? const StemAudioSynthesizer(),
      exportPersistenceService:
          exportPersistenceService ?? const NoOpStemExportPersistenceService(),
      logger: this.logger,
      onNotify: notifyListeners,
      heavyComputeRunner: this.heavyComputeRunner,
      pedagogicalPdfGenerator: pedagogicalPdfGenerator,
    );
    vocalPedagogyController = VocalPedagogyController(
      guidedLessonEvaluator: guidedLessonEvaluator ?? GuidedLessonEvaluator(),
      autoTuneProcessor: autoTuneProcessor ?? VocalAutoTuneProcessor(),
      vocalTakeFileGateway:
          vocalTakeFileGateway ?? const NoOpVocalTakeFileGateway(),
      heavyComputeRunner: this.heavyComputeRunner,
      logger: this.logger,
      onNotify: notifyListeners,
      onAutoSave: () => onAutoSave?.call() ?? Future<void>.value(),
    );
    vocalPedagogyController.onLessonCompleted = (lessonId) =>
        onMarkLessonCompleted?.call(lessonId);
    this.scorePlaybackCoordinator =
        scorePlaybackCoordinator ??
        ScorePlaybackCoordinator(
          voicePool: this.polyphonicVoicePool,
          initialBpm: bpm.toDouble(),
        );
    final visualClock = this.metronomeService;
    if (visualClock is IMetronomeVisualClock) {
      this.scorePlaybackCoordinator.externalSubTick = () {
        if (!isMetronomePlaying || isCountingIn || currentSubTick < 0) {
          return null;
        }
        if (isSmartWaitEnabled &&
            isPracticeMode &&
            expectedNote != null &&
            !expectedNote!.isRest &&
            expectedNote!.noteName != '--' &&
            !isNoteCorrect) {
          return null;
        }
        return (visualClock as IMetronomeVisualClock).currentSubTickPosition;
      };
    }
    mixerConsole = MixerConsoleEntity(
      metronomeTrack: mixerConsole.metronomeTrack,
      stems: activePackage.tracks,
    );
  }

  void notifyListeners() {
    if (!isDisposed) {
      onNotifyListeners?.call();
    }
  }

  Future<void> triggerAutoSave() => onAutoSave?.call() ?? Future<void>.value();

  double get effectiveSampleRateHzValue => effectiveSampleRateHz > 0.0
      ? effectiveSampleRateHz
      : pitchService.effectiveSampleRate.toDouble();

  List<HierarchicalNote> get currentMeasureNotes =>
      (currentMeasureIndex >= 0 &&
          currentMeasureIndex < activePackage.score.measures.length)
      ? activePackage.score.measures[currentMeasureIndex].notes
      : const [];

  TimeSignature get currentMeasureTimeSignature =>
      customTimeSignatureOverride ??
      ((currentMeasureIndex >= 0 &&
              currentMeasureIndex < activePackage.score.measures.length)
          ? activePackage.score.measures[currentMeasureIndex].timeSignature
          : const TimeSignature(4, 4));

  double get centsTolerance => scaffoldingEngine.computeEffectiveTolerance(
    profile: learnerProfile,
    consecutiveSuccesses: consecutiveSuccesses,
  );

  void dispose() {
    if (isDisposed) return;
    isDisposed = true;
    polyphonicWorker.dispose();
    scorePlaybackCoordinator.dispose();
    bpmRampTimer?.cancel();
    warmupTimer?.cancel();
    silenceTimer?.cancel();
    unawaited(pitchService.stopRecording());
    unawaited(metronomeService.stop());
    if (ownsSynthesizer) {
      audioSynthesizer.dispose();
    }
    unawaited(amplitudeSubscription?.cancel());
    unawaited(positionSubscription?.cancel());
    unawaited(durationSubscription?.cancel());
    unawaited(completeSubscription?.cancel());
    recorderController.dispose();
    telemetryBus.dispose();
    recorderService.dispose();
    playbackService.dispose();
  }
}
