import '../../../guided_lessons/domain/study_plan.dart';
import '../../../pedagogy/domain/practice_motivation.dart';
import 'package:flutter/foundation.dart';

import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/music_domain/temperament_engine.dart';
import '../../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../../core/audio/domain/i_studio_audio_device_matrix_port.dart';
import '../../../../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/packaging/domain/i_tunner_package_codec.dart';
import '../../../../core/theme/tunner_theme.dart';
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../../../audio_synthesizer/domain/sf2/sf2_models.dart';
import '../../../audio_synthesizer/domain/stem_export_entity.dart';
import '../../../chord_analyzer/domain/chord_entity.dart';
import '../../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../../../drone/domain/harmonic_drone_config.dart';
import '../../../guided_lessons/domain/guided_lesson_entity.dart';
import '../../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../instrument/domain/smart_instrument_detector.dart';
import '../../../metronome/domain/tap_tempo_result.dart';
import '../../../metronome/domain/tempo_entity.dart';
import '../../../modular_rack/domain/port_permission_broker.dart';
import '../../../pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../../pedagogy_profiles/domain/adaptive_scaffolding_engine.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../persistence/domain/app_user_settings_entity.dart';
import '../../../practice_evaluator/domain/practice_report_entity.dart';
import '../../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../../practice_recorder/domain/practice_recording_entity.dart';
import '../../../sheet_music/domain/score_playback_coordinator.dart';
import '../../../sheet_music/domain/score_session.dart';
import '../../../sheet_music/presentation/real_sheet_music_painter.dart';
import '../../../song_library/domain/minus_one_session_entity.dart';
import '../../../transcription/domain/polyphonic_transcription_engine.dart';
import '../../../universal_importer/domain/i_score_parser_service.dart';
import '../../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../../vocal_autotune/domain/scale_quantizer.dart';
import '../../../vocal_autotune/domain/vocal_autotune_processor.dart';
import '../../../vocal_autotune/domain/vocal_score_converter.dart';
import '../../../workspaces/domain/workspace_type.dart';
import '../../domain/acoustic_echo_suppressor.dart';
import '../../domain/acoustic_rigor_profile.dart';
import '../../domain/hardware_audio_endpoint.dart';
import '../../domain/microphone_calibration_models.dart';
import '../../domain/tuning_preset_entity.dart';
import '../acoustic_telemetry_bus.dart';
import '../tuner_acoustic_telemetry.dart';
import 'tuner_vm_base.dart';

