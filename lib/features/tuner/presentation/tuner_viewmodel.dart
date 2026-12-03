import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

import '../../../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../../pedagogy_report/domain/i_pedagogical_report_pdf_generator.dart';
import '../../../core/domain/theory/theory.dart' as theory;
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../core/file_system/domain/studio_file_type.dart';
import '../domain/tuning_preset_entity.dart';
import '../../../core/theme/tunner_theme.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import '../domain/i_pitch_detector_service.dart';
import '../../metronome/domain/tempo_entity.dart';
import '../../metronome/domain/i_metronome_service.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../song_library/domain/song_decomposer_service.dart';
import '../../practice_evaluator/domain/i_practice_evaluator_service.dart';
import '../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../practice_evaluator/domain/practice_evaluator_service.dart';
import '../../practice_evaluator/domain/practice_report_entity.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../../instrument/domain/i_instrument_transposition_service.dart';
import '../../instrument/domain/instrument_transposition_service.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../practice_recorder/domain/i_practice_recorder_service.dart';
import '../../practice_recorder/domain/i_audio_playback_service.dart';
import '../../persistence/domain/app_user_settings_entity.dart';
import '../../persistence/domain/i_local_persistence_service.dart';
import '../../universal_importer/domain/i_score_parser_service.dart';
import '../../universal_importer/domain/parsed_score_result_entity.dart';
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../sheet_music/domain/score_playback_coordinator.dart';
import '../../sheet_music/domain/score_session.dart';
import '../../transcription/domain/polyphonic_transcription_engine.dart';
import '../../exercise_generator/domain/algorithmic_exercise_generator.dart';
import 'package:tunner/core/music_domain/temperament_engine.dart';
import '../domain/acoustic_echo_suppressor.dart';
import '../domain/microphone_calibration_models.dart';
import '../domain/instrument_acoustic_filter.dart';
import '../domain/acoustic_rigor_profile.dart';
import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../drone/domain/harmonic_drone_config.dart';
import '../../ear_training/domain/ear_training_exercise.dart';
import '../../ear_training/domain/musical_interval.dart';
import '../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../guided_lessons/domain/task_taxonomy_code.dart';
import '../../pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../drone/domain/harmonic_drone_synthesizer.dart';
import '../../chord_analyzer/domain/chord_entity.dart';
import '../../chord_analyzer/domain/chroma_vector_calculator.dart';
import '../../chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../../chord_analyzer/domain/polyphonic_multitone_detector.dart';
import '../../metronome/domain/tap_tempo_engine.dart';
import '../../metronome/domain/tap_tempo_result.dart';
import '../../pedagogy_report/domain/pedagogical_report_models.dart';
import '../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../../audio_synthesizer/domain/sf2/sf2_models.dart';
import '../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../pedagogy_profiles/domain/adaptive_scaffolding_engine.dart';
import '../../workspaces/domain/workspace_type.dart';
import '../../audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import '../../audio_synthesizer/domain/stem_export_entity.dart';
import '../../audio_synthesizer/domain/stem_audio_synthesizer.dart';
import '../../guided_lessons/domain/guided_lesson_entity.dart';
import '../../guided_lessons/domain/guided_lesson_evaluator.dart';
import '../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../vocal_autotune/domain/i_vocal_take_file_gateway.dart';
import '../../vocal_autotune/domain/scale_quantizer.dart';
import '../../vocal_autotune/domain/vocal_autotune_processor.dart';
import '../../vocal_autotune/domain/vocal_score_converter.dart';
import '../../instrument/domain/smart_instrument_detector.dart';
import '../../song_library/domain/minus_one_session_entity.dart';
import '../../modular_rack/domain/port_permission_broker.dart';
import '../domain/hardware_audio_endpoint.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_synth_voice.dart';
import '../../../core/packaging/domain/i_tunner_package_codec.dart';
import '../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../../core/audio/domain/i_studio_audio_device_matrix_port.dart';
import '../../../core/audio/domain/audio_device_matrix_entity.dart';
import 'tuner_session_ports.dart';
import '../../project_format/domain/tunner_project_package_transfer.dart';
import 'acoustic_telemetry_bus.dart';
import 'tuner_acoustic_telemetry.dart';
import 'controllers/tuner_calibration_and_drone_helper.dart';
import '../../practice_recorder/presentation/practice_recorder_controller.dart';
import '../../score_editor/presentation/score_editor_controller.dart';
import '../../vocal_autotune/presentation/vocal_pedagogy_controller.dart';

/// ViewModel principal orquestador del estudio interactivo.
/// Diseñado bajo Clean Architecture con Inversión de Dependencias (DIP) y composición modular
/// de controladores cohesivos ([PracticeRecorderController], [ScoreEditorController], [VocalPedagogyController]).
class TunerViewModel extends ChangeNotifier
    implements
        IGuidedLessonSessionPort,
        IChordAnalyzerSessionPort,
        IScoreEditorSessionPort {
  final IPitchDetectorService _pitchService;
  final IMetronomeService _metronomeService;
  final IPracticeEvaluatorService _evaluatorService;
  final IInstrumentTranspositionService _transpositionService;
  final IPracticeRecorderService _recorderService;
  final IAudioPlaybackService _playbackService;
  final ILocalPersistenceService _persistenceService;
  final IScoreParserService _scoreImporterService;
  final IAudioSynthesizerService _audioSynthesizer;
  final bool _ownsSynthesizer;
  final AcousticEchoSuppressor _echoSuppressor;
  final IPlatformFileGateway _platformFileGateway;
  final IAudioTranscoderPort _audioTranscoder;
  late final PracticeRecorderController _recorderController;
  late final ScoreEditorController _scoreEditorController;
  late final VocalPedagogyController _vocalPedagogyController;

  final AcousticTelemetryBus _telemetryBus = AcousticTelemetryBus();

  StreamSubscription<double>? _amplitudeSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<void>? _completeSubscription;

  double _frequency = 0.0;
  String _noteName = "--";
  double _cents = 0.0;
  bool _isRecording = false;

  Timer? _silenceTimer;
  bool _isDisposed = false;

  bool _isMetronomePlaying = false;
  int _currentSubTick = -1;
  int _currentMeasureIndex = 0;
  int _bpm = 75;
  bool _isScorePlaybackEnabled = true;

  bool _isCountingIn = false;
  int _countInBeat = 0;

  // Catálogo de canciones descompuestas canónicas
  final List<SongPackage> _curatedLibrary =
      SongDecomposerService.getCuratedLibrary();
  late SongPackage _activePackage;

  // Documentos de trabajo de partituras (inicia vacío por defecto)
  static int _workspaceIdSequence = 0;
  final List<SongPackage> _workspaceScores = [];

  // Presets de afinación acústica personalizados (inicia vacío por defecto)
  final List<TuningPresetEntity> _tuningPresets = [];

  HierarchicalNote? _expectedNote;
  HierarchicalNote? _lastEvaluatedNote;
  bool _isNoteCorrect = false;
  final Map<int, PlayedRecord> _measureHistory = {};

  // Perfil de Instrumento y Transposición
  InstrumentProfileEntity _activeInstrument = InstrumentProfileEntity.flute;

  // Modo de Práctica Evaluada & Analítica Pedagógica
  bool _isPracticeMode = false;
  bool _isSmartWaitEnabled = false;
  final List<NoteEvaluationEntity> _activeEvaluations = [];
  PracticeReportEntity? _lastReport;
  final List<PracticeReportEntity> _sessionHistory = [];

  // Personalización Estética y de Compás Pro
  TunnerThemeMode _themeMode = TunnerThemeMode.obsidianStudio;
  TunnerThemePalette _currentPalette = TunnerThemePalette.obsidianStudio;
  String _activeStudioThemeId = 'studio_oled_monochrome';
  final void Function(String themeId)? _onStudioThemeIdChanged;
  final List<TunnerThemePalette> _customPalettes = [];
  TimeSignature? _customTimeSignatureOverride;
  AppDisplayMode _displayMode = AppDisplayMode.conservatoryPro;

  // Consola Mezcladora Multicanal
  MixerConsoleEntity _mixerConsole = MixerConsoleEntity.defaultSetup();

  // Calibración de Concierto A4 (415 Hz - 466 Hz)
  double _referencePitch = 440.0;

  // Temperamentos, Dron, Acordes, Tap Tempo y Scaffolding
  final TemperamentEngine _temperamentEngine = const TemperamentEngine();
  MusicalTemperament _selectedTemperament =
      TemperamentEngine.allTemperaments.first;
  int _temperamentRootKey = 0;
  bool _anchorA4 = false;
  final HarmonicDroneSynthesizer _droneSynthesizer =
      const HarmonicDroneSynthesizer();
  final TunerCalibrationAndDroneHelper _calibrationAndDroneHelper =
      const TunerCalibrationAndDroneHelper();
  HarmonicDroneConfig _droneConfig = const HarmonicDroneConfig();
  final PolyphonicChordRecognizer _chordRecognizer =
      PolyphonicChordRecognizer();
  final ChromaVectorCalculator _chromaCalculator =
      const ChromaVectorCalculator();
  late final PolyphonicMultiToneDetector _multiToneDetector;
  ChordEntity _recognizedChord = ChordEntity.none;
  PolyphonicMultiToneAnalysisResult _multiToneResult =
      PolyphonicMultiToneAnalysisResult.empty;
  bool _isChordRecognitionActive = false;
  List<double> _activeChromaVector = List<double>.filled(12, 0.0);
  TimbreAnalysisResult _activeTimbreAnalysis = TimbreAnalysisResult.empty;
  double _effectiveSampleRateHz = 44100.0;
  bool _hasWorkerSpectralTelemetry = false;
  int _timbreAsyncGeneration = 0;
  bool _isComputingTimbreAsync = false;
  List<double>? _latestAudioSamples;
  double _lastClarity = 0.0;
  final List<ChordEntity> _chordHistory = [];
  final TapTempoEngine _tapTempoEngine = TapTempoEngine();
  final HarmonicSeriesAnalyzer _harmonicAnalyzer =
      const HarmonicSeriesAnalyzer();
  int _pendingFirstAttackTick = -1;
  int _pendingInTuneTicks = 0;
  double _pendingLastFreq = 0.0;
  double _pendingLastCents = 0.0;
  String _pendingLastNoteName = '--';
  TapTempoResult? _lastTapTempoResult;
  LearnerProfileEntity _learnerProfile = LearnerProfileEntity.adult();
  final AdaptiveScaffoldingEngine _scaffoldingEngine =
      const AdaptiveScaffoldingEngine();
  final EbbinghausSpacedRepetitionEngine ebbinghausEngine =
      EbbinghausSpacedRepetitionEngine();
  final Map<String, String> _taskStatuses = {};
  final List<String> _completedLessonIds = [];
  PedagogicalTaskEntity? _activePedagogicalTask;
  int _consecutiveSuccesses = 0;
  int _consecutiveErrors = 0;
  PedagogicalDiagnosticResult? _lastPedagogicalDiagnostic;
  WorkspaceType _activeWorkspace = WorkspaceType.learning;
  WorkspaceConfigurationEntity _workspaceConfiguration =
      WorkspaceConfigurationEntity.defaultFor(WorkspaceType.learning);
  String _dspEngineName = 'Tartini DSP 2.1';
  int _targetRenderFps = 60;
  double _centsPrecision = 0.1;

  // Motor de Síntesis SoundFont SF2 y Timbres Acústicos
  final ISoundFontSynthesizerService _soundFontSynthesizer;

  // Motor de Síntesis Polifónica SMuFL y Coordinador de Partitura
  final PolyphonicVoicePool _polyphonicVoicePool;
  late final ScorePlaybackCoordinator _scorePlaybackCoordinator;
  final ScoreSession _scoreSession;
  void Function(HierarchicalScore score, {String? scoreId, String? composer})?
  onScoreSessionUpdated;
  bool _isApplyingRemoteScoreSync = false;
  int? _selectedScoreNoteIndex;

  // Empaquetador Canónico de Proyectos .tunner
  ITunnerPackageCodec packageCodec;

  /// Ejecutor de computo pesado (Isolate en produccion, en linea en pruebas)
  /// compartido con controladores y modales que lo requieran.
  final IHeavyComputeRunner heavyComputeRunner;

  // Helper puro de transferencia (export/import) de proyectos .tunner
  static const _packageTransfer = TunnerProjectPackageTransfer();
  final IStudioAudioDeviceMatrixPort? _audioDeviceMatrixService;
  final IStudioWorkspaceFileSystem? _workspaceFileSystem;
  final IStudioLogger _logger;

  // Diagnóstico de importación universal (US-FS-03)
  String? _lastImportError;
  bool _isImportingFile = false;
  String? _lastCaptureErrorMessage;

  // Calibración y Adaptación Acústica del Micrófono (UC-41)
  MicrophoneCalibrationProfile _micProfile =
      const MicrophoneCalibrationProfile();
  double _currentMicRmsLevel = 0.0;
  bool _isCalibratingNoiseFloor = false;
  List<String> _availableAudioDevices = [];
  NoiseProfileReport? _lastNoiseReport;

  // Aislamiento Acústico de Instrumento y Rechazo de Voz (UC-43)
  bool _isInstrumentIsolationActive = true;

  // Presets de Rigurosidad Acústica y Controles de Micrófono (UC-44)
  AcousticRigorProfile _acousticRigorProfile = const AcousticRigorProfile();

  // Reconocimiento Acústico Inteligente de Instrumentos y Adaptación Tímbrica (UC-59)
  final SmartInstrumentDetector _smartInstrumentDetector =
      SmartInstrumentDetector();
  bool _isSmartInstrumentTuningActive = false;
  bool _autoSwitchInstrumentEnabled = false;
  SmartInstrumentMatch? _lastDetectedMatch;

  // Inyección de dependencias en el constructor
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
    IStudioAudioDeviceMatrixPort? audioDeviceMatrixService,
    bool ownsSynthesizer = false,
    IPlatformFileGateway? platformFileGateway,
    IAudioTranscoderPort? audioTranscoder,
    IStudioWorkspaceFileSystem? workspaceFileSystem,
    void Function(String themeId)? onStudioThemeIdChanged,
    IStudioLogger? logger,
    Future<String> Function()? documentsDirectoryProvider,
    Future<String> Function()? recordingPathProvider,
    bool seedDefaults = false,
  }) : _shouldSeedDefaults = seedDefaults,
       _onStudioThemeIdChanged = onStudioThemeIdChanged,
       _pitchService = pitchService ?? NoOpPitchDetectorService(),
       _metronomeService = metronomeService ?? NoOpMetronomeService(),
       _evaluatorService = evaluatorService ?? const PracticeEvaluatorService(),
       _transpositionService =
           transpositionService ?? const InstrumentTranspositionService(),
       _recorderService =
           recorderService ?? const NoOpPracticeRecorderService(),
       _playbackService = playbackService ?? const NoOpAudioPlaybackService(),
       _persistenceService =
           persistenceService ?? InMemoryLocalPersistenceService(),
       _scoreImporterService =
           scoreImporterService ?? const NoOpScoreParserService(),
       _audioSynthesizer =
           audioSynthesizerService ?? const NoOpAudioSynthesizerService(),
       _ownsSynthesizer = ownsSynthesizer,
       _echoSuppressor = echoSuppressor ?? AcousticEchoSuppressor(),
       _platformFileGateway =
           platformFileGateway ?? const NoOpPlatformFileGateway(),
       _audioTranscoder = audioTranscoder ?? const NoOpAudioTranscoderPort(),
       _multiToneDetector = multiToneDetector ?? PolyphonicMultiToneDetector(),
       _soundFontSynthesizer =
           soundFontSynthesizer ?? const NoOpSoundFontSynthesizerService(),
       _polyphonicVoicePool = polyphonicVoicePool ?? PolyphonicVoicePool(),
       _scoreSession = scoreSession ?? ScoreSession(),
       packageCodec = packageCodec ?? const NoOpTunnerPackageCodec(),
       heavyComputeRunner =
           heavyComputeRunner ?? const InlineHeavyComputeRunner(),
       _audioDeviceMatrixService = audioDeviceMatrixService,
       _workspaceFileSystem = workspaceFileSystem,
       _logger = logger ?? const NoOpStudioLogger() {
    _activePackage = _curatedLibrary.first;
    _bpm = _activePackage.defaultBpm;
    _recorderController = PracticeRecorderController(
      recorderService: _recorderService,
      playbackService: _playbackService,
      persistenceService: _persistenceService,
      platformFileGateway: _platformFileGateway,
      initialTitle: _activePackage.title,
      initialBpm: _bpm,
      onNotify: notifyListeners,
      onAutoSave: _triggerAutoSave,
      recordingPathProvider: recordingPathProvider,
    );
    _scoreEditorController = ScoreEditorController(
      audioSynthesizer: _audioSynthesizer,
      scoreImporterService: _scoreImporterService,
      stemSynthesizer: stemSynthesizer ?? const StemAudioSynthesizer(),
      exportPersistenceService:
          exportPersistenceService ?? const NoOpStemExportPersistenceService(),
      logger: _logger,
      onNotify: notifyListeners,
      heavyComputeRunner: this.heavyComputeRunner,
      pedagogicalPdfGenerator: pedagogicalPdfGenerator,
    );
    _vocalPedagogyController = VocalPedagogyController(
      guidedLessonEvaluator: guidedLessonEvaluator ?? GuidedLessonEvaluator(),
      autoTuneProcessor: autoTuneProcessor ?? VocalAutoTuneProcessor(),
      vocalTakeFileGateway:
          vocalTakeFileGateway ?? const NoOpVocalTakeFileGateway(),
      heavyComputeRunner: this.heavyComputeRunner,
      logger: _logger,
      onNotify: notifyListeners,
      onAutoSave: _triggerAutoSave,
    );
    _vocalPedagogyController.onLessonCompleted = markLessonCompleted;
    _scorePlaybackCoordinator =
        scorePlaybackCoordinator ??
        ScorePlaybackCoordinator(
          voicePool: _polyphonicVoicePool,
          initialBpm: _bpm.toDouble(),
        );
    _mixerConsole = MixerConsoleEntity(
      metronomeTrack: _mixerConsole.metronomeTrack,
      stems: _activePackage.tracks,
    );
    _initListeners();
    _syncInstrumentAcousticFilter();
    if (_shouldSeedDefaults) {
      _seedDefaultWorkspaceIfEmpty();
    }
    unawaited(loadPersistedState());
  }

  final bool _shouldSeedDefaults;

  // --- Getters del Estado ---
  AcousticRigorProfile get acousticRigorProfile => _acousticRigorProfile;
  bool get isInstrumentIsolationActive => _isInstrumentIsolationActive;
  TunnerThemeMode get themeMode => _themeMode;
  TunnerThemePalette get currentPalette => _currentPalette;
  String get activeStudioThemeId => _activeStudioThemeId;
  List<TunnerThemePalette> get availablePalettes => [
    ...TunnerThemePalette.allPresets,
    ..._customPalettes,
  ];
  List<TunnerThemePalette> get customPalettes =>
      List.unmodifiable(_customPalettes);
  AppDisplayMode get displayMode => _displayMode;
  bool get isEssentialMode => _displayMode == AppDisplayMode.essential;
  ISoundFontSynthesizerService get soundFontSynthesizer =>
      _soundFontSynthesizer;
  IPlatformFileGateway get platformFileGateway => _platformFileGateway;
  IAudioTranscoderPort get audioTranscoder => _audioTranscoder;
  String? get lastImportError => _lastImportError;
  bool get isImportingFile => _isImportingFile;
  String? get lastCaptureErrorMessage => _lastCaptureErrorMessage;

  void clearCaptureErrorMessage() {
    if (_lastCaptureErrorMessage == null) return;
    _lastCaptureErrorMessage = null;
    notifyListeners();
  }

  static String _describeCaptureError(Object error) {
    if (error is MicrophonePermissionDeniedException) {
      return 'Permiso de microfono denegado. Habilitalo en la configuracion del sistema.';
    }
    if (error is TimeoutException) {
      return 'Tiempo de espera agotado al inicializar el procesador acustico DSP.';
    }
    return 'No se pudo iniciar la captura de microfono: $error';
  }

  int get activeSoundFontPatch => _soundFontSynthesizer.activePatch;
  List<Sf2Preset> get availableSoundFontPresets =>
      _soundFontSynthesizer.availablePresets;

  /// Acceso controlado al sintetizador de audio para modales interactivos.
  IAudioSynthesizerService get audioSynthesizer => _audioSynthesizer;

  /// Indica si este ViewModel es propietario del sintetizador y debe liberarlo
  /// en [dispose]. Es `false` por defecto: el sintetizador inyectado por el
  /// composition root es compartido y su ciclo de vida pertenece al root.
  bool get ownsSynthesizer => _ownsSynthesizer;

  /// Selecciona el instrumento acústico SoundFont activo.
  void selectSoundFontPatch(int patch) {
    _soundFontSynthesizer.selectPatch(patch);
    notifyListeners();
  }

  /// Sintetiza y reproduce una nota con el timbre SoundFont activo.
  Uint8List synthesizeSoundFontNote({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
  }) {
    final wavBytes = _soundFontSynthesizer.synthesizeNoteWav(
      midiPitch: midiPitch,
      durationSeconds: durationSeconds,
      velocity: velocity,
    );
    if (wavBytes.isNotEmpty) {
      unawaited(_audioSynthesizer.playPcmWav(wavBytes));
    }
    return wavBytes;
  }

  /// Actualiza y persiste el identificador del tema OLED/DAW activo para sincronizarlo
  /// con [StudioThemeController] al arrancar y al cambiar de skin.
  void setActiveStudioThemeId(String id) {
    if (_isDisposed) return;
    final normalized = id.trim();
    if (normalized.isEmpty) return;

    final lower = normalized.toLowerCase();
    final isLightSkin =
        lower.contains('light') ||
        lower.contains('ivory') ||
        lower.contains('daylight');
    final targetMode = isLightSkin
        ? TunnerThemeMode.nordicFrost
        : TunnerThemeMode.obsidianStudio;
    final targetPalette = TunnerThemePalette.fromMode(targetMode);

    if (_activeStudioThemeId == normalized &&
        _themeMode == targetMode &&
        _currentPalette.id == targetPalette.id) {
      return;
    }

    _activeStudioThemeId = normalized;
    _themeMode = targetMode;
    _currentPalette = targetPalette;
    _onStudioThemeIdChanged?.call(normalized);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Cambia el modo de visualización de interfaz (Esencial vs. Conservatorio Pro).
  void setDisplayMode(AppDisplayMode mode) {
    if (_displayMode != mode) {
      _displayMode = mode;
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  /// Alterna entre el Modo Esencial minimalista y el Modo Conservatorio Pro completo.
  void toggleDisplayMode() {
    _displayMode = _displayMode == AppDisplayMode.essential
        ? AppDisplayMode.conservatoryPro
        : AppDisplayMode.essential;
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  // Getters de Calibración de Micrófono
  MicrophoneCalibrationProfile get micProfile => _micProfile;
  double get currentMicRmsLevel => _currentMicRmsLevel;
  bool get isCalibratingNoiseFloor => _isCalibratingNoiseFloor;
  List<String> get availableAudioDevices =>
      List.unmodifiable(_availableAudioDevices);
  NoiseProfileReport? get lastNoiseReport => _lastNoiseReport;

  /// Actualiza la ganancia de entrada digital del micrófono.
  void setMicrophoneGain(double gain) {
    _micProfile = _micProfile.copyWith(digitalGain: gain.clamp(0.2, 5.0));
    _pitchService.updateCalibrationProfile(_micProfile);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Actualiza el umbral de corte del Noise Gate.
  void setNoiseGateThreshold(double threshold) {
    _micProfile = _micProfile.copyWith(
      noiseGateThreshold: threshold.clamp(0.001, 0.100),
    );
    _pitchService.updateCalibrationProfile(_micProfile);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Activa o desactiva el filtro eliminador de offset DC (DC-Blocker).
  void toggleDcBlocker(bool enabled) {
    _micProfile = _micProfile.copyWith(enableDcBlocker: enabled);
    _pitchService.updateCalibrationProfile(_micProfile);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Actualiza la lista de dispositivos físicos de captura disponibles.
  Future<void> refreshAudioDevices() async {
    _availableAudioDevices = await _pitchService.listInputDevices();
    notifyListeners();
  }

  /// Selecciona el dispositivo físico de entrada.
  Future<void> selectAudioDevice(String deviceId) async {
    await _pitchService.setInputDevice(deviceId);
    _micProfile = _micProfile.copyWith(deviceId: deviceId);
    notifyListeners();
    await _triggerAutoSave();
  }

  /// Inicia el proceso de perfilado del piso de ruido ambiental (1.6 segundos por defecto)
  /// midiendo el RMS promedio y el DC offset real de las muestras PCM capturadas.
  Future<void> calibrateAmbientNoiseFloor({
    Duration calibrationDuration = const Duration(milliseconds: 1600),
  }) async {
    if (_isCalibratingNoiseFloor || _isDisposed) return;
    _isCalibratingNoiseFloor = true;
    notifyListeners();

    try {
      final outcome = await _calibrationAndDroneHelper
          .calibrateAmbientNoiseFloor(
            pitchService: _pitchService,
            wasRecording: _isRecording,
            isDisposed: () => _isDisposed,
            latestSamplesProvider: () => _latestAudioSamples,
            calibrationDuration: calibrationDuration,
          );

      if (_isDisposed || outcome == null) return;

      _lastNoiseReport = outcome.report;
      _micProfile = _micProfile.copyWith(
        noiseGateThreshold: outcome.recommendedNoiseGate,
        measuredNoiseFloorRms: outcome.measuredNoiseFloorRms,
      );
      _pitchService.updateCalibrationProfile(_micProfile);
    } finally {
      _isCalibratingNoiseFloor = false;
      if (!_isDisposed) {
        notifyListeners();
      }
    }

    if (_isDisposed) return;
    await _triggerAutoSave();
  }

  MixerConsoleEntity get mixerConsole => _mixerConsole;
  List<SongPackage> get curatedLibrary => _curatedLibrary;
  List<SongPackage> get workspaceScores => List.unmodifiable(_workspaceScores);
  List<TuningPresetEntity> get customTuningPresets =>
      List.unmodifiable(_tuningPresets);
  SongPackage get activePackage => _activePackage;
  @override
  InstrumentProfileEntity get activeInstrument => _activeInstrument;

  // --- Smart Instrument Recognition & Acoustic Adaptation (UC-59) ---
  bool get isSmartInstrumentTuningActive => _isSmartInstrumentTuningActive;
  bool get autoSwitchInstrumentEnabled => _autoSwitchInstrumentEnabled;
  SmartInstrumentMatch? get lastDetectedMatch => _lastDetectedMatch;

  // --- Vocal Suite & Melodyne Mode (UC-60) ---
  SongPackage? get lastConvertedVocalPackage =>
      _vocalPedagogyController.lastConvertedVocalPackage;
  VocalScoreConversionResult? get lastVocalConversionResult =>
      _vocalPedagogyController.lastVocalConversionResult;

  // --- Ensamble Virtual Minus-One (UC-61) ---
  MinusOneSessionEntity? get activeMinusOneSession =>
      _vocalPedagogyController.activeMinusOneSession;
  bool get isMinusOneActive => _vocalPedagogyController.isMinusOneActive;
  String? get minusOneUserTrackId =>
      _vocalPedagogyController.activeMinusOneSession?.userTrackId;

  // --- Arbitraje de Puertos de Hardware y Seguridad Acústica (UC-62) ---
  PortPermissionBroker get portPermissionBroker =>
      _vocalPedagogyController.portPermissionBroker;
  bool get isHeadphonesConnected =>
      _vocalPedagogyController.isHeadphonesConnected;
  bool get canActivateLiveMonitoring =>
      _vocalPedagogyController.portPermissionBroker.canAuthorizeLiveMonitoring(
        isHeadphonesOrInterfaceConnected:
            _vocalPedagogyController.isHeadphonesConnected,
      );
  List<HardwareAudioEndpoint> get hardwareAudioEndpoints =>
      _vocalPedagogyController.hardwareAudioEndpoints;

  // --- Getters de Grabación & Auto-Escucha (Loopback) ---
  bool get isAudioRecording => _recorderController.isAudioRecording;
  Duration get recordingDuration => _recorderController.recordingDuration;
  List<double> get currentWaveformPeaks =>
      _recorderController.currentWaveformPeaks;
  PracticeRecordingEntity? get activeRecording =>
      _recorderController.activeRecording;
  List<PracticeRecordingEntity> get recordingHistory =>
      _recorderController.recordingHistory;
  bool get isPlayingAudio => _recorderController.isPlayingAudio;
  Duration get playbackPosition => _recorderController.playbackPosition;
  Duration get playbackDuration => _recorderController.playbackDuration;
  double get playbackSpeed => _recorderController.playbackSpeed;
  MultiTrackSessionEntity get multiTrackSession =>
      _recorderController.multiTrackSession;
  Future<void> get isInitialized => _recorderController.isInitialized;
  AcousticTelemetryBus get telemetryBus => _telemetryBus;
  ValueListenable<TunerAcousticTelemetry> get telemetryListenable =>
      _telemetryBus.snapshot;

  @override
  double get frequency => _frequency;
  @override
  String get noteName => _noteName;
  bool get hasTransposition => _activeInstrument.isTransposing;
  String get writtenNoteName {
    if (_noteName == "--" || _noteName.isEmpty) return "--";
    if (!_activeInstrument.isTransposing) return _noteName;
    return _transpositionService.getWrittenNote(_noteName, _activeInstrument);
  }

  @override
  double get cents => _cents;
  double get referencePitch => _referencePitch;
  MusicalTemperament get selectedTemperament => _selectedTemperament;
  int get temperamentRootKey => _temperamentRootKey;
  List<MusicalTemperament> get availableTemperaments =>
      TemperamentEngine.allTemperaments;
  TemperamentEngine get temperamentEngine => _temperamentEngine;
  HarmonicDroneConfig get droneConfig => _droneConfig;
  bool get isDronePlaying => _audioSynthesizer.isDroneLoopPlaying;
  @override
  ChordEntity get recognizedChord => _recognizedChord;
  @override
  PolyphonicMultiToneAnalysisResult get polyphonicAnalysisResult =>
      _multiToneResult;
  @override
  bool get isChordRecognitionActive => _isChordRecognitionActive;
  @override
  List<double> get activeChromaVector => _activeChromaVector;
  TimbreAnalysisResult get activeTimbreAnalysis => _activeTimbreAnalysis;
  double get effectiveSampleRateHz => _effectiveSampleRateHz > 0.0
      ? _effectiveSampleRateHz
      : _pitchService.effectiveSampleRate.toDouble();
  List<double>? get latestAudioSamples => _latestAudioSamples;
  double get lastClarity => _lastClarity;
  List<ChordEntity> get chordHistory => List.unmodifiable(_chordHistory);
  TapTempoResult? get lastTapTempoResult => _lastTapTempoResult;
  LearnerProfileEntity get learnerProfile => _learnerProfile;
  AdaptiveScaffoldingEngine get scaffoldingEngine => _scaffoldingEngine;
  double get centsTolerance => _scaffoldingEngine.computeEffectiveTolerance(
    profile: _learnerProfile,
    consecutiveSuccesses: _consecutiveSuccesses,
  );
  PedagogicalDiagnosticResult? get lastPedagogicalDiagnostic =>
      _lastPedagogicalDiagnostic;
  AcousticEchoSuppressor get echoSuppressor => _echoSuppressor;
  WorkspaceType get activeWorkspace => _activeWorkspace;
  WorkspaceConfigurationEntity get workspaceConfiguration =>
      _workspaceConfiguration;
  String get dspEngineName => _dspEngineName;
  int get targetRenderFps => _targetRenderFps;
  double get centsPrecision => _centsPrecision;

  /// Cambia el espacio de trabajo activo (Aprender, Componer, Producir).
  void setWorkspace(WorkspaceType workspace) {
    if (_activeWorkspace != workspace) {
      _activeWorkspace = workspace;
      if (_workspaceConfiguration.type != workspace) {
        _workspaceConfiguration = WorkspaceConfigurationEntity.defaultFor(
          workspace,
        );
      }
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  /// Actualiza y persiste la configuración de paneles visibles del Workspace activo.
  void updateWorkspaceConfiguration(WorkspaceConfigurationEntity config) {
    _workspaceConfiguration = config;
    _activeWorkspace = config.type;
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Actualiza y persiste la configuración técnica de DSP, FPS y precisión.
  void updateStudioCustomizations({
    required String dspEngineName,
    required int targetRenderFps,
    required double centsPrecision,
  }) {
    _dspEngineName = dspEngineName;
    _targetRenderFps = targetRenderFps;
    _centsPrecision = centsPrecision;
    _telemetryBus.setTargetRenderFps(targetRenderFps);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Formatea los cents según la precisión configurada (_centsPrecision).
  String formatCents(double cents) {
    final decimals = _centsPrecision <= 0.15 ? 2 : 1;
    final sign = cents >= 0 ? '+' : '';
    return '$sign${cents.toStringAsFixed(decimals)}';
  }

  /// Modifica el temperamento histórico activo (ej. Werckmeister III, Mesotónico, Justo).
  void setTemperament(String temperamentId) {
    final target = TemperamentEngine.getById(temperamentId);
    if (_selectedTemperament.id != target.id) {
      _selectedTemperament = target;
      if (_frequency > 0) {
        _recalculatePitchForActiveTemperament();
      }
      if (_audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_refreshDronePlayback());
      }
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  /// Modifica la tónica o nota raíz del temperamento (0 = Do, 1 = Do#, ..., 11 = Si).
  void setTemperamentRoot(int rootKey) {
    final normalized = (rootKey % 12 + 12) % 12;
    if (_temperamentRootKey != normalized) {
      _temperamentRootKey = normalized;
      if (_frequency > 0) {
        _recalculatePitchForActiveTemperament();
      }
      if (_audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_refreshDronePlayback());
      }
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  bool get anchorA4 => _anchorA4;

  /// Configura si la afinación con temperamentos históricos se ancla a A4=440Hz o a la tónica raíz.
  void setAnchorA4(bool value) {
    if (_anchorA4 == value) return;
    _anchorA4 = value;
    if (_frequency > 0) {
      _recalculatePitchForActiveTemperament();
    }
    notifyListeners();
  }

  void _recalculatePitchForActiveTemperament() {
    final noteEntity = NoteEntity.fromFrequency(
      _frequency,
      a4Ref: _referencePitch,
    );
    _noteName = noteEntity.name;
    if (_selectedTemperament.id == 'equal') {
      _cents = noteEntity.cents;
    } else {
      final targetFreq = _temperamentEngine.getTargetFrequency(
        midiNumber: noteEntity.midiNumber,
        temperament: _selectedTemperament,
        a4Ref: _referencePitch,
        rootKey: _temperamentRootKey,
        anchorA4: _anchorA4,
      );
      _cents = _temperamentEngine.calculateCentsDeviation(
        detectedFrequency: _frequency,
        targetFrequency: targetFreq,
      );
    }
    _publishPitchTelemetry(immediate: true);
    _updateTelemetry(immediate: true);
  }

  @override
  bool get isRecording => _isRecording;
  bool get isMetronomePlaying => _isMetronomePlaying;
  bool get isMetronomeActive => _isMetronomePlaying;
  bool get isScorePlaybackEnabled => _isScorePlaybackEnabled;
  bool get isLiveTranscriptionActive =>
      _scoreEditorController.isLiveTranscriptionActive;
  bool get isPolyphonicTranscriptionActive =>
      _scoreEditorController.isPolyphonicTranscriptionActive;
  PolyphonicTranscriptionEngine get polyphonicTranscriptionEngine =>
      _scoreEditorController.polyphonicTranscriptionEngine;

  /// Alterna el metrónomo de práctica.
  void toggleMetronome() => unawaited(startSongWithCountIn());

  /// Detiene la reproducción de la partitura si está activa.
  void stopSong() {
    _finalizePendingNoteEvaluation();
    if (_isMetronomePlaying) {
      unawaited(startSongWithCountIn());
    }
  }

  /// Alterna la reproducción acústica de las notas de la partitura durante el metrónomo.
  void toggleScorePlayback() {
    _isScorePlaybackEnabled = !_isScorePlaybackEnabled;
    notifyListeners();
  }

  int get currentSubTick => _currentSubTick;
  @override
  int get currentMeasureIndex => _currentMeasureIndex;
  int get totalMeasures => _activePackage.totalMeasures;
  int get bpm => _bpm;
  TempoMark get currentTempoMark => TempoMark.fromBpm(_bpm);
  bool get isCountingIn => _isCountingIn;
  int get countInBeat => _countInBeat;
  HierarchicalNote? get expectedNote => _expectedNote;
  bool get isNoteCorrect => _isNoteCorrect;
  Map<int, PlayedRecord> get measureHistory => _measureHistory;

  bool get isPracticeMode => _isPracticeMode;
  bool get isSmartWaitEnabled => _isSmartWaitEnabled;
  PracticeReportEntity? get lastReport => _lastReport;
  List<PracticeReportEntity> get sessionHistory => _sessionHistory;
  int get practiceEvaluationsCount => _activeEvaluations.length;

  @override
  List<HierarchicalNote> get currentMeasureNotes =>
      _activePackage.score.measures.isNotEmpty &&
          _currentMeasureIndex >= 0 &&
          _currentMeasureIndex < _activePackage.score.measures.length
      ? _activePackage.score.measures[_currentMeasureIndex].notes
      : const [];

  TimeSignature get currentMeasureTimeSignature =>
      _customTimeSignatureOverride ??
      (_activePackage.score.measures.isNotEmpty &&
              _currentMeasureIndex >= 0 &&
              _currentMeasureIndex < _activePackage.score.measures.length
          ? _activePackage.score.measures[_currentMeasureIndex].timeSignature
          : const TimeSignature(4, 4));

  // Acceso al Motor de Síntesis Polifónica SMuFL y Reproductor de Partitura
  PolyphonicVoicePool get polyphonicVoicePool => _polyphonicVoicePool;
  ScorePlaybackCoordinator get scorePlaybackCoordinator =>
      _scorePlaybackCoordinator;
  ScoreSession get scoreSession => _scoreSession;

  /// Applies a remote score update (from MCP agent via authenticated IPC)
  /// directly into the live GUI state without triggering an echo broadcast.
  void applyRemoteScore(
    HierarchicalScore score, {
    String? scoreId,
    String? composer,
  }) {
    final prev = _isApplyingRemoteScoreSync;
    _isApplyingRemoteScoreSync = true;
    try {
      final resolvedId = (scoreId != null && scoreId.isNotEmpty)
          ? scoreId
          : _activePackage.id;
      final resolvedComposer = (composer != null && composer.isNotEmpty)
          ? composer
          : _activePackage.composer;
      final existingIdx = _workspaceScores.indexWhere(
        (s) => s.id == resolvedId,
      );
      final basePkg = existingIdx >= 0
          ? _workspaceScores[existingIdx]
          : _activePackage;
      final updatedPkg = basePkg.copyWith(
        id: resolvedId,
        title: score.title,
        composer: resolvedComposer,
        defaultBpm: score.baseBpm,
        score: score,
      );

      final isNewScore = _activePackage.id != updatedPkg.id;
      _activePackage = updatedPkg;
      _bpm = score.baseBpm;
      _scorePlaybackCoordinator.bpm = _bpm.toDouble();

      if (existingIdx >= 0) {
        _workspaceScores[existingIdx] = updatedPkg;
      } else {
        _workspaceScores.insert(0, updatedPkg);
      }

      if (isNewScore) {
        resetSongState();
      }
      notifyListeners();
    } finally {
      _isApplyingRemoteScoreSync = prev;
    }
  }

  /// Starts score playback on the GUI [ScorePlaybackCoordinator] from an
  /// authenticated IPC synchronization command.
  void startSyncedScorePlayback({
    HierarchicalScore? score,
    int startMeasure = 0,
    int startSubTick = 0,
    double? bpm,
  }) {
    final prev = _isApplyingRemoteScoreSync;
    _isApplyingRemoteScoreSync = true;
    try {
      if (score != null) {
        applyRemoteScore(score);
      }
      if (bpm != null && bpm >= 20.0) {
        _bpm = bpm.round();
        _scorePlaybackCoordinator.bpm = bpm;
      } else {
        _scorePlaybackCoordinator.bpm = _bpm.toDouble();
      }
      _scorePlaybackCoordinator.startPlayback(
        score: _activePackage.score,
        startMeasure: startMeasure,
        startSubTick: startSubTick,
      );
      notifyListeners();
    } finally {
      _isApplyingRemoteScoreSync = prev;
    }
  }

  /// Stops or pauses score playback on the GUI [ScorePlaybackCoordinator]
  /// from an authenticated IPC synchronization command.
  void stopSyncedScorePlayback({bool pause = false}) {
    final prev = _isApplyingRemoteScoreSync;
    _isApplyingRemoteScoreSync = true;
    try {
      if (pause) {
        _scorePlaybackCoordinator.pausePlayback();
      } else {
        _scorePlaybackCoordinator.stopPlayback();
      }
      notifyListeners();
    } finally {
      _isApplyingRemoteScoreSync = prev;
    }
  }

  int? get selectedScoreNoteIndex => _selectedScoreNoteIndex;

  /// Selecciona una nota en el pentagrama y reproduce su sonido acústico de inmediato (Tap-to-Listen).
  void selectAndPreviewScoreNote(int noteIndex) {
    if (noteIndex < 0 || noteIndex >= currentMeasureNotes.length) return;
    _selectedScoreNoteIndex = noteIndex;
    final note = currentMeasureNotes[noteIndex];
    _scorePlaybackCoordinator.previewNote(note);
    notifyListeners();
  }

  /// Limpia la selección de la nota en el pentagrama.
  void clearSelectedScoreNote() {
    _selectedScoreNoteIndex = null;
    notifyListeners();
  }

  // Acceso a servicios de hardware y empaquetado canónico
  IStudioAudioDeviceMatrixPort? get audioDeviceMatrixService =>
      _audioDeviceMatrixService;

  /// Exporta el estado completo de la sesión actual a un paquete canónico binario `.tunner`.
  Uint8List exportCurrentProjectToTunner({
    String? projectTitle,
    String? author,
  }) {
    final pkg = _packageTransfer.buildProjectPackage(
      projectTitle: projectTitle,
      author: author,
      activePackage: _activePackage,
      bpm: _bpm,
      synthVoicePool: _polyphonicVoicePool,
      routingMatrix: _audioDeviceMatrixService?.matrix,
    );

    return packageCodec.encodePackage(pkg);
  }

  /// Importa un proyecto desde un flujo de bytes `.tunner` y restaura
  /// de forma reactiva el tempo, matriz de hardware y presets del sintetizador.
  ///
  /// Bloquea el hilo llamador durante la descompresion y el SHA-256.
  @Deprecated(
    'Bloquea el hilo llamador; usar importProjectFromTunnerBytesAsync.',
  )
  TunnerProjectPackageEntity importProjectFromTunnerBytes(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) {
    final pkg = _packageTransfer.decodePackage(
      packageCodec,
      bytes,
      verifyHashes: verifyHashes,
    );
    _applyImportedTunnerPackage(pkg);
    return pkg;
  }

  /// Importa un proyecto `.tunner` (hasta 250 MB) descomprimiendo y verificando
  /// firmas SHA-256 fuera del hilo principal mediante
  /// [ITunnerPackageCodec.decodePackageAsync].
  ///
  /// Es la ruta que debe usar la UI. Si la decodificacion falla, el estado del
  /// ViewModel no se modifica y la excepcion se propaga al llamador.
  Future<TunnerProjectPackageEntity> importProjectFromTunnerBytesAsync(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) async {
    final pkg = await packageCodec.decodePackageAsync(
      bytes,
      verifyHashes: verifyHashes,
    );
    _applyImportedTunnerPackage(pkg);
    return pkg;
  }

  void _applyImportedTunnerPackage(TunnerProjectPackageEntity pkg) {
    if (pkg.manifest.bpm > 0) {
      updateBpm(pkg.manifest.bpm.round());
    }

    if (pkg.synthPresetJson != null) {
      final waveStr = pkg.synthPresetJson!['waveform'] as String?;
      if (waveStr != null) {
        for (final w in SynthWaveform.values) {
          if (w.name == waveStr) {
            _polyphonicVoicePool.waveform = w;
            break;
          }
        }
      }
      final attack = (pkg.synthPresetJson!['attack'] as num?)?.toDouble();
      if (attack != null) _polyphonicVoicePool.attackSeconds = attack;
      final decay = (pkg.synthPresetJson!['decay'] as num?)?.toDouble();
      if (decay != null) _polyphonicVoicePool.decaySeconds = decay;
      final sustain = (pkg.synthPresetJson!['sustain'] as num?)?.toDouble();
      if (sustain != null) _polyphonicVoicePool.sustainLevel = sustain;
      final release = (pkg.synthPresetJson!['release'] as num?)?.toDouble();
      if (release != null) _polyphonicVoicePool.releaseSeconds = release;
      final pw = (pkg.synthPresetJson!['pulseWidth'] as num?)?.toDouble();
      if (pw != null) _polyphonicVoicePool.pulseWidth = pw;
      final gain = (pkg.synthPresetJson!['masterGain'] as num?)?.toDouble();
      if (gain != null) _polyphonicVoicePool.masterGain = gain;
    }

    if (pkg.routingMatrixJson != null && _audioDeviceMatrixService != null) {
      final restoredMatrix = AudioDeviceMatrixEntity.fromJson(
        pkg.routingMatrixJson!,
      );
      _audioDeviceMatrixService.restoreMatrix(restoredMatrix);
    }

    if (pkg.scoreJson != null &&
        pkg.scoreJson!['songPackage'] is Map<String, dynamic>) {
      try {
        final pkgMap = pkg.scoreJson!['songPackage'] as Map<String, dynamic>;
        _activePackage = SongPackage.fromMap(pkgMap);
      } catch (e) {
        _logger.warning(
          'TunerViewModel',
          'Error deserializando songPackage en proyecto: $e',
        );
      }
    }

    notifyListeners();
  }

  void _initListeners() {
    _pitchService.onCaptureError = (error, stackTrace) {
      if (_isDisposed) return;
      _lastCaptureErrorMessage = _describeCaptureError(error);
      if (error is MicrophonePermissionDeniedException ||
          error is TimeoutException ||
          error is StateError) {
        _isRecording = false;
        _frequency = 0.0;
        _noteName = '--';
        _publishPitchTelemetry(immediate: true);
        _updateTelemetry(immediate: true);
      }
      notifyListeners();
    };

    _pitchService.onRmsLevelChanged = (rms) {
      _currentMicRmsLevel = rms;
      if (_isAutoRecordArmed &&
          !_recorderController.isAudioRecording &&
          rms >= autoRecordRmsThreshold) {
        _isAutoRecordArmed = false;
        unawaited(startPracticeRecording());
      }
      _telemetryBus.publishRms(rms);
      _updateTelemetry();
    };

    _pitchService.onClarityDetected = (clarity) {
      _lastClarity = clarity;
      _telemetryBus.publishClarity(clarity);
    };

    _pitchService.onAudioWindowCaptured = (window) {
      _latestAudioSamples = window;
      // El calculo espectral de acordes, croma y armonicos se ejecuta en el
      // Isolate DSP (onSpectralAnalysis). Aqui solo se propaga la ventana cruda
      // para calibracion DC / telemetria sin DFT en el hilo UI.
      _publishSpectrumTelemetry(
        window,
        sampleRateHz: effectiveSampleRateHz,
        timbreAnalysis: _activeTimbreAnalysis,
      );
    };

    _pitchService.onSpectralAnalysis = _handleWorkerSpectralAnalysis;

    _pitchService.onPitchDetected = (pitch) {
      if (_echoSuppressor.shouldSuppressPitch(pitch)) {
        return;
      }

      _silenceTimer?.cancel();
      _frequency = pitch;
      final noteEntity = NoteEntity.fromFrequency(
        pitch,
        a4Ref: _referencePitch,
      );
      _noteName = noteEntity.name;
      if (_selectedTemperament.id == 'equal') {
        _cents = noteEntity.cents;
      } else {
        final targetFreq = _temperamentEngine.getTargetFrequency(
          midiNumber: noteEntity.midiNumber,
          temperament: _selectedTemperament,
          a4Ref: _referencePitch,
          rootKey: _temperamentRootKey,
          anchorA4: _anchorA4,
        );
        _cents = _temperamentEngine.calculateCentsDeviation(
          detectedFrequency: pitch,
          targetFrequency: targetFreq,
        );
      }

      // Evaluación pedagógica adaptativa
      final diagnostic = _scaffoldingEngine.evaluateNote(
        centsDeviation: _cents,
        profile: _learnerProfile,
        consecutiveSuccesses: _consecutiveSuccesses,
        consecutiveErrors: _consecutiveErrors,
      );
      _lastPedagogicalDiagnostic = diagnostic;
      if (diagnostic.isInTune) {
        _consecutiveSuccesses++;
        _consecutiveErrors = 0;
      } else {
        _consecutiveErrors++;
        _consecutiveSuccesses = 0;
      }

      final transcribedPkg = _scoreEditorController
          .processLiveTranscriptionFrame(
            activePackage: _activePackage,
            pitchHz: pitch,
            clarity: _lastClarity > 0.0
                ? _lastClarity
                : (pitch > 20.0 ? 0.95 : 0.0),
            noteName: noteEntity.name,
          );
      if (transcribedPkg != null) {
        _activePackage = transcribedPkg;
        if (_activePackage.score.measures.isNotEmpty) {
          _currentMeasureIndex = _scoreEditorController
              .liveTranscriptionMeasureIndex
              .clamp(0, _activePackage.score.measures.length - 1);
        }
      }

      if (_isChordRecognitionActive && !_hasWorkerSpectralTelemetry) {
        _updateChordFromPitch(pitch);
      }

      if (_recorderController.isAudioRecording) {
        _recorderController.recordSampleForMultiTrack(
          pitch: pitch,
          cents: _cents,
          noteName: noteEntity.name,
          isAutoTuneEnabled: _vocalPedagogyController.isAutoTuneActive,
          autoTuneTargetHz:
              _vocalPedagogyController.lastAutoTuneResult.targetFrequencyHz,
          autoTuneCentsDev:
              _vocalPedagogyController.lastAutoTuneResult.centsDeviation,
          autoTuneTargetNote:
              _vocalPedagogyController.lastAutoTuneResult.targetNoteName,
          expectedNoteName: _expectedNote?.noteName,
          audioSamples: _latestAudioSamples,
        );
      }

      _vocalPedagogyController.processPitchFrame(
        pitchHz: pitch,
        cents: _cents,
        noteName: noteEntity.name,
      );

      if (_isSmartInstrumentTuningActive && pitch > 20.0) {
        _evaluateSmartInstrumentFromPitch(pitch);
      }

      _validatePerformance();
      _publishPitchTelemetry();
      if (_isChordRecognitionActive) {
        _publishChordTelemetry();
      }
      _updateTelemetry();

      _silenceTimer = Timer(const Duration(milliseconds: 350), () {
        _frequency = 0.0;
        _noteName = "--";
        _cents = 0.0;
        _lastClarity = 0.0;
        _activeTimbreAnalysis = TimbreAnalysisResult.empty;
        _vocalPedagogyController.resetOnSilence();

        final silentPkg = _scoreEditorController.processLiveTranscriptionFrame(
          activePackage: _activePackage,
          pitchHz: 0.0,
          clarity: 0.0,
          noteName: "--",
        );
        if (silentPkg != null) {
          _activePackage = silentPkg;
        }

        if (_isChordRecognitionActive) {
          _recognizedChord = ChordEntity.none;
          _multiToneResult = PolyphonicMultiToneAnalysisResult.empty;
        }

        if (_recorderController.isAudioRecording) {
          _recorderController.recordSampleForMultiTrack(
            pitch: 0.0,
            cents: 0.0,
            noteName: "--",
            isAutoTuneEnabled: _vocalPedagogyController.isAutoTuneActive,
            autoTuneTargetHz:
                _vocalPedagogyController.lastAutoTuneResult.targetFrequencyHz,
            autoTuneCentsDev:
                _vocalPedagogyController.lastAutoTuneResult.centsDeviation,
            autoTuneTargetNote:
                _vocalPedagogyController.lastAutoTuneResult.targetNoteName,
            expectedNoteName: _expectedNote?.noteName,
            isSilent: true,
          );
        }

        _validatePerformance();
        _publishPitchTelemetry();
        _telemetryBus.publishClarity(_lastClarity);
        _publishSpectrumTelemetry(
          const <double>[],
          sampleRateHz: effectiveSampleRateHz,
          timbreAnalysis: _activeTimbreAnalysis,
        );
        if (_isChordRecognitionActive) {
          _publishChordTelemetry();
        }
        _updateTelemetry();
      });
    };

    _metronomeService.onSubTick = (subTick) {
      final ts = currentMeasureTimeSignature;
      final int beatTicks =
          (ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0)
          ? 6
          : (ts.denominator == 8 ? 2 : (ts.denominator == 2 ? 8 : 4));
      final int countInBeats = (ts.totalTicks / beatTicks).round().clamp(1, 16);

      if (_isCountingIn) {
        if (subTick % beatTicks == 0) {
          final metroGain = _mixerConsole.getEffectiveGain(
            _mixerConsole.metronomeTrack.id,
          );
          if (metroGain > 0.001) {
            _echoSuppressor.notifyClickEmitted();
            unawaited(
              _audioSynthesizer.playMetronomeClick(
                isDownbeat: _countInBeat == 1,
                volume: metroGain,
              ),
            );
          }
          _countInBeat++;
          if (_countInBeat > countInBeats) {
            _isCountingIn = false;
            final maxMeasures = _activePackage.totalMeasures > 0
                ? _activePackage.totalMeasures
                : 1;
            final loopStart =
                (scorePlaybackCoordinator.loopStartMeasureIndex ?? 0).clamp(
                  0,
                  maxMeasures - 1,
                );
            _currentMeasureIndex = scorePlaybackCoordinator.isMeasureLoopActive
                ? loopStart
                : 0;
            _currentSubTick = -1;
            _measureHistory.clear();
            _updateExpectedNoteForTick(0);
          }
        }
      } else {
        if (_isSmartWaitEnabled &&
            _isPracticeMode &&
            _expectedNote != null &&
            !_expectedNote!.isRest &&
            _expectedNote!.noteName != "--" &&
            !_isNoteCorrect) {
          // Smart Wait: retener el avance de compás/tick hasta que el alumno toque la nota esperada
          notifyListeners();
          return;
        }

        if (_currentSubTick != -1 && subTick == 0) {
          final maxMeasures = _activePackage.totalMeasures > 0
              ? _activePackage.totalMeasures
              : 1;
          final loopStart =
              (scorePlaybackCoordinator.loopStartMeasureIndex ?? 0).clamp(
                0,
                maxMeasures - 1,
              );
          final loopEnd =
              (scorePlaybackCoordinator.loopEndMeasureIndex ??
                      (maxMeasures - 1))
                  .clamp(loopStart, maxMeasures - 1);
          final int nextIndex;
          if (scorePlaybackCoordinator.isMeasureLoopActive) {
            nextIndex =
                (_currentMeasureIndex >= loopEnd ||
                    _currentMeasureIndex < loopStart)
                ? loopStart
                : _currentMeasureIndex + 1;
          } else {
            nextIndex = (_currentMeasureIndex + 1) % maxMeasures;
          }

          // Si completamos todas las medidas en modo práctica (y no estamos en bucle A-B activo), generamos reporte
          if (!scorePlaybackCoordinator.isMeasureLoopActive &&
              _isPracticeMode &&
              nextIndex == 0 &&
              _activeEvaluations.isNotEmpty) {
            _generatePracticeReport();
          }

          _currentMeasureIndex = nextIndex;
          _measureHistory.clear();
        }

        _currentSubTick = subTick;
        _updateExpectedNoteForTick(subTick);

        // Disparo sonoro polifónico de las notas musicales de la partitura
        if (_isScorePlaybackEnabled) {
          final tempoMap = theory.TempoMap.constant(_bpm.toDouble());
          final scale = _activePackage.score.tickToPpq960Scale;
          final msPerTick = theory.ticksToMs(scale, tempoMap);
          final activeNotes = currentMeasureNotes.where(
            (n) => !n.isRest && n.startTick == subTick,
          );
          final leadTrackId = _activePackage.tracks.isNotEmpty
              ? _activePackage.tracks.first.id
              : "voice";
          final voiceGain = _mixerConsole.getEffectiveGain(leadTrackId);

          if (voiceGain > 0.001) {
            for (final note in activeNotes) {
              final noteName = note.noteName;
              if (noteName != "--" &&
                  noteName.toLowerCase() != "rest" &&
                  noteName.isNotEmpty) {
                final freq = NoteEntity.frequencyForNote(
                  noteName,
                  a4Ref: _referencePitch,
                );
                if (freq > 20.0) {
                  final durationMs = (note.durationTicks * msPerTick).round();
                  unawaited(
                    _audioSynthesizer.playNoteTone(
                      frequency: freq,
                      duration: Duration(milliseconds: durationMs),
                      volume: voiceGain,
                    ),
                  );
                }
              }
            }
          }
        }

        if (subTick % beatTicks == 0) {
          final metroGain = _mixerConsole.getEffectiveGain(
            _mixerConsole.metronomeTrack.id,
          );
          if (metroGain > 0.001) {
            _echoSuppressor.notifyClickEmitted();
            unawaited(
              _audioSynthesizer.playMetronomeClick(
                isDownbeat: subTick == 0,
                volume: metroGain,
              ),
            );
          }
        }
      }

      _validatePerformance();
      notifyListeners();
    };

    _amplitudeSubscription = _recorderService.amplitudeStream.listen((peak) {
      if (_recorderController.isAudioRecording) {
        _recorderController.addWaveformPeak(peak);
        notifyListeners();
      }
    });

    _positionSubscription = _playbackService.onPositionChanged.listen((pos) {
      _recorderController.updatePlaybackPosition(pos);
      notifyListeners();
    });

    _durationSubscription = _playbackService.onDurationChanged.listen((dur) {
      _recorderController.updatePlaybackDuration(dur);
      notifyListeners();
    });

    _completeSubscription = _playbackService.onPlayerComplete.listen((_) {
      _recorderController.markPlaybackComplete();
      notifyListeners();
    });
  }

  void setInstrumentProfile(InstrumentProfileEntity instrument) {
    _activeInstrument = instrument;
    _syncInstrumentAcousticFilter();
    _validatePerformance();

    _vocalPedagogyController.adaptActiveLessonToInstrument(
      _activeInstrument,
      toleranceCents: centsTolerance,
    );

    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Alterna el modo de reconocimiento acústico inteligente de instrumentos (UC-59).
  void toggleSmartInstrumentTuning() {
    _isSmartInstrumentTuningActive = !_isSmartInstrumentTuningActive;
    if (!_isSmartInstrumentTuningActive) {
      _lastDetectedMatch = null;
    }
    notifyListeners();
  }

  /// Alterna la auto-adaptación directa vs sugerencia interactiva.
  void toggleAutoSwitchInstrument() {
    _autoSwitchInstrumentEnabled = !_autoSwitchInstrumentEnabled;
    notifyListeners();
  }

  /// Aplica la adaptación al instrumento reconocido: actualiza perfil, filtro acústico y patch SoundFont.
  void applyDetectedInstrumentMatch(SmartInstrumentMatch match) {
    setInstrumentProfile(match.instrument);
    selectSoundFontPatch(match.soundFontPatch);
    _lastDetectedMatch = match;
    notifyListeners();
  }

  /// Descarta o limpia la sugerencia de reconocimiento acústico activa.
  void dismissSmartInstrumentMatch() {
    _lastDetectedMatch = null;
    notifyListeners();
  }

  /// Evalúa la firma acústica espectral y reconoce el instrumento candidato.
  SmartInstrumentMatch? evaluateSmartInstrumentAcoustics({
    required double freqHz,
    required List<double> overtones,
    required double clarity,
    required double centroidHz,
    double minimumConfidence = 0.75,
  }) {
    if (freqHz <= 0 || clarity < 0.60) return null;

    final signature = AcousticSignature(
      fundamentalFrequencyHz: freqHz,
      clarity: clarity,
      overtoneAmplitudes: overtones,
      spectralCentroidHz: centroidHz,
    );

    final match = _smartInstrumentDetector.bestMatch(
      signature,
      minimumConfidence: minimumConfidence,
    );

    final previousMatchId = _lastDetectedMatch?.instrument.id;
    if (match != null) {
      _lastDetectedMatch = match;
      if (_autoSwitchInstrumentEnabled &&
          match.instrument.id != _activeInstrument.id) {
        applyDetectedInstrumentMatch(match);
      } else if (previousMatchId != match.instrument.id) {
        notifyListeners();
      }
    }

    return match;
  }

  void _evaluateSmartInstrumentFromPitch(double pitch) {
    if (pitch <= 20.0) return;
    final TimbreAnalysisResult timbre =
        (_activeTimbreAnalysis.harmonics.isNotEmpty &&
            (_activeTimbreAnalysis.fundamentalHz - pitch).abs() < 2.0)
        ? _activeTimbreAnalysis
        : _harmonicAnalyzer.analyze(
            fundamentalHz: pitch,
            samples: _latestAudioSamples,
            sampleRate: effectiveSampleRateHz,
          );
    if (timbre.harmonics.isEmpty) return;
    evaluateSmartInstrumentAcoustics(
      freqHz: pitch,
      overtones: timbre.harmonics
          .map((h) => h.relativeAmplitude)
          .toList(growable: false),
      clarity: _lastClarity > 0.0 ? _lastClarity.clamp(0.0, 1.0) : 0.85,
      centroidHz: timbre.spectralCentroidHz > 0
          ? timbre.spectralCentroidHz
          : pitch,
      minimumConfidence: 0.65,
    );
  }

  /// Alterna el modo de aislamiento acústico por tesitura instrumental y rechazo de habla/ruidos.
  void toggleInstrumentIsolation() {
    _isInstrumentIsolationActive = !_isInstrumentIsolationActive;
    _acousticRigorProfile = _acousticRigorProfile.copyWith(
      enableInstrumentIsolation: _isInstrumentIsolationActive,
    );
    _syncInstrumentAcousticFilter();
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Establece el modo de aislamiento acústico por tesitura instrumental.
  void setInstrumentIsolation(bool active) {
    if (_isInstrumentIsolationActive != active) {
      _isInstrumentIsolationActive = active;
      _acousticRigorProfile = _acousticRigorProfile.copyWith(
        enableInstrumentIsolation: active,
      );
      _syncInstrumentAcousticFilter();
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  /// Selecciona un preset acústico de contexto (Fácil, Ensayo, Grabación, Escenario, Conservatorio).
  void setAcousticRigorPreset(AcousticRigorPreset preset) {
    final baseGate = _micProfile.measuredNoiseFloorRms > 0.0001
        ? _micProfile.measuredNoiseFloorRms * 2.2
        : _micProfile.noiseGateThreshold;
    _acousticRigorProfile = AcousticRigorProfile.fromPreset(
      preset,
      isAdvancedMode: _acousticRigorProfile.isAdvancedMode,
      baseNoiseGate: baseGate,
      baseGain: _micProfile.digitalGain,
    );
    _micProfile = _micProfile.copyWith(
      noiseGateThreshold: _acousticRigorProfile.noiseGateThreshold,
      digitalGain: _acousticRigorProfile.digitalGain,
      enableDcBlocker: _acousticRigorProfile.enableDcBlocker,
    );
    _isInstrumentIsolationActive =
        _acousticRigorProfile.enableInstrumentIsolation;
    _pitchService.updateCalibrationProfile(_micProfile);
    _syncInstrumentAcousticFilter();
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Permite ajustar parámetros granulares en modo avanzado (para ingenieros y productores).
  void setAcousticRigorAdvancedParameters({
    double? minClarity,
    int? minConsecutiveFrames,
    double? maxCentsDeviation,
    double? noiseGateThreshold,
    double? digitalGain,
    bool? enableDcBlocker,
    bool? enableInstrumentIsolation,
  }) {
    _acousticRigorProfile = _acousticRigorProfile.copyWith(
      preset: AcousticRigorPreset.custom,
      minClarity: minClarity,
      minConsecutiveFrames: minConsecutiveFrames,
      maxCentsDeviation: maxCentsDeviation,
      noiseGateThreshold: noiseGateThreshold,
      digitalGain: digitalGain,
      enableDcBlocker: enableDcBlocker,
      enableInstrumentIsolation: enableInstrumentIsolation,
    );
    _micProfile = _micProfile.copyWith(
      noiseGateThreshold: _acousticRigorProfile.noiseGateThreshold,
      digitalGain: _acousticRigorProfile.digitalGain,
      enableDcBlocker: _acousticRigorProfile.enableDcBlocker,
    );
    if (enableInstrumentIsolation != null) {
      _isInstrumentIsolationActive = enableInstrumentIsolation;
    }
    _pitchService.updateCalibrationProfile(_micProfile);
    _syncInstrumentAcousticFilter();
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Conmuta entre la vista de presets sencillos y la vista avanzada en el modal de calibración.
  void toggleAcousticRigorAdvancedView() {
    _acousticRigorProfile = _acousticRigorProfile.copyWith(
      isAdvancedMode: !_acousticRigorProfile.isAdvancedMode,
    );
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Sincroniza la configuración de filtro acústico e histéresis temporal con el detector MPM.
  void _syncInstrumentAcousticFilter() {
    final isolationActive =
        _isInstrumentIsolationActive &&
        _acousticRigorProfile.enableInstrumentIsolation;
    if (!isolationActive || _activeInstrument.id == 'voice') {
      _pitchService.setInstrumentAcousticFilter(
        InstrumentAcousticFilterConfig.universal(
          enabled: isolationActive,
          adaptiveWindowMinFrequencyHz:
              isolationActive && _activeInstrument.id == 'voice'
              ? _activeInstrument.minFrequencyHz
              : null,
        ).copyWith(
          minClarity: _acousticRigorProfile.minClarity,
          minConsecutiveFrames: _acousticRigorProfile.minConsecutiveFrames,
          maxCentsDeviation: _acousticRigorProfile.maxCentsDeviation,
        ),
      );
    } else {
      _pitchService.setInstrumentAcousticFilter(
        InstrumentAcousticFilterConfig.forInstrument(
          minFrequencyHz: _activeInstrument.minFrequencyHz,
          maxFrequencyHz: _activeInstrument.maxFrequencyHz,
          enabled: true,
          minClarity: _acousticRigorProfile.minClarity,
        ).copyWith(
          minConsecutiveFrames: _acousticRigorProfile.minConsecutiveFrames,
          maxCentsDeviation: _acousticRigorProfile.maxCentsDeviation,
        ),
      );
    }
  }

  /// Calibra la afinación de concierto del tono A4 (rango 415.0 Hz a 466.0 Hz).
  /// Presets típicos: 432 Hz (Filosófico/Verdi), 440 Hz (Estándar ISO), 442 Hz (Sinfónico), 444 Hz (Brillante).
  void setReferencePitch(double pitch) {
    final clamped = pitch.clamp(415.0, 466.0);
    if ((_referencePitch - clamped).abs() > 0.01) {
      _referencePitch = clamped;
      _pitchService.setReferencePitch(_referencePitch);
      if (_frequency > 0) {
        _recalculatePitchForActiveTemperament();
      }
      if (_audioSynthesizer.isDiapasonPlaying) {
        unawaited(_audioSynthesizer.startDiapasonTone(_referencePitch));
      }
      if (_audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_refreshDronePlayback());
      }
      _validatePerformance();
      notifyListeners();
      unawaited(_triggerAutoSave());
    }
  }

  /// Indica si el diapasón acústico de concierto está sonando actualmente.
  bool get isDiapasonPlaying => _audioSynthesizer.isDiapasonPlaying;

  /// Alterna (inicia / detiene) la emisión del tono continuo de diapasón A4 calibrado.
  Future<void> toggleDiapasonTone() async {
    if (_audioSynthesizer.isDiapasonPlaying) {
      await _audioSynthesizer.stopDiapasonTone();
    } else {
      await _audioSynthesizer.startDiapasonTone(_referencePitch);
    }
    notifyListeners();
  }

  /// Detiene la emisión del diapasón de concierto.
  Future<void> stopDiapasonTone() async {
    if (_audioSynthesizer.isDiapasonPlaying) {
      await _audioSynthesizer.stopDiapasonTone();
      notifyListeners();
    }
  }

  /// Sintetiza y reproduce una frecuencia acústica de referencia (Hz) con duración y envolvente.
  Future<void> playSyntheticTone(
    double frequencyHz, {
    Duration duration = const Duration(milliseconds: 600),
  }) async {
    await _audioSynthesizer.playNoteTone(
      frequency: frequencyHz,
      duration: duration,
    );
  }

  /// Inicia la emisión de un tono continuo de diapasón a la frecuencia especificada en [frequencyHz].
  Future<void> startReferencePitchTone(double frequencyHz) async {
    await _audioSynthesizer.startDiapasonTone(frequencyHz);
    notifyListeners();
  }

  /// Dispara un tono de referencia para un número de nota MIDI.
  Future<void> playMidiNoteTone(int midiNote) async {
    final freqHz = theory.PitchConverter.midiToFrequency(
      midiNote,
      a4: _referencePitch,
    );
    await _audioSynthesizer.startDiapasonTone(freqHz);
  }

  /// Detiene la emisión de tonos sintéticos o diapasón.
  Future<void> stopReferenceTone() async {
    await stopDiapasonTone();
  }

  /// Actualiza la configuración acústica del dron pedal (nota, octava, armónicos, timbre, volumen).
  Future<void> setDroneConfig(HarmonicDroneConfig config) async {
    _droneConfig = config;
    if (_audioSynthesizer.isDroneLoopPlaying) {
      await _refreshDronePlayback();
    }
    notifyListeners();
  }

  /// Alterna (inicia / detiene) la emisión del bucle continuo del dron armónico.
  Future<void> toggleDrone() async {
    if (_audioSynthesizer.isDroneLoopPlaying) {
      await _audioSynthesizer.stopDroneLoop();
    } else {
      await _refreshDronePlayback();
    }
    notifyListeners();
  }

  /// Detiene la reproducción del dron armónico si está activo.
  Future<void> stopDrone() async {
    if (_audioSynthesizer.isDroneLoopPlaying) {
      await _audioSynthesizer.stopDroneLoop();
      notifyListeners();
    }
  }

  Future<void> _refreshDronePlayback() async {
    await _calibrationAndDroneHelper.refreshDronePlayback(
      droneSynthesizer: _droneSynthesizer,
      audioSynthesizer: _audioSynthesizer,
      config: _droneConfig,
      a4Ref: _referencePitch,
      temperament: _selectedTemperament,
      temperamentRootKey: _temperamentRootKey,
    );
  }

  /// Selecciona el perfil pedagógico de aprendizaje (Infantil, Adulto, Conservatorio).
  void setLearnerProfileType(LearnerProfileType type) {
    switch (type) {
      case LearnerProfileType.childPlayful:
        _learnerProfile = LearnerProfileEntity.child();
        _isSmartWaitEnabled = true;
        break;
      case LearnerProfileType.adultDeliberate:
        _learnerProfile = LearnerProfileEntity.adult();
        _isSmartWaitEnabled = true;
        break;
      case LearnerProfileType.conservatoryMastery:
        _learnerProfile = LearnerProfileEntity.conservatory();
        _isSmartWaitEnabled = false;
        break;
      case LearnerProfileType.custom:
        _learnerProfile = _learnerProfile.copyWith(
          type: LearnerProfileType.custom,
        );
        break;
    }
    _consecutiveSuccesses = 0;
    _consecutiveErrors = 0;
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  /// Actualiza la configuración detallada del perfil pedagógico.
  void updateLearnerProfile(LearnerProfileEntity profile) {
    _learnerProfile = profile;
    _isSmartWaitEnabled = profile.enableSmartWait;
    _consecutiveSuccesses = 0;
    _consecutiveErrors = 0;
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  /// Alterna el estado activo del reconocedor polifónico de acordes.
  @override
  void toggleChordRecognition() {
    _isChordRecognitionActive = !_isChordRecognitionActive;
    _pitchService.setChordRecognitionEnabled(_isChordRecognitionActive);
    if (!_isChordRecognitionActive) {
      _recognizedChord = ChordEntity.none;
      _multiToneResult = PolyphonicMultiToneAnalysisResult.empty;
      _chordRecognizer.reset();
      _activeChromaVector = List<double>.filled(12, 0.0);
      _publishChordTelemetry(immediate: true);
    }
    notifyListeners();
  }

  /// Establece explícitamente el estado del reconocedor de acordes.
  void setChordRecognitionActive(bool active) {
    if (_isChordRecognitionActive != active) {
      toggleChordRecognition();
    }
  }

  /// Procesa muestras PCM recibidas desde el SignalBus sin acoplar el rack con campos internos.
  void ingestBusAudioPcm(List<double> samples) {
    if (_isDisposed) return;
    double sumSquares = 0.0;
    for (final s in samples) {
      sumSquares += s * s;
    }
    _currentMicRmsLevel = samples.isNotEmpty
        ? math.sqrt(sumSquares / samples.length)
        : 0.0;
    _telemetryBus.publishRms(_currentMicRmsLevel);
    if (_isChordRecognitionActive) {
      processChordSamples(samples);
    } else {
      _latestAudioSamples = samples;
      _publishSpectrumTelemetry(samples);
    }
    _updateTelemetry();
  }

  /// Procesa un cuadro de afinacion detectada inyectado desde el SignalBus.
  void ingestBusPitchFrame({
    required double frequencyHz,
    String noteName = '',
    double centsOffset = 0.0,
    double clarity = 0.95,
  }) {
    if (_isDisposed) return;
    if (frequencyHz <= 20.0) {
      _frequency = 0.0;
      _noteName = '--';
      _cents = 0.0;
      _vocalPedagogyController.resetOnSilence();
      _publishPitchTelemetry();
      _updateTelemetry();
      return;
    }

    _frequency = frequencyHz;
    final resolvedNote = noteName.isNotEmpty
        ? noteName
        : NoteEntity.fromFrequency(frequencyHz, a4Ref: _referencePitch).name;
    _noteName = resolvedNote;
    _cents = centsOffset;
    if (clarity > 0.0) {
      _lastClarity = clarity.clamp(0.0, 1.0);
      _telemetryBus.publishClarity(_lastClarity);
    }

    final transcribedPkg = _scoreEditorController.processLiveTranscriptionFrame(
      activePackage: _activePackage,
      pitchHz: frequencyHz,
      clarity: _lastClarity > 0.0 ? _lastClarity : 0.95,
      noteName: resolvedNote,
    );
    if (transcribedPkg != null) {
      _activePackage = transcribedPkg;
      if (_activePackage.score.measures.isNotEmpty) {
        _currentMeasureIndex = _scoreEditorController
            .liveTranscriptionMeasureIndex
            .clamp(0, _activePackage.score.measures.length - 1);
      }
    }

    _vocalPedagogyController.processPitchFrame(
      pitchHz: frequencyHz,
      cents: _cents,
      noteName: resolvedNote,
    );

    _publishPitchTelemetry();
    _updateTelemetry();
  }

  /// Sincroniza el reloj y sub-tick activo desde un ClockTickEvent del SignalBus.
  void ingestBusClockTick({required int tickIndex, required double bpm}) {
    if (_isDisposed) return;
    _bpm = bpm.round().clamp(20, 300);
    _scorePlaybackCoordinator.bpm = _bpm.toDouble();
    _currentSubTick = tickIndex;
    if (_activePackage.score.measures.isNotEmpty && !_isCountingIn) {
      _updateExpectedNoteForTick(tickIndex);
    }
    notifyListeners();
  }

  /// Consume los resultados espectrales y polifonicos ya calculados por el Isolate DSP.
  /// No ejecuta DFT/FFT ni dispara `notifyListeners()`.
  void _handleWorkerSpectralAnalysis(DspSpectralAnalysisFrame frame) {
    if (_isDisposed) return;
    _hasWorkerSpectralTelemetry = true;
    if (frame.sampleRate > 0) {
      _effectiveSampleRateHz = frame.sampleRate.toDouble();
    }
    if (frame.chromaVector != null) {
      _activeChromaVector = frame.chromaVector!;
    }
    if (frame.timbreAnalysis != null) {
      _activeTimbreAnalysis = frame.timbreAnalysis!;
      _timbreAsyncGeneration++;
    }

    if (_isChordRecognitionActive) {
      if (frame.polyphonicAnalysis != null) {
        _multiToneResult = frame.polyphonicAnalysis!;
      }
      final ChordEntity? detected = frame.recognizedChord;
      if (detected != null) {
        if (detected.isRecognized &&
            (_chordHistory.isEmpty || _chordHistory.last != detected)) {
          _chordHistory.add(detected);
          if (_chordHistory.length > 20) {
            _chordHistory.removeAt(0);
          }
        }
        _recognizedChord = detected;

        if (_scoreEditorController.isPolyphonicTranscriptionActive) {
          final poly = frame.polyphonicAnalysis;
          final noteNames = poly != null
              ? poly.voices.map((v) => v.fullNoteName).toList()
              : const <String>[];
          final effectiveNotes = noteNames.isNotEmpty
              ? noteNames
              : (detected.isRecognized ? detected.notes : <String>[]);
          final updatedPkg = _scoreEditorController
              .processPolyphonicTranscriptionFrame(
                activePackage: _activePackage,
                noteNames: effectiveNotes,
                energyRms: frame.rms,
              );
          if (updatedPkg != null) {
            _activePackage = updatedPkg;
          }
        }
      }
      _publishChordTelemetry();
    }

    _publishSpectrumTelemetry(
      _latestAudioSamples ?? const <double>[],
      sampleRateHz: _effectiveSampleRateHz,
      timbreAnalysis: _activeTimbreAnalysis,
    );
  }

  /// Calcula de forma asincrona (fuera del hilo UI) el analisis timbrico H1-H8
  /// cuando existen muestras crudas pero aun no llego un resultado del worker DSP.
  Future<void> ensureTimbreAnalysisAsync({double? fundamentalHz}) async {
    if (_isDisposed || _isComputingTimbreAsync) return;
    final double targetF0 = fundamentalHz ?? _frequency;
    final samples = _latestAudioSamples;
    if (targetF0 <= 20.0 || samples == null || samples.length < 64) return;
    if (_activeTimbreAnalysis.harmonics.isNotEmpty &&
        (_activeTimbreAnalysis.fundamentalHz - targetF0).abs() < 2.0) {
      return;
    }

    _isComputingTimbreAsync = true;
    final int gen = ++_timbreAsyncGeneration;
    final double sampleRate = effectiveSampleRateHz;
    try {
      final maxH = _harmonicAnalyzer.maxHarmonics;
      final copiedSamples = List<double>.from(samples, growable: false);
      final result = await heavyComputeRunner.run(
        () => HarmonicSeriesAnalyzer(maxHarmonics: maxH).analyze(
          fundamentalHz: targetF0,
          samples: copiedSamples,
          sampleRate: sampleRate,
        ),
      );
      if (_isDisposed || gen != _timbreAsyncGeneration) return;
      _activeTimbreAnalysis = result;
      _publishSpectrumTelemetry(
        samples,
        sampleRateHz: sampleRate,
        timbreAnalysis: result,
      );
    } finally {
      if (gen == _timbreAsyncGeneration) {
        _isComputingTimbreAsync = false;
      }
    }
  }

  /// Procesa muestras PCM normalizadas [-1.0, 1.0] para análisis armónico polifónico multitonal.
  void processChordSamples(List<double> samples) {
    _latestAudioSamples = samples;
    if (!_isChordRecognitionActive) return;

    final double sampleRate = effectiveSampleRateHz;
    final multiResult = _multiToneDetector.detectFromSamples(
      samples: samples,
      sampleRate: sampleRate,
      a4Ref: _referencePitch,
    );
    _multiToneResult = multiResult;
    _activeChromaVector = multiResult.chromaVector;

    final detected = multiResult.chord;

    if (detected.isRecognized) {
      if (_chordHistory.isEmpty || _chordHistory.last != detected) {
        _chordHistory.add(detected);
        if (_chordHistory.length > 20) {
          _chordHistory.removeAt(0);
        }
      }
    }
    _recognizedChord = detected;

    if (_scoreEditorController.isPolyphonicTranscriptionActive) {
      final noteNames = multiResult.voices.map((v) => v.fullNoteName).toList();
      final effectiveNotes = noteNames.isNotEmpty
          ? noteNames
          : (detected.isRecognized ? detected.notes : <String>[]);

      final double rms;
      if (samples.isNotEmpty) {
        double sumSquares = 0.0;
        for (final s in samples) {
          sumSquares += s * s;
        }
        rms = math.sqrt(sumSquares / samples.length);
      } else {
        rms = _currentMicRmsLevel;
      }

      final updatedPkg = _scoreEditorController
          .processPolyphonicTranscriptionFrame(
            activePackage: _activePackage,
            noteNames: effectiveNotes,
            energyRms: rms,
          );
      if (updatedPkg != null) {
        _activePackage = updatedPkg;
      }
    }

    _publishChordTelemetry();
    _publishSpectrumTelemetry(
      samples,
      sampleRateHz: sampleRate,
      timbreAnalysis: _activeTimbreAnalysis,
    );
  }

  void _updateChordFromPitch(double pitchHz) {
    if (pitchHz > 20.0) {
      final chroma = _chromaCalculator.calculateFromFrequencies(
        frequencyAmplitudes: {pitchHz: 1.0},
        a4Ref: _referencePitch,
      );
      _activeChromaVector = chroma;
      final detected = _chordRecognizer.identifyFromChroma(chroma);
      if (detected.isRecognized) {
        if (_chordHistory.isEmpty || _chordHistory.last != detected) {
          _chordHistory.add(detected);
          if (_chordHistory.length > 20) {
            _chordHistory.removeAt(0);
          }
        }
      }
      _recognizedChord = detected;
    } else {
      _recognizedChord = ChordEntity.none;
    }
  }

  /// Limpia la progresión armónica registrada en el historial.
  void clearChordHistory() {
    _chordHistory.clear();
    notifyListeners();
  }

  void _finalizePendingNoteEvaluation() {
    final pending = _lastEvaluatedNote;
    if (pending == null) return;
    _lastEvaluatedNote = null;

    if (!_isPracticeMode || pending.isRest || pending.noteName == '--') {
      _pendingFirstAttackTick = -1;
      _pendingInTuneTicks = 0;
      return;
    }

    final tempoMap = theory.TempoMap.constant(math.max(20, _bpm).toDouble());
    final msPerTick = theory.ticksToMs(
      _activePackage.score.tickToPpq960Scale,
      tempoMap,
    );
    final timingDeltaMs = _pendingFirstAttackTick >= 0
        ? ((_pendingFirstAttackTick - pending.startTick) * msPerTick).round()
        : 0;
    final sustainRatio =
        (_pendingInTuneTicks / math.max(1, pending.durationTicks)).clamp(
          0.0,
          1.0,
        );

    final soundingExpected = _transpositionService.getSoundingNote(
      pending.noteName,
      _activeInstrument,
    );
    final eval = _evaluatorService.evaluateNote(
      expectedNote: pending,
      soundingExpectedNoteName: soundingExpected,
      detectedNoteName: _pendingLastNoteName,
      detectedFrequency: _pendingLastFreq,
      detectedCents: _pendingLastCents,
      timingDeltaMs: timingDeltaMs,
      sustainRatio: sustainRatio,
    );
    _activeEvaluations.add(eval);
    _vocalPedagogyController.recordMinusOneEvaluation(eval);

    _pendingFirstAttackTick = -1;
    _pendingInTuneTicks = 0;
    _pendingLastFreq = 0.0;
    _pendingLastCents = 0.0;
    _pendingLastNoteName = '--';
  }

  void _updateExpectedNoteForTick(int tick) {
    final notes = currentMeasureNotes;
    _expectedNote = notes.firstWhere(
      (n) => tick >= n.startTick && tick < (n.startTick + n.durationTicks),
      orElse: () =>
          HierarchicalNote(startTick: tick, durationTicks: 1, noteName: "--"),
    );

    if (!_isPracticeMode || _expectedNote == null || _isCountingIn) {
      return;
    }

    if (_expectedNote != _lastEvaluatedNote) {
      _finalizePendingNoteEvaluation();
      _lastEvaluatedNote = _expectedNote;
      _pendingFirstAttackTick = -1;
      _pendingInTuneTicks = 0;
      _pendingLastFreq = 0.0;
      _pendingLastCents = 0.0;
      _pendingLastNoteName = '--';
    }

    // Acumular telemetria real a lo largo de la ventana [startTick, endTick)
    if (_frequency > 20.0 && _noteName != '--') {
      if (_pendingFirstAttackTick < 0) {
        _pendingFirstAttackTick = tick;
      }
      _pendingLastFreq = _frequency;
      _pendingLastCents = _cents;
      _pendingLastNoteName = _noteName;

      final soundingExpected = _transpositionService.getSoundingNote(
        _expectedNote!.noteName,
        _activeInstrument,
      );
      if (_noteName == soundingExpected && _cents.abs() <= 25.0) {
        _pendingInTuneTicks++;
      }
    }
  }

  void _validatePerformance() {
    if (_isCountingIn || _expectedNote == null || _currentSubTick == -1) {
      _isNoteCorrect = false;
      return;
    }

    if (_expectedNote!.isRest) {
      _isNoteCorrect = _noteName == "--" || _frequency < 50;
      _measureHistory[_currentSubTick] = PlayedRecord(
        "",
        0,
        _isNoteCorrect,
        isRest: true,
      );
    } else {
      final targetSoundingNote = _transpositionService.getSoundingNote(
        _expectedNote!.noteName,
        _activeInstrument,
      );

      if (_noteName == "--") {
        _isNoteCorrect = false;
      } else {
        _isNoteCorrect =
            _noteName.toLowerCase() == targetSoundingNote.toLowerCase();
      }

      if (_isNoteCorrect) {
        _measureHistory[_currentSubTick] = PlayedRecord(
          _noteName,
          _cents,
          true,
        );
      } else if (_noteName != "--") {
        _measureHistory[_currentSubTick] = PlayedRecord(
          _noteName,
          _cents,
          false,
        );
      }
    }
  }

  @override
  Future<void> toggleRecording() async {
    if (_isRecording) {
      await _pitchService.stopRecording();
      _silenceTimer?.cancel();
      _isRecording = false;
      _frequency = 0.0;
      _noteName = "--";
      _hasWorkerSpectralTelemetry = false;
      _activeTimbreAnalysis = TimbreAnalysisResult.empty;
      _publishSpectrumTelemetry(
        const <double>[],
        sampleRateHz: effectiveSampleRateHz,
        timbreAnalysis: TimbreAnalysisResult.empty,
        immediate: true,
      );
    } else {
      _lastCaptureErrorMessage = null;
      _hasWorkerSpectralTelemetry = false;
      try {
        _pitchService.setChordRecognitionEnabled(_isChordRecognitionActive);
        _pitchService.setReferencePitch(_referencePitch);
        await _pitchService.startRecording();
        _effectiveSampleRateHz = _pitchService.effectiveSampleRate.toDouble();
        _isRecording = true;
      } catch (e, st) {
        _isRecording = false;
        _frequency = 0.0;
        _noteName = "--";
        _lastCaptureErrorMessage = _describeCaptureError(e);
        _logger.warning(
          'TunerViewModel',
          'Fallo al activar captura de microfono',
          error: e,
          stackTrace: st,
        );
      }
    }
    _publishPitchTelemetry(immediate: true);
    _updateTelemetry(immediate: true);
    notifyListeners();
  }

  Future<void> startSongWithCountIn() async {
    if (_isMetronomePlaying) {
      _isMetronomePlaying = false;
      await _metronomeService.stop();
      if (_isPracticeMode && _activeEvaluations.isNotEmpty) {
        _generatePracticeReport();
      }
      resetSongState();
    } else {
      _isCountingIn = true;
      _countInBeat = 1;
      _currentSubTick = -1;
      _measureHistory.clear();
      _lastEvaluatedNote = null;
      _activeEvaluations.clear();
      _isMetronomePlaying = true;
      final ts = currentMeasureTimeSignature;
      final metro = _metronomeService;
      if (metro is IMeteredMetronomeService) {
        await metro.startWithMeter(
          _bpm,
          ticksPerMeasure: ts.totalTicks,
          meterDenominator: ts.denominator,
        );
      } else {
        await metro.start(_bpm, ticksPerMeasure: ts.totalTicks);
      }
    }
    notifyListeners();
  }

  void togglePracticeMode() {
    _isPracticeMode = !_isPracticeMode;
    if (_isPracticeMode) {
      _activeEvaluations.clear();
      _lastEvaluatedNote = null;
    }
    notifyListeners();
  }

  void toggleSmartWait() {
    _isSmartWaitEnabled = !_isSmartWaitEnabled;
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void _generatePracticeReport() {
    if (_activeEvaluations.isEmpty) return;

    final prev = _sessionHistory.isNotEmpty ? _sessionHistory.last : null;
    final report = _evaluatorService.generateReport(
      songTitle: _activePackage.title,
      instrumentName: _activeInstrument.name,
      evaluations: List.unmodifiable(_activeEvaluations),
      previousSession: prev,
      recording: _recorderController.activeRecording,
    );
    _lastReport = report;
    _sessionHistory.add(report);
    unawaited(_triggerAutoSave());
  }

  void completeManualPracticeSession() {
    if (_activeEvaluations.isNotEmpty) {
      _generatePracticeReport();
      notifyListeners();
    }
  }

  void updateBpm(int newBpm) {
    _bpm = newBpm.clamp(20, 300);
    _scorePlaybackCoordinator.bpm = _bpm.toDouble();
    if (_isMetronomePlaying) {
      final ts = currentMeasureTimeSignature;
      unawaited(
        _metronomeService.stop().then((_) {
          if (_isMetronomePlaying && !_isDisposed) {
            final metro = _metronomeService;
            if (metro is IMeteredMetronomeService) {
              unawaited(
                metro.startWithMeter(
                  _bpm,
                  ticksPerMeasure: ts.totalTicks,
                  meterDenominator: ts.denominator,
                ),
              );
            } else {
              unawaited(metro.start(_bpm, ticksPerMeasure: ts.totalTicks));
            }
          }
        }),
      );
    }
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  void incrementBpm([int step = 1]) => updateBpm(_bpm + step);
  void decrementBpm([int step = 1]) => updateBpm(_bpm - step);

  /// Registra una pulsación manual en el motor de Tap Tempo y calibra automáticamente el metrónomo.
  void recordTapTempo([int? timestampMs]) {
    final result = _tapTempoEngine.recordTap(timestampMs);
    _lastTapTempoResult = result;
    if (result.isCalibrated) {
      updateBpm(result.bpm);
    } else {
      notifyListeners();
    }
  }

  /// Limpia la sesión actual del motor de Tap Tempo.
  void resetTapTempo() {
    _tapTempoEngine.reset();
    _lastTapTempoResult = null;
    notifyListeners();
  }

  IScoreParserService get scoreImporterService => _scoreImporterService;

  /// Importa una partitura externa (MusicXML, MIDI, ABC, PDF) o audio (WAV, MP3, FLAC, OGG, M4A) a partir de su contenido en bytes.
  Future<ParsedScoreResult?> importScoreFromBytes(
    Uint8List bytes,
    String fileName,
  ) async {
    _lastImportError = null;
    _isImportingFile = true;
    notifyListeners();

    try {
      Uint8List effectiveBytes = bytes;
      String effectiveFileName = fileName;
      final dotIdx = fileName.lastIndexOf('.');
      final ext = dotIdx >= 0
          ? fileName.substring(dotIdx + 1).toLowerCase()
          : '';
      final isCompressedAudio = _audioTranscoder.isSupportedCompressedExtension(
        ext,
      );
      if (isCompressedAudio) {
        final transcodedWav = await _audioTranscoder.transcodeToWav16BitPcm(
          bytes,
          fileExtension: ext,
        );
        if (transcodedWav == null || transcodedWav.isEmpty) {
          _lastImportError =
              'No se pudo decodificar el archivo de audio "$fileName" (.$ext). Verifique que sea un archivo de audio válido.';
          _logger.warning(
            'TunerViewModel',
            'No se pudo decodificar el audio comprimido "$fileName" (.$ext).',
          );
          return null;
        }
        effectiveBytes = transcodedWav;
        final baseTitle = dotIdx >= 0
            ? fileName.substring(0, dotIdx)
            : fileName;
        effectiveFileName = '$baseTitle.wav';
      }

      final result = await _scoreImporterService.parseScoreData(
        bytes: effectiveBytes,
        fileName: effectiveFileName,
      );
      addSongPackage(result.package);
      _workspaceScores.removeWhere((p) => p.id == result.package.id);
      _workspaceScores.insert(0, result.package);

      if (_workspaceFileSystem != null) {
        try {
          final isAudioFile =
              isCompressedAudio ||
              ext == 'wav' ||
              ext == 'pcm' ||
              ext == 'aif' ||
              ext == 'aiff';
          final folderName = isAudioFile
              ? 'Tomas de Audio & WAV'
              : 'Partituras & Notación';
          final targetFolder = '/$folderName';
          final fileType = isAudioFile
              ? StudioFileType.audioWav
              : StudioFileType.score;

          String? targetFolderId;
          for (final node in _workspaceFileSystem.rootFolder.children) {
            if (node.relativePath == targetFolder || node.name == folderName) {
              targetFolderId = node.id;
              break;
            }
          }
          targetFolderId ??= _workspaceFileSystem
              .createFolder(
                name: folderName,
                parentFolderId: _workspaceFileSystem.rootFolder.id,
              )
              .id;

          _workspaceFileSystem.createFile(
            name: effectiveFileName,
            parentFolderId: targetFolderId,
            fileType: fileType,
            sizeBytes: effectiveBytes.length,
            initialBytes: effectiveBytes,
          );
        } catch (fsError) {
          _logger.warning(
            'TunerViewModel',
            'No se pudo persistir copia de "$effectiveFileName" en el proyecto: $fsError',
          );
        }
      }

      await _triggerAutoSave();
      return result;
    } catch (e) {
      _lastImportError = 'No se pudo importar "$fileName": $e';
      _logger.warning('TunerViewModel', "Error al importar partitura: $e");
      return null;
    } finally {
      _isImportingFile = false;
      notifyListeners();
    }
  }

  /// Crea una nueva partitura en blanco de conservatorio y la agrega al espacio de trabajo.
  SongPackage createWorkspaceScore({
    required String title,
    required int bpm,
    required TimeSignature timeSignature,
    int initialMeasures = 4,
  }) {
    final validMeasures = List.generate(
      math.max(1, initialMeasures),
      (idx) => MeasureEntity(
        index: idx,
        timeSignature: timeSignature,
        notes: [
          HierarchicalNote.rest(
            startTick: 0,
            durationTicks: timeSignature.totalTicks,
          ),
        ],
      ),
    );

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: validMeasures,
    );

    final pkg = SongPackage(
      id: 'pkg_${DateTime.now().microsecondsSinceEpoch}_${++_workspaceIdSequence}',
      title: title,
      composer: 'Compositor Tunner',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.beginner,
      defaultBpm: bpm,
      score: score,
      tracks: const [],
    );

    _workspaceScores.removeWhere((s) => s.id == pkg.id);
    _workspaceScores.insert(0, pkg);
    addSongPackage(pkg);
    unawaited(_triggerAutoSave());
    notifyListeners();
    return pkg;
  }

  /// Importa una obra maestra canónica directamente al espacio de trabajo activo.
  SongPackage importPresetToWorkspace(SongPackage preset) {
    final cloned = preset.copyWith(
      id: 'score_${DateTime.now().microsecondsSinceEpoch}_${++_workspaceIdSequence}',
    );
    _workspaceScores.removeWhere((s) => s.id == cloned.id);
    _workspaceScores.insert(0, cloned);
    addSongPackage(cloned);
    unawaited(_triggerAutoSave());
    notifyListeners();
    return cloned;
  }

  /// Elimina una partitura del espacio de trabajo del usuario.
  void deleteWorkspaceScore(String id) {
    _workspaceScores.removeWhere((s) => s.id == id);
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  /// Abre el selector nativo del sistema de archivos para importar partituras o audio (MP3, WAV, FLAC, OGG, MusicXML, MIDI, ABC, PDF).
  Future<ParsedScoreResult?> importScoreFromFilePicker() async {
    _lastImportError = null;
    try {
      final picked = await _platformFileGateway.pickFile(
        allowedExtensions: const [
          'mp3',
          'wav',
          'flac',
          'ogg',
          'm4a',
          'aac',
          'opus',
          'musicxml',
          'xml',
          'mxl',
          'mid',
          'midi',
          'abc',
          'pdf',
        ],
      );

      if (picked == null) {
        _lastImportError = null;
        return null;
      }

      if (picked.bytes == null || picked.bytes!.isEmpty) {
        _lastImportError =
            'El archivo seleccionado "${picked.name}" está vacío o no pudo leerse.';
        notifyListeners();
        return null;
      }

      final parsed = await importScoreFromBytes(picked.bytes!, picked.name);
      return parsed;
    } catch (e) {
      _lastImportError = 'Error al seleccionar archivo: $e';
      _logger.warning(
        'TunerViewModel',
        "Error al seleccionar archivo en FilePicker: $e",
      );
      notifyListeners();
      return null;
    }
  }

  /// Guarda un nuevo preset de afinación acústica y lo persiste offline.
  void saveCustomTuningPreset(TuningPresetEntity preset) {
    _tuningPresets.removeWhere((p) => p.id == preset.id);
    _tuningPresets.insert(0, preset);
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  /// Elimina un preset de afinación del usuario.
  void deleteCustomTuningPreset(String id) {
    _tuningPresets.removeWhere((p) => p.id == id);
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  /// Aplica de forma inmediata la calibración y temperamento de un preset.
  void applyTuningPreset(TuningPresetEntity preset) {
    setReferencePitch(preset.referencePitchHz);
    if (preset.temperamentId.isNotEmpty) {
      setTemperament(preset.temperamentId);
    }
    setTemperamentRoot(preset.rootKey);
  }

  /// Elimina una grabación de práctica y actualiza la persistencia offline.
  void deletePracticeRecording(String id) {
    _recorderController.deletePracticeRecordingById(id);
  }

  void addSongPackage(SongPackage package) {
    _curatedLibrary.removeWhere((p) => p.id == package.id);
    _curatedLibrary.insert(0, package);
    loadSongPackage(package);
  }

  void loadSongPackage(SongPackage package) {
    _activePackage = package;
    _bpm = package.defaultBpm;
    _customTimeSignatureOverride = null;

    _mixerConsole = MixerConsoleEntity(
      metronomeTrack: _mixerConsole.metronomeTrack,
      stems: package.tracks,
    );

    if (_vocalPedagogyController.isMinusOneActive) {
      _mixerConsole = _vocalPedagogyController.setMinusOneUserTrack(
        activePackage: package,
        mixerConsole: _mixerConsole,
        trackId: _vocalPedagogyController.activeMinusOneSession!.userTrackId,
      );
    }

    resetSongState();
    _syncActivePackageToScoreSession();
    notifyListeners();
  }

  void resetSongState() {
    _isCountingIn = false;
    _countInBeat = 0;
    _currentSubTick = -1;
    _currentMeasureIndex = 0;
    _measureHistory.clear();
    _lastEvaluatedNote = null;
    _activeEvaluations.clear();
  }

  void selectMeasure(int measureIndex) {
    final maxMeasures = _activePackage.totalMeasures;
    if (measureIndex >= 0 && measureIndex < maxMeasures) {
      _currentMeasureIndex = measureIndex;
      _currentSubTick = -1;
      _measureHistory.clear();
      _lastEvaluatedNote = null;
      notifyListeners();
    }
  }

  void nextMeasure() {
    final maxMeasures = _activePackage.totalMeasures;
    selectMeasure((_currentMeasureIndex + 1) % maxMeasures);
  }

  void previousMeasure() {
    final maxMeasures = _activePackage.totalMeasures;
    selectMeasure((_currentMeasureIndex - 1 + maxMeasures) % maxMeasures);
  }

  void setPalette(TunnerThemePalette palette) {
    _currentPalette = palette;
    _themeMode = palette.mode;
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void setThemeMode(TunnerThemeMode mode) {
    _themeMode = mode;
    _currentPalette = TunnerThemePalette.fromMode(mode);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  /// Activa una paleta cromática de la aplicación a partir de su ID o nombre descriptivo.
  void setPaletteById(String paletteId) {
    final query = paletteId.toLowerCase();
    for (final palette in TunnerThemePalette.allPresets) {
      if (palette.id.toLowerCase() == query ||
          palette.displayName.toLowerCase().contains(query)) {
        setPalette(palette);
        return;
      }
    }
  }

  void addCustomPalette(TunnerThemePalette palette) {
    _customPalettes.removeWhere((p) => p.id == palette.id);
    _customPalettes.add(palette);
    _currentPalette = palette;
    _themeMode = palette.mode;
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void updateCustomPalette(TunnerThemePalette palette) {
    final index = _customPalettes.indexWhere((p) => p.id == palette.id);
    if (index != -1) {
      _customPalettes[index] = palette;
    } else {
      _customPalettes.add(palette);
    }
    if (_currentPalette.id == palette.id) {
      _currentPalette = palette;
    }
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void deleteCustomPalette(String paletteId) {
    _customPalettes.removeWhere((p) => p.id == paletteId);
    if (_currentPalette.id == paletteId) {
      _currentPalette = TunnerThemePalette.obsidianStudio;
      _themeMode = TunnerThemeMode.obsidianStudio;
    }
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  bool importPaletteFromJson(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is Map<String, dynamic>) {
        final imported = TunnerThemePalette.fromJson(decoded);
        addCustomPalette(imported);
        return true;
      }
      return false;
    } catch (e, st) {
      _logger.warning(
        'TunerViewModel',
        'Error al importar paleta JSON: $e',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  void setCustomTimeSignature(TimeSignature? signature) {
    _customTimeSignatureOverride = signature;
    final wasPlaying = _isMetronomePlaying;
    resetSongState();
    if (wasPlaying) {
      _isMetronomePlaying = true;
      final ts = currentMeasureTimeSignature;
      unawaited(
        _metronomeService.stop().then((_) {
          if (_isMetronomePlaying && !_isDisposed) {
            final metro = _metronomeService;
            if (metro is IMeteredMetronomeService) {
              unawaited(
                metro.startWithMeter(
                  _bpm,
                  ticksPerMeasure: ts.totalTicks,
                  meterDenominator: ts.denominator,
                ),
              );
            } else {
              unawaited(metro.start(_bpm, ticksPerMeasure: ts.totalTicks));
            }
          }
        }),
      );
    }
    notifyListeners();
  }

  void setTrackVolume(String trackId, double volume) {
    _mixerConsole = _mixerConsole.copyWithTrackVolume(trackId, volume);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void toggleTrackMute(String trackId) {
    _mixerConsole = _mixerConsole.toggleMute(trackId);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void toggleTrackSolo(String trackId) {
    _mixerConsole = _mixerConsole.toggleSolo(trackId);
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  @override
  void playReferenceTone([String noteName = "La4"]) {
    if (_audioSynthesizer.isDiapasonPlaying) {
      unawaited(_audioSynthesizer.stopDiapasonTone());
      notifyListeners();
      return;
    }
    final double freq = NoteEntity.frequencyForNote(
      noteName,
      a4Ref: _referencePitch,
    );
    if (freq > 0) {
      unawaited(_audioSynthesizer.startDiapasonTone(freq));
      notifyListeners();
    }
  }

  Timer? _bpmRampTimer;
  bool _isBpmRampActive = false;
  bool get isBpmRampActive => _isBpmRampActive;

  bool _isWarmupActive = false;
  bool get isWarmupActive => _isWarmupActive;
  Timer? _warmupTimer;
  int _warmupRemainingSeconds = 0;
  int get warmupRemainingSeconds => _warmupRemainingSeconds;
  int _warmupStepIndex = 0;
  int get warmupStepIndex => _warmupStepIndex;
  static const List<int> _circleOfFifthsKeys = [
    0,
    7,
    2,
    9,
    4,
    11,
    6,
    1,
    8,
    3,
    10,
    5,
  ];

  static const double autoRecordRmsThreshold = 0.03;
  bool _isAutoRecordArmed = false;
  bool get isAutoRecordArmed => _isAutoRecordArmed;

  /// Arma la auto-grabación para iniciar automáticamente al detectar señal por encima del umbral RMS.
  void armAutoRecord() {
    _isAutoRecordArmed = true;
    if (!_isRecording) {
      unawaited(toggleRecording());
    }
    notifyListeners();
  }

  /// Desarma la auto-grabación en espera.
  void disarmAutoRecord() {
    _isAutoRecordArmed = false;
    notifyListeners();
  }

  /// Inicia una rampa progresiva de tempo que incrementa [stepBpm] periódicamente cada [measuresInterval] compases.
  void startProgressiveBpmRamp({int stepBpm = 2, int measuresInterval = 4}) {
    stopProgressiveBpmRamp();
    _isBpmRampActive = true;
    if (!isMetronomeActive) {
      toggleMetronome();
    }
    void scheduleNextRamp() {
      if (!_isBpmRampActive) return;
      final secondsPerMeasure = (60.0 / math.max(30.0, _bpm.toDouble())) * 4.0;
      final duration = Duration(
        milliseconds: (secondsPerMeasure * measuresInterval * 1000).toInt(),
      );
      _bpmRampTimer?.cancel();
      _bpmRampTimer = Timer(duration, () {
        if (!_isBpmRampActive) return;
        incrementBpm(stepBpm);
        scheduleNextRamp();
      });
    }

    scheduleNextRamp();
    notifyListeners();
  }

  /// Detiene la rampa progresiva de tempo.
  void stopProgressiveBpmRamp() {
    _bpmRampTimer?.cancel();
    _bpmRampTimer = null;
    _isBpmRampActive = false;
    notifyListeners();
  }

  /// Inicia una rutina guiada de calentamiento de 5 minutos (300 s) en círculo de quintas con dron armónico.
  void startGuidedWarmupRoutine() {
    _warmupTimer?.cancel();
    _isWarmupActive = true;
    _warmupRemainingSeconds = 300;
    _warmupStepIndex = 0;
    _droneConfig = _droneConfig.copyWith(
      rootNoteIndex: _circleOfFifthsKeys[0],
      includeFifth: true,
    );
    if (!_isRecording) {
      unawaited(toggleRecording());
    }
    if (!isDronePlaying) {
      unawaited(toggleDrone());
    } else {
      unawaited(_refreshDronePlayback());
    }
    _warmupTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isWarmupActive) return;
      _warmupRemainingSeconds--;
      if (_warmupRemainingSeconds <= 0) {
        stopGuidedWarmupRoutine();
        return;
      }
      final elapsed = 300 - _warmupRemainingSeconds;
      final nextStep = (elapsed ~/ 25).clamp(0, _circleOfFifthsKeys.length - 1);
      if (nextStep != _warmupStepIndex) {
        _warmupStepIndex = nextStep;
        _droneConfig = _droneConfig.copyWith(
          rootNoteIndex: _circleOfFifthsKeys[nextStep],
          includeFifth: true,
        );
        if (isDronePlaying) {
          unawaited(_refreshDronePlayback());
        }
      }
      notifyListeners();
    });
    notifyListeners();
  }

  /// Detiene la rutina guiada de calentamiento.
  void stopGuidedWarmupRoutine() {
    _warmupTimer?.cancel();
    _warmupTimer = null;
    _isWarmupActive = false;
    _warmupRemainingSeconds = 0;
    if (isDronePlaying) {
      unawaited(toggleDrone());
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  void _publishPitchTelemetry({bool immediate = false}) {
    if (_isDisposed) return;
    _telemetryBus.publishPitch(
      AcousticPitchTelemetry(
        frequency: _frequency,
        cents: _cents,
        noteName: _noteName,
      ),
      immediate: immediate,
    );
  }

  void _publishChordTelemetry({bool immediate = false}) {
    if (_isDisposed) return;
    _telemetryBus.publishChord(
      AcousticChordTelemetry(
        chord: _recognizedChord,
        chromaVector: _activeChromaVector,
        multiToneResult: _multiToneResult,
      ),
      immediate: immediate,
    );
  }

  void _publishSpectrumTelemetry(
    List<double> samples, {
    double? sampleRateHz,
    TimbreAnalysisResult? timbreAnalysis,
    bool immediate = false,
  }) {
    if (_isDisposed) return;
    final double resolvedRate = sampleRateHz ?? effectiveSampleRateHz;
    _telemetryBus.publishSpectrum(
      AcousticSpectrumTelemetry(
        audioSamples: samples,
        chromaVector: _activeChromaVector,
        sampleRateHz: resolvedRate,
        timbreAnalysis: timbreAnalysis ?? _activeTimbreAnalysis,
      ),
      immediate: immediate,
    );
  }

  void _updateTelemetry({bool immediate = false}) {
    if (_isDisposed) return;
    _telemetryBus.publishSnapshot(
      TunerAcousticTelemetry(
        frequency: _frequency,
        cents: _cents,
        noteName: _noteName,
        micRmsLevel: _currentMicRmsLevel,
        isRecording: _isRecording,
      ),
      immediate: immediate,
    );
  }

  @visibleForTesting
  void emitTelemetryForTesting({required double frequency}) {
    _frequency = frequency;
    _publishPitchTelemetry();
    _updateTelemetry();
  }

  // --- Delegación hacia PracticeRecorderController ---
  Future<void> startPracticeRecording() =>
      _recorderController.startPracticeRecording();

  Future<void> stopPracticeRecording() => _recorderController
      .stopPracticeRecording(songTitle: _activePackage.title, bpm: _bpm);

  Future<void> togglePracticeRecording() => _recorderController
      .togglePracticeRecording(songTitle: _activePackage.title, bpm: _bpm);

  Future<void> playActiveRecording([
    PracticeRecordingEntity? targetRecording,
  ]) =>
      _recorderController.playActiveRecording(targetRecording: targetRecording);

  Future<void> pauseActiveRecording() =>
      _recorderController.pauseActiveRecording();

  Future<void> stopActiveRecordingPlayback() =>
      _recorderController.stopActiveRecordingPlayback();

  Future<void> seekPlayback(Duration position) =>
      _recorderController.seekPlayback(position);

  Future<void> setPlaybackSpeed(double speed) =>
      _recorderController.setPlaybackSpeed(speed);

  void discardActiveRecording() => _recorderController.discardActiveRecording();

  void selectComparisonTakes({String? takeAId, String? takeBId}) =>
      _recorderController.selectComparisonTakes(
        takeAId: takeAId,
        takeBId: takeBId,
      );

  void addPracticeTake(PracticeTakeEntity take) =>
      _recorderController.addPracticeTake(take);

  void setTakeMute(String takeId, bool isMuted) =>
      _recorderController.setTakeMute(takeId, isMuted);

  void setTakeSolo(String takeId, bool isSolo) =>
      _recorderController.setTakeSolo(takeId, isSolo);

  void setTakeGain(String takeId, double gain) =>
      _recorderController.setTakeGain(takeId, gain);

  Future<void> playTakeAudio(PracticeTakeEntity take) =>
      _recorderController.playTakeAudio(take);

  Future<void> loadPersistedState() async {
    await _recorderController.loadSettingsInto((settings) {
      _referencePitch = settings.referencePitch.clamp(415.0, 466.0);
      _isSmartWaitEnabled = settings.isSmartWaitEnabled;
      if (settings.bpm >= 20 && settings.bpm <= 300) {
        _bpm = settings.bpm;
        _scorePlaybackCoordinator.bpm = _bpm.toDouble();
      }

      if (settings.customPalettes.isNotEmpty) {
        _customPalettes.clear();
        _customPalettes.addAll(
          settings.customPalettes.map(TunnerThemePalette.fromPaletteData),
        );
      }

      final targetPalette = availablePalettes.firstWhere(
        (p) => p.id == settings.selectedThemeId,
        orElse: () => TunnerThemePalette.obsidianStudio,
      );
      _currentPalette = targetPalette;
      _themeMode = targetPalette.mode;

      final restoredStudioThemeId = settings.activeStudioThemeId.trim();
      if (restoredStudioThemeId.isNotEmpty) {
        _activeStudioThemeId = restoredStudioThemeId;
        _onStudioThemeIdChanged?.call(_activeStudioThemeId);
      }

      final targetInstrument = InstrumentProfileEntity.standardInstruments
          .firstWhere(
            (inst) => inst.id == settings.selectedInstrumentId,
            orElse: () => InstrumentProfileEntity.flute,
          );
      _activeInstrument = targetInstrument;
      _displayMode = settings.displayMode;
      _selectedTemperament = TemperamentEngine.getById(
        settings.selectedTemperamentId,
      );
      _temperamentRootKey = settings.temperamentRootKey;
      _learnerProfile = settings.learnerProfile;
      _activeWorkspace = settings.activeWorkspace;
      _dspEngineName = settings.dspEngineName;
      _targetRenderFps = settings.targetRenderFps;
      _centsPrecision = settings.centsPrecision;
      _workspaceConfiguration =
          settings.workspaceConfiguration ??
          WorkspaceConfigurationEntity.defaultFor(_activeWorkspace);

      if (settings.sessionHistory.isNotEmpty) {
        _sessionHistory.clear();
        _sessionHistory.addAll(settings.sessionHistory);
        _lastReport = _sessionHistory.last;
      }

      if (settings.tuningPresets.isNotEmpty) {
        _tuningPresets.clear();
        _tuningPresets.addAll(settings.tuningPresets);
      }

      if (settings.workspaceScores.isNotEmpty) {
        _workspaceScores.clear();
        _workspaceScores.addAll(settings.workspaceScores);

        SongPackage? restoredActive;
        if (settings.activeScoreId != null) {
          restoredActive = _workspaceScores
              .where((s) => s.id == settings.activeScoreId)
              .firstOrNull;
        }
        restoredActive ??= _workspaceScores
            .where((s) => s.id == _activePackage.id)
            .firstOrNull;
        restoredActive ??= _workspaceScores.first;
        _activePackage = restoredActive;
      }

      if (settings.earTrainingItemsJson.isNotEmpty) {
        ebbinghausEngine.restoreFromItemsJson(settings.earTrainingItemsJson);
      }
      if (settings.taskStatuses.isNotEmpty) {
        _taskStatuses
          ..clear()
          ..addAll(settings.taskStatuses);
      }
      if (settings.completedLessonIds.isNotEmpty) {
        _completedLessonIds
          ..clear()
          ..addAll(settings.completedLessonIds);
      }

      if (_shouldSeedDefaults) {
        _seedDefaultWorkspaceIfEmpty();
      }

      if (settings.mixerConsole != null) {
        _mixerConsole = settings.mixerConsole!;
      } else if (settings.workspaceScores.isNotEmpty) {
        _mixerConsole = MixerConsoleEntity(
          metronomeTrack: _mixerConsole.metronomeTrack,
          stems: _activePackage.tracks,
        );
      }

      _micProfile = settings.micCalibrationProfile;
      _acousticRigorProfile = settings.acousticRigorProfile;
      _isInstrumentIsolationActive =
          _acousticRigorProfile.enableInstrumentIsolation;
      _pitchService.updateCalibrationProfile(_micProfile);
      _pitchService.setReferencePitch(_referencePitch);
      _syncInstrumentAcousticFilter();

      notifyListeners();
    });
  }

  void _seedDefaultWorkspaceIfEmpty() {
    if (_workspaceScores.isEmpty && _curatedLibrary.isNotEmpty) {
      _workspaceScores.addAll(_curatedLibrary.take(3));
    }
    _recorderController.seedDefaultRecordingsIfEmpty();
    if (_tuningPresets.isEmpty) {
      _tuningPresets.addAll([
        TuningPresetEntity(
          id: 'preset_philharmonic_442',
          name: 'Afinación Filarmónica',
          referencePitchHz: 442.0,
          temperamentId: 'equal',
          rootKey: 0,
          description: 'Estándar orquestal europeo moderno (442 Hz)',
          createdAt: DateTime.now().subtract(const Duration(days: 1)),
        ),
        TuningPresetEntity(
          id: 'preset_baroque_415',
          name: 'Afinación Barroca',
          referencePitchHz: 415.0,
          temperamentId: 'werckmeister_iii',
          rootKey: 0,
          description:
              'Afinación historicista barroca a 415 Hz en Werckmeister III',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
        ),
      ]);
    }
  }

  Future<void> savePersistedState() => _triggerAutoSave();

  Future<void> _triggerAutoSave() {
    final settings = AppUserSettingsEntity(
      referencePitch: _referencePitch,
      selectedThemeId: _currentPalette.id,
      activeStudioThemeId: _activeStudioThemeId,
      selectedInstrumentId: _activeInstrument.id,
      bpm: _bpm,
      isSmartWaitEnabled: _isSmartWaitEnabled,
      displayMode: _displayMode,
      selectedTemperamentId: _selectedTemperament.id,
      temperamentRootKey: _temperamentRootKey,
      customPalettes: _customPalettes,
      sessionHistory: _sessionHistory,
      recordingHistory: _recorderController.rawRecordingHistory,
      multiTrackSession: _recorderController.multiTrackSession,
      tuningPresets: _tuningPresets,
      workspaceScores: _workspaceScores,
      learnerProfile: _learnerProfile,
      activeWorkspace: _activeWorkspace,
      micCalibrationProfile: _micProfile,
      acousticRigorProfile: _acousticRigorProfile,
      dspEngineName: _dspEngineName,
      targetRenderFps: _targetRenderFps,
      centsPrecision: _centsPrecision,
      workspaceConfiguration: _workspaceConfiguration,
      earTrainingItemsJson: ebbinghausEngine.exportItemsJson(),
      taskStatuses: Map<String, String>.from(_taskStatuses),
      completedLessonIds: List<String>.from(_completedLessonIds),
      mixerConsole: _mixerConsole,
      activeScoreId: _activePackage.id,
    );
    return _recorderController.saveSettings(settings);
  }

  PedagogicalTaskEntity? get activePedagogicalTask => _activePedagogicalTask;
  Map<String, String> get taskStatuses => Map.unmodifiable(_taskStatuses);
  List<String> get completedLessonIds => List.unmodifiable(_completedLessonIds);

  void recordEarTrainingAnswer(
    MusicalInterval targetInterval,
    EarTrainingAnswerResult result,
  ) {
    final itemId = TunerCalibrationAndDroneHelper.mapIntervalToEbbinghausId(
      targetInterval,
    );
    if (ebbinghausEngine.getItem(itemId) != null) {
      ebbinghausEngine.submitAnswer(
        itemId,
        isCorrect: result.isCorrect,
        centsError: result.centsDeviation,
        responseTimeSeconds: (result.responseTimeMs / 1000.0).clamp(0.1, 30.0),
      );
      unawaited(_triggerAutoSave());
      notifyListeners();
    }
  }

  void startPedagogicalTask(PedagogicalTaskEntity task) {
    _activePedagogicalTask = task;
    _taskStatuses[task.code.formatted] = TaskCompletionStatus.inProgress.name;
    if (task.code.domain == TaskDomain.rhythm) {
      _isPracticeMode = true;
    } else if (task.steps.isNotEmpty) {
      _vocalPedagogyController.adaptActiveLessonToInstrument(
        _activeInstrument,
        toleranceCents: task.steps.first.toleranceCents,
      );
    }
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  void markLessonCompleted(String lessonId) {
    if (!_completedLessonIds.contains(lessonId)) {
      _completedLessonIds.add(lessonId);
    }
    if (_activePedagogicalTask != null) {
      _taskStatuses[_activePedagogicalTask!.code.formatted] =
          TaskCompletionStatus.completed.name;
    }
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  void _commitActiveScoreMutation() {
    final workspaceIdx = _workspaceScores.indexWhere(
      (s) => s.id == _activePackage.id,
    );
    if (workspaceIdx >= 0) {
      _workspaceScores[workspaceIdx] = _activePackage;
    } else {
      _workspaceScores.insert(0, _activePackage);
    }
    final curatedIdx = _curatedLibrary.indexWhere(
      (s) => s.id == _activePackage.id,
    );
    if (curatedIdx >= 0) {
      _curatedLibrary[curatedIdx] = _activePackage;
    }
    unawaited(_triggerAutoSave());
    _syncActivePackageToScoreSession();
  }

  void _syncActivePackageToScoreSession() {
    if (_isApplyingRemoteScoreSync) return;
    final callback = onScoreSessionUpdated;
    if (callback != null) {
      callback(
        _activePackage.score,
        scoreId: _activePackage.id,
        composer: _activePackage.composer,
      );
    } else if (_activePackage.id == _scoreSession.activeScoreId) {
      _scoreSession.updateActiveScore(
        _activePackage.score,
        composer: _activePackage.composer,
        songPackage: _activePackage,
      );
    } else {
      _scoreSession.setActiveScore(
        _activePackage.score,
        scoreId: _activePackage.id,
        composer: _activePackage.composer,
        songPackage: _activePackage,
      );
    }
  }

  // --- Delegación hacia ScoreEditorController ---
  @override
  bool get canUndoScoreEdit => _scoreEditorController.canUndoScoreEdit;
  @override
  bool get canRedoScoreEdit => _scoreEditorController.canRedoScoreEdit;
  int get scoreUndoCount => _scoreEditorController.scoreUndoCount;
  int get scoreRedoCount => _scoreEditorController.scoreRedoCount;
  ExportBundleResult? get lastExportBundle =>
      _scoreEditorController.lastExportBundle;
  bool get isExportingStems => _scoreEditorController.isExportingStems;

  @override
  void insertOrUpdateScoreNote({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required String noteName,
    bool playAudibleFeedback = true,
  }) {
    _activePackage = _scoreEditorController.insertOrUpdateScoreNote(
      activePackage: _activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
      referencePitch: _referencePitch,
      bpm: _bpm,
      playAudibleFeedback: playAudibleFeedback,
    );
    _validatePerformance();
    _commitActiveScoreMutation();
    notifyListeners();
  }

  @override
  void insertScoreChordNotes({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required List<String> noteNames,
    bool playAudibleFeedback = true,
  }) {
    _activePackage = _scoreEditorController.insertScoreChordNotes(
      activePackage: _activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteNames: noteNames,
      referencePitch: _referencePitch,
      bpm: _bpm,
      playAudibleFeedback: playAudibleFeedback,
    );
    _validatePerformance();
    _commitActiveScoreMutation();
    notifyListeners();
  }

  @override
  void deleteScoreNote({required int measureIndex, required int startTick}) {
    _activePackage = _scoreEditorController.deleteScoreNote(
      activePackage: _activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
    );
    _commitActiveScoreMutation();
    notifyListeners();
  }

  @override
  void undoScoreEdit() {
    final prev = _scoreEditorController.undoScoreEdit(_activePackage);
    if (prev != null) {
      _activePackage = prev;
      _commitActiveScoreMutation();
      notifyListeners();
    }
  }

  @override
  void redoScoreEdit() {
    final next = _scoreEditorController.redoScoreEdit(_activePackage);
    if (next != null) {
      _activePackage = next;
      _commitActiveScoreMutation();
      notifyListeners();
    }
  }

  @override
  void addScoreMeasure() {
    _activePackage = _scoreEditorController.addScoreMeasure(_activePackage);
    _commitActiveScoreMutation();
    notifyListeners();
  }

  @override
  void removeScoreMeasure(int measureIndex) {
    _activePackage = _scoreEditorController.removeScoreMeasure(
      _activePackage,
      measureIndex,
    );
    if (_currentMeasureIndex >= _activePackage.totalMeasures) {
      _currentMeasureIndex = _activePackage.totalMeasures - 1;
    }
    _commitActiveScoreMutation();
    notifyListeners();
  }

  void transposeActiveScore(int semitones) {
    final transposed = _scoreEditorController.transposeActiveScore(
      _activePackage,
      semitones,
    );
    if (transposed != null) {
      _activePackage = transposed;
      _commitActiveScoreMutation();
      notifyListeners();
    }
  }

  void transposeActiveScoreForInstrument(
    InstrumentProfileEntity targetInstrument,
  ) {
    final transposed = _scoreEditorController.transposeActiveScoreForInstrument(
      _activePackage,
      targetInstrument,
    );
    if (transposed != null) {
      _activePackage = transposed;
      _commitActiveScoreMutation();
      notifyListeners();
    }
  }

  @override
  String exportActiveScoreToMusicXml() =>
      _scoreEditorController.exportActiveScoreToMusicXml(_activePackage);

  Uint8List exportActiveScoreToMidi() =>
      _scoreEditorController.exportActiveScoreToMidi(_activePackage);

  @override
  String exportActiveScoreToAbc() =>
      _scoreEditorController.exportActiveScoreToAbc(_activePackage);

  Uint8List exportActiveScoreToPdf() =>
      _scoreEditorController.exportActiveScoreToPdf(_activePackage);

  Future<Uint8List> exportActiveScoreToPdfAsync() =>
      _scoreEditorController.exportActiveScoreToPdfAsync(_activePackage);

  PedagogicalSessionData get currentPedagogicalSessionData {
    final TimbreAnalysisResult timbre =
        (_activeTimbreAnalysis.harmonics.isNotEmpty &&
            (_activeTimbreAnalysis.fundamentalHz - _frequency).abs() < 2.0)
        ? _activeTimbreAnalysis
        : ((_frequency > 20.0 && _latestAudioSamples != null)
              ? _harmonicAnalyzer.analyze(
                  fundamentalHz: _frequency,
                  samples: _latestAudioSamples,
                  sampleRate: effectiveSampleRateHz,
                )
              : TimbreAnalysisResult.empty);
    return _scoreEditorController.buildPedagogicalSessionData(
      activePackage: _activePackage,
      sessionHistory: _sessionHistory,
      multiTrackSession: _recorderController.multiTrackSession,
      cents: _cents,
      bpm: _bpm,
      lastTapTempoResult: _lastTapTempoResult,
      timbreAnalysis: timbre,
      activeEvaluations: _activeEvaluations,
    );
  }

  Uint8List exportPedagogicalReportPdf(PedagogicalReportConfig config) =>
      _scoreEditorController.exportPedagogicalReportPdf(
        sessionData: currentPedagogicalSessionData,
        config: config,
      );

  Future<Uint8List> exportPedagogicalReportPdfAsync(
    PedagogicalReportConfig config,
  ) => _scoreEditorController.exportPedagogicalReportPdfAsync(
    sessionData: currentPedagogicalSessionData,
    config: config,
  );

  Future<ParsedScoreResult?> transcribeAudioFileToScore(
    Uint8List audioBytes,
    String fileName,
  ) async {
    return importScoreFromBytes(audioBytes, fileName);
  }

  void toggleLiveTranscription() {
    final finalPkg = _scoreEditorController.toggleLiveTranscription(
      activePackage: _activePackage,
      currentMeasureIndex: _currentMeasureIndex,
      currentSubTick: _currentSubTick,
      bpm: _bpm,
    );
    if (finalPkg != null) {
      _activePackage = finalPkg;
    } else if (isLiveTranscriptionActive && !_isRecording) {
      unawaited(toggleRecording());
    }
    notifyListeners();
  }

  void togglePolyphonicLiveTranscription() {
    final finalPkg = _scoreEditorController.togglePolyphonicLiveTranscription(
      activePackage: _activePackage,
      currentMeasureIndex: _currentMeasureIndex,
      currentSubTick: _currentSubTick,
      bpm: _bpm,
      ensureChordRecognitionActive: () {
        if (!_isChordRecognitionActive) {
          _isChordRecognitionActive = true;
          _pitchService.setChordRecognitionEnabled(true);
        }
      },
    );
    if (finalPkg != null) {
      _activePackage = finalPkg;
    } else if (isPolyphonicTranscriptionActive && !_isRecording) {
      unawaited(toggleRecording());
    }
    notifyListeners();
  }

  void processPolyphonicTranscriptionFrame({
    required List<String> noteNames,
    double energyRms = 0.1,
  }) {
    final updatedPkg = _scoreEditorController
        .processPolyphonicTranscriptionFrame(
          activePackage: _activePackage,
          noteNames: noteNames,
          energyRms: energyRms,
        );
    if (updatedPkg != null) {
      _activePackage = updatedPkg;
      notifyListeners();
    }
  }

  void generateAndLoadExercise({
    required String rootNote,
    required ExerciseType type,
    ExerciseRhythm rhythm = ExerciseRhythm.quarter,
    int bpm = 80,
  }) {
    _activePackage = _scoreEditorController.generateExercise(
      activePackage: _activePackage,
      rootNote: rootNote,
      type: type,
      rhythm: rhythm,
      bpm: bpm,
    );
    _bpm = bpm;
    _currentMeasureIndex = 0;
    _currentSubTick = -1;
    _measureHistory.clear();
    _mixerConsole = MixerConsoleEntity(
      metronomeTrack: _mixerConsole.metronomeTrack,
      stems: _activePackage.tracks,
    );
    _workspaceScores.removeWhere((s) => s.id == _activePackage.id);
    _workspaceScores.insert(0, _activePackage);
    unawaited(_triggerAutoSave());
    notifyListeners();
  }

  Future<ExportBundleResult> exportStemsAndMidi({
    StemExportConfig config = const StemExportConfig(),
  }) async {
    final activeTake = _recorderController.activeRecording;
    Uint8List? takeWavBytes;
    if (config.includeRecordedTake && activeTake != null) {
      takeWavBytes = await _recorderController.readRecordingWavBytes(
        activeTake,
      );
    }
    return _scoreEditorController.exportStemsAndMidi(
      activePackage: _activePackage,
      mixerConsole: _mixerConsole,
      bpm: _bpm,
      recordedTake: activeTake,
      recordedTakeWavBytes: takeWavBytes,
      config: config,
    );
  }

  // --- Delegación hacia VocalPedagogyController ---
  @override
  GuidedLessonProgressEntity? get activeLessonProgress =>
      _vocalPedagogyController.activeLessonProgress;
  @override
  bool get hasActiveGuidedLesson =>
      _vocalPedagogyController.hasActiveGuidedLesson;
  List<GuidedLessonEntity> get availableGuidedLessons =>
      _vocalPedagogyController.availableGuidedLessons(_activeInstrument);

  @override
  void startGuidedLesson(GuidedLessonEntity lesson) => _vocalPedagogyController
      .startGuidedLesson(lesson, toleranceCents: centsTolerance);

  @override
  void cancelGuidedLesson() => _vocalPedagogyController.cancelGuidedLesson();

  @override
  void jumpToLessonStep(int stepIndex) =>
      _vocalPedagogyController.jumpToLessonStep(stepIndex);

  SongPackage adaptSongPackageToActiveInstrument(SongPackage package) =>
      _vocalPedagogyController.adaptSongPackageToActiveInstrument(
        package,
        _activeInstrument,
      );

  VocalAutoTuneProcessor get autoTuneProcessor =>
      _vocalPedagogyController.autoTuneProcessor;
  AutoTuneConfigEntity get autoTuneConfig =>
      _vocalPedagogyController.autoTuneConfig;
  bool get isAutoTuneActive => _vocalPedagogyController.isAutoTuneActive;
  ScaleQuantizationResult get lastAutoTuneResult =>
      _vocalPedagogyController.lastAutoTuneResult;

  void toggleAutoTune() => _vocalPedagogyController.toggleAutoTune();

  void updateAutoTuneConfig(AutoTuneConfigEntity config) =>
      _vocalPedagogyController.updateAutoTuneConfig(config);

  Future<PracticeTakeEntity?> applyAutoTuneToRecordingTake(
    String takeId,
  ) async {
    final res = await _vocalPedagogyController.applyAutoTuneToRecordingTake(
      session: _recorderController.multiTrackSession,
      takeId: takeId,
    );
    if (res == null) return null;
    _recorderController.setMultiTrackSession(res.session);
    notifyListeners();
    await _triggerAutoSave();
    return res.tunedTake;
  }

  VocalScoreConversionResult? convertActiveRecordingToScorePackage({
    String? takeId,
    bool preferCorrectedPitch = true,
    bool autoLoadAsActivePackage = true,
  }) {
    final result = _vocalPedagogyController
        .convertActiveRecordingToScorePackage(
          session: _recorderController.multiTrackSession,
          currentPitchTrack: _recorderController.rawCurrentPitchTrack,
          bpm: _bpm,
          timeSignature: currentMeasureTimeSignature,
          takeId: takeId,
          preferCorrectedPitch: preferCorrectedPitch,
        );
    if (result == null) return null;

    if (autoLoadAsActivePackage) {
      _scoreEditorController.recordUndoSnapshot(_activePackage);
      _activePackage = result.package;
      _currentMeasureIndex = 0;
      _currentSubTick = -1;
      _measureHistory.clear();
    }

    notifyListeners();
    return result;
  }

  void snapActiveScoreToScale({int? rootKey, VocalScaleType? scaleType}) {
    _scoreEditorController.recordUndoSnapshot(_activePackage);
    _activePackage = _vocalPedagogyController.snapActiveScoreToScale(
      activePackage: _activePackage,
      rootKey: rootKey,
      scaleType: scaleType,
    );
    notifyListeners();
    unawaited(_triggerAutoSave());
  }

  void toggleMinusOneMode({String? targetTrackId}) {
    _mixerConsole = _vocalPedagogyController.toggleMinusOneMode(
      activePackage: _activePackage,
      activeInstrument: _activeInstrument,
      mixerConsole: _mixerConsole,
      targetTrackId: targetTrackId,
    );
    notifyListeners();
  }

  void setMinusOneUserTrack(String trackId) {
    _mixerConsole = _vocalPedagogyController.setMinusOneUserTrack(
      activePackage: _activePackage,
      mixerConsole: _mixerConsole,
      trackId: trackId,
    );
    notifyListeners();
  }

  void setMinusOneGuideVolume(double volume) {
    final nextMixer = _vocalPedagogyController.setMinusOneGuideVolume(
      mixerConsole: _mixerConsole,
      volume: volume,
    );
    if (nextMixer != null) {
      _mixerConsole = nextMixer;
      notifyListeners();
    }
  }

  void recordMinusOneEvaluation(NoteEvaluationEntity evaluation) =>
      _vocalPedagogyController.recordMinusOneEvaluation(evaluation);

  void resetMinusOneEvaluations() =>
      _vocalPedagogyController.resetMinusOneEvaluations();

  void setHeadphonesConnected(bool connected) =>
      _vocalPedagogyController.setHeadphonesConnected(connected);

  void updateHardwareEndpoints(List<HardwareAudioEndpoint> endpoints) =>
      _vocalPedagogyController.updateHardwareEndpoints(endpoints);

  String getLiveMonitoringSafetyWarning() =>
      _vocalPedagogyController.getLiveMonitoringSafetyWarning();

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _scorePlaybackCoordinator.dispose();
    _bpmRampTimer?.cancel();
    _warmupTimer?.cancel();
    _silenceTimer?.cancel();
    unawaited(_pitchService.stopRecording());
    unawaited(_metronomeService.stop());
    if (_ownsSynthesizer) {
      _audioSynthesizer.dispose();
    }
    unawaited(_amplitudeSubscription?.cancel());
    unawaited(_positionSubscription?.cancel());
    unawaited(_durationSubscription?.cancel());
    unawaited(_completeSubscription?.cancel());
    _recorderController.dispose();
    _telemetryBus.dispose();
    _recorderService.dispose();
    _playbackService.dispose();
    super.dispose();
  }
}