/// Mixin de getters y setters de estado delegado para [TunerViewModel].
mixin TunerVmGettersMixin on TunerVmBase {
  EbbinghausSpacedRepetitionEngine get ebbinghausEngine =>
      vmCtx.ebbinghausEngine;

  void Function(HierarchicalScore score, {String? scoreId, String? composer})?
  get onScoreSessionUpdated => vmCtx.onScoreSessionUpdated;

  set onScoreSessionUpdated(
    void Function(HierarchicalScore score, {String? scoreId, String? composer})?
    value,
  ) => vmCtx.onScoreSessionUpdated = value;

  ITunnerPackageCodec get packageCodec => vmCtx.packageCodec;
  set packageCodec(ITunnerPackageCodec value) => vmCtx.packageCodec = value;

  IHeavyComputeRunner get heavyComputeRunner => vmCtx.heavyComputeRunner;
  AcousticRigorProfile get acousticRigorProfile => vmCtx.acousticRigorProfile;
  bool get isInstrumentIsolationActive => vmCtx.isInstrumentIsolationActive;
  TunnerThemeMode get themeMode => vmCtx.themeMode;
  TunnerThemePalette get currentPalette => vmCtx.currentPalette;
  String get activeStudioThemeId => vmCtx.activeStudioThemeId;
  List<TunnerThemePalette> get availablePalettes =>
      preferencesPersistenceCtrl.availablePalettes;
  List<TunnerThemePalette> get customPalettes =>
      List.unmodifiable(vmCtx.customPalettes);
  AppDisplayMode get displayMode => vmCtx.displayMode;
  bool get isEssentialMode => vmCtx.displayMode == AppDisplayMode.essential;
  ISoundFontSynthesizerService get soundFontSynthesizer =>
      vmCtx.soundFontSynthesizer;
  IPlatformFileGateway get platformFileGateway => vmCtx.platformFileGateway;
  IAudioTranscoderPort get audioTranscoder => vmCtx.audioTranscoder;
  String? get lastImportError => vmCtx.lastImportError;
  bool get isImportingFile => vmCtx.isImportingFile;
  String? get lastCaptureErrorMessage => vmCtx.lastCaptureErrorMessage;
  int get activeSoundFontPatch => vmCtx.soundFontSynthesizer.activePatch;
  List<Sf2Preset> get availableSoundFontPresets =>
      vmCtx.soundFontSynthesizer.availablePresets;
  IAudioSynthesizerService get audioSynthesizer => vmCtx.audioSynthesizer;
  bool get ownsSynthesizer => vmCtx.ownsSynthesizer;
  MicrophoneCalibrationProfile get micProfile => vmCtx.micProfile;
  double get currentMicRmsLevel => vmCtx.currentMicRmsLevel;
  bool get isCalibratingNoiseFloor => vmCtx.isCalibratingNoiseFloor;
  List<String> get availableAudioDevices =>
      List.unmodifiable(vmCtx.availableAudioDevices);
  NoiseProfileReport? get lastNoiseReport => vmCtx.lastNoiseReport;
  MixerConsoleEntity get mixerConsole => vmCtx.mixerConsole;
  List<SongPackage> get curatedLibrary => vmCtx.curatedLibrary;
  List<SongPackage> get workspaceScores =>
      List.unmodifiable(vmCtx.workspaceScores);
  List<TuningPresetEntity> get customTuningPresets =>
      List.unmodifiable(vmCtx.tuningPresets);
  SongPackage get activePackage => vmCtx.activePackage;
  String? get selectedPartId => vmCtx.selectedPartId;
  HierarchicalScore get activeDisplayScore =>
      vmCtx.activePackage.resolveScoreForPart(vmCtx.selectedPartId);
  InstrumentClef get activeScoreClef {
    final part = vmCtx.activePackage.findPartById(vmCtx.selectedPartId);
    if (part != null) return part.clef;
    if (vmCtx.activeInstrument.clef == InstrumentClef.grandStaff) {
      return InstrumentClef.grandStaff;
    }
    bool hasTreble = false;
    bool hasBass = false;
    for (final m in activeDisplayScore.measures) {
      for (final n in m.notes) {
        if (n.isRest || n.noteName.isEmpty) continue;
        final freq = NoteEntity.frequencyForNote(n.noteName);
        if (freq <= 20.0) continue;
        final midi = NoteEntity.fromFrequency(freq).midiNumber;
        if (midi >= 60) {
          hasTreble = true;
        } else {
          hasBass = true;
        }
        if (hasTreble && hasBass) return InstrumentClef.grandStaff;
      }
    }
    return vmCtx.activeInstrument.clef;
  }

  InstrumentProfileEntity get activeInstrument => vmCtx.activeInstrument;
  bool get isSmartInstrumentTuningActive => vmCtx.isSmartInstrumentTuningActive;
  bool get autoSwitchInstrumentEnabled => vmCtx.autoSwitchInstrumentEnabled;
  SmartInstrumentMatch? get lastDetectedMatch => vmCtx.lastDetectedMatch;
  SongPackage? get lastConvertedVocalPackage =>
      vmCtx.vocalPedagogyController.lastConvertedVocalPackage;
  VocalScoreConversionResult? get lastVocalConversionResult =>
      vmCtx.vocalPedagogyController.lastVocalConversionResult;
  MinusOneSessionEntity? get activeMinusOneSession =>
      vmCtx.vocalPedagogyController.activeMinusOneSession;
  bool get isMinusOneActive => vmCtx.vocalPedagogyController.isMinusOneActive;
  String? get minusOneUserTrackId =>
      vmCtx.vocalPedagogyController.activeMinusOneSession?.userTrackId;
  PortPermissionBroker get portPermissionBroker =>
      vmCtx.vocalPedagogyController.portPermissionBroker;
  bool get isHeadphonesConnected =>
      vmCtx.vocalPedagogyController.isHeadphonesConnected;
  bool get canActivateLiveMonitoring => vmCtx
      .vocalPedagogyController
      .portPermissionBroker
      .canAuthorizeLiveMonitoring(
        isHeadphonesOrInterfaceConnected:
            vmCtx.vocalPedagogyController.isHeadphonesConnected,
      );
  List<HardwareAudioEndpoint> get hardwareAudioEndpoints =>
      vmCtx.vocalPedagogyController.hardwareAudioEndpoints;
  bool get isAudioRecording => vmCtx.recorderController.isAudioRecording;
  String? get lastRecordingError => vmCtx.recorderController.lastRecordingError;
  Duration get recordingDuration => vmCtx.recorderController.recordingDuration;
  List<double> get currentWaveformPeaks =>
      vmCtx.recorderController.currentWaveformPeaks;
  PracticeRecordingEntity? get activeRecording =>
      vmCtx.recorderController.activeRecording;
  List<PracticeRecordingEntity> get recordingHistory =>
      vmCtx.recorderController.recordingHistory;
  bool get isPlayingAudio => vmCtx.recorderController.isPlayingAudio;
  Duration get playbackPosition => vmCtx.recorderController.playbackPosition;
  Duration get playbackDuration => vmCtx.recorderController.playbackDuration;
  double get playbackSpeed => vmCtx.recorderController.playbackSpeed;
  String? get playbackError => vmCtx.recorderController.playbackError;
  MultiTrackSessionEntity get multiTrackSession =>
      vmCtx.recorderController.multiTrackSession;
  Future<void> get isInitialized => vmCtx.recorderController.isInitialized;
  AcousticTelemetryBus get telemetryBus => vmCtx.telemetryBus;
  ValueListenable<TunerAcousticTelemetry> get telemetryListenable =>
      vmCtx.telemetryBus.snapshot;
  double get frequency => vmCtx.frequency;
  String get noteName => vmCtx.noteName;
  bool get hasTransposition => vmCtx.activeInstrument.isTransposing;
  String get writtenNoteName {
    if (vmCtx.noteName == '--' || vmCtx.noteName.isEmpty) return '--';
    if (!vmCtx.activeInstrument.isTransposing) return vmCtx.noteName;
    return vmCtx.transpositionService.getWrittenNote(
      vmCtx.noteName,
      vmCtx.activeInstrument,
    );
  }

  double get cents => vmCtx.cents;
  double get referencePitch => vmCtx.referencePitch;
  MusicalTemperament get selectedTemperament => vmCtx.selectedTemperament;
  int get temperamentRootKey => vmCtx.temperamentRootKey;
  List<MusicalTemperament> get availableTemperaments =>
      TemperamentEngine.allTemperaments;
  TemperamentEngine get temperamentEngine => vmCtx.temperamentEngine;
  HarmonicDroneConfig get droneConfig => vmCtx.droneConfig;
  bool get isDronePlaying => vmCtx.audioSynthesizer.isDroneLoopPlaying;
  ChordEntity get recognizedChord => vmCtx.recognizedChord;
  PolyphonicMultiToneAnalysisResult get polyphonicAnalysisResult =>
      vmCtx.multiToneResult;
  bool get isChordRecognitionActive => vmCtx.isChordRecognitionActive;
  List<double> get activeChromaVector => vmCtx.activeChromaVector;
  TimbreAnalysisResult get activeTimbreAnalysis => vmCtx.activeTimbreAnalysis;
  double get effectiveSampleRateHz => vmCtx.effectiveSampleRateHzValue;
  List<double>? get latestAudioSamples => vmCtx.latestAudioSamples;
  double get lastClarity => vmCtx.lastClarity;
  List<ChordEntity> get chordHistory => List.unmodifiable(vmCtx.chordHistory);
  TapTempoResult? get lastTapTempoResult => vmCtx.lastTapTempoResult;
  LearnerProfileEntity get learnerProfile => vmCtx.learnerProfile;
  AdaptiveScaffoldingEngine get scaffoldingEngine => vmCtx.scaffoldingEngine;
  double get centsTolerance => vmCtx.centsTolerance;
  PedagogicalDiagnosticResult? get lastPedagogicalDiagnostic =>
      vmCtx.lastPedagogicalDiagnostic;
  AcousticEchoSuppressor get echoSuppressor => vmCtx.echoSuppressor;
  bool get isAdaptiveAecEnabled => vmCtx.isAdaptiveAecEnabled;
  WorkspaceType get activeWorkspace => vmCtx.activeWorkspace;
  WorkspaceConfigurationEntity get workspaceConfiguration =>
      vmCtx.workspaceConfiguration;
  String get dspEngineName => vmCtx.dspEngineName;
  int get targetRenderFps => vmCtx.targetRenderFps;
  double get centsPrecision => vmCtx.centsPrecision;
  bool get anchorA4 => vmCtx.anchorA4;
  bool get isRecording => vmCtx.isRecording;
  bool get isMetronomePlaying => vmCtx.isMetronomePlaying;
  bool get isMetronomeActive => vmCtx.isMetronomePlaying;
  bool get isScorePlaybackEnabled => vmCtx.isScorePlaybackEnabled;
  bool get isLiveTranscriptionActive =>
      vmCtx.scoreEditorController.isLiveTranscriptionActive;
  bool get isPolyphonicTranscriptionActive =>
      vmCtx.scoreEditorController.isPolyphonicTranscriptionActive;
  PolyphonicTranscriptionEngine get polyphonicTranscriptionEngine =>
      vmCtx.scoreEditorController.polyphonicTranscriptionEngine;
  int get currentSubTick => vmCtx.currentSubTick;
  int get currentMeasureIndex => vmCtx.currentMeasureIndex;
  int get totalMeasures => vmCtx.activePackage.totalMeasures;
  int get bpm => vmCtx.bpm;
  TempoMark get currentTempoMark => TempoMark.fromBpm(vmCtx.bpm);
  bool get isCountingIn => vmCtx.isCountingIn;
  int get countInBeat => vmCtx.countInBeat;
  HierarchicalNote? get expectedNote => vmCtx.expectedNote;
  bool get isNoteCorrect => vmCtx.isNoteCorrect;
  Map<int, PlayedRecord> get measureHistory => vmCtx.measureHistory;
  bool get isPracticeMode => vmCtx.isPracticeMode;
  bool get isSmartWaitEnabled => vmCtx.isSmartWaitEnabled;
  PracticeMotivationLedger get practiceMotivation =>
      vmCtx.motivationStore.ledger;
  String? get practiceMotivationError => vmCtx.motivationStore.error;
  bool get isSlowPracticeActive => vmCtx.slowPractice != null;
  int get slowPracticeCleanRuns => vmCtx.slowPractice?.cleanRuns ?? 0;
  int? get slowPracticeTargetBpm => vmCtx.slowPractice?.targetBpm;

  PracticeReportEntity? get lastReport => vmCtx.lastReport;
  List<PracticeReportEntity> get sessionHistory => vmCtx.sessionHistory;
  int get practiceEvaluationsCount => vmCtx.activeEvaluations.length;
  List<HierarchicalNote> get currentMeasureNotes => vmCtx.currentMeasureNotes;
  TimeSignature get currentMeasureTimeSignature =>
      vmCtx.currentMeasureTimeSignature;
  PolyphonicVoicePool get polyphonicVoicePool => vmCtx.polyphonicVoicePool;
  ScorePlaybackCoordinator get scorePlaybackCoordinator =>
      vmCtx.scorePlaybackCoordinator;
  ScoreSession get scoreSession => vmCtx.scoreSession;
  int? get selectedScoreNoteIndex => vmCtx.selectedScoreNoteIndex;
  IStudioAudioDeviceMatrixPort? get audioDeviceMatrixService =>
      vmCtx.audioDeviceMatrixService;
  IScoreParserService get scoreImporterService => vmCtx.scoreImporterService;
  bool get isBpmRampActive => vmCtx.isBpmRampActive;
  bool get isWarmupActive => vmCtx.isWarmupActive;
  int get warmupRemainingSeconds => vmCtx.warmupRemainingSeconds;
  int get warmupStepIndex => vmCtx.warmupStepIndex;
  bool get isAutoRecordArmed => vmCtx.isAutoRecordArmed;
  PedagogicalTaskEntity? get activePedagogicalTask =>
      vmCtx.activePedagogicalTask;
  Map<String, String> get taskStatuses => Map.unmodifiable(vmCtx.taskStatuses);
  List<String> get completedLessonIds =>
      List.unmodifiable(vmCtx.completedLessonIds);
  bool get canUndoScoreEdit => vmCtx.scoreEditorController.canUndoScoreEdit;
  bool get canRedoScoreEdit => vmCtx.scoreEditorController.canRedoScoreEdit;
  int get scoreUndoCount => vmCtx.scoreEditorController.scoreUndoCount;
  int get scoreRedoCount => vmCtx.scoreEditorController.scoreRedoCount;
  ExportBundleResult? get lastExportBundle =>
      vmCtx.scoreEditorController.lastExportBundle;
  bool get isExportingStems => vmCtx.scoreEditorController.isExportingStems;
  GuidedLessonProgressEntity? get activeLessonProgress =>
      vmCtx.vocalPedagogyController.activeLessonProgress;
  bool get hasActiveGuidedLesson =>
      vmCtx.vocalPedagogyController.hasActiveGuidedLesson;
  List<StudyPlan> get importedStudyPlans =>
      (vmCtx.studyPlanStore?.plans ?? const []);
  List<GuidedLessonEntity> get availableGuidedLessons => [
    ...vmCtx.vocalPedagogyController.availableGuidedLessons(
      vmCtx.activeInstrument,
    ),
    ...(vmCtx.studyPlanStore?.importedLessons ?? const []),
  ];
  VocalAutoTuneProcessor get autoTuneProcessor =>
      vmCtx.vocalPedagogyController.autoTuneProcessor;
  AutoTuneConfigEntity get autoTuneConfig =>
      vmCtx.vocalPedagogyController.autoTuneConfig;
  bool get isAutoTuneActive => vmCtx.vocalPedagogyController.isAutoTuneActive;
  ScaleQuantizationResult get lastAutoTuneResult =>
      vmCtx.vocalPedagogyController.lastAutoTuneResult;
  bool get isDiapasonPlaying => vmCtx.audioSynthesizer.isDiapasonPlaying;
}
