import '../../../guided_lessons/domain/i_study_plan_store.dart';
import '../../../guided_lessons/domain/study_plan.dart';
import '../../../pedagogy/domain/glossary_example_renderer.dart';
import '../../../pedagogy/domain/music_glossary.dart';
import 'package:tunner/core/domain/theory/pitch_converter.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import 'package:flutter/foundation.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../../../core/theme/tunner_theme.dart';
import '../../../audio_synthesizer/domain/stem_export_entity.dart';
import '../../../drone/domain/harmonic_drone_config.dart';
import '../../../ear_training/domain/ear_training_exercise.dart';
import '../../../ear_training/domain/musical_interval.dart';
import '../../../exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../../guided_lessons/domain/guided_lesson_entity.dart';
import '../../../guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../instrument/domain/smart_instrument_detector.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../pedagogy_report/domain/pedagogical_report_models.dart';
import '../../../persistence/domain/app_user_settings_entity.dart';
import '../../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../../practice_evaluator/domain/practice_report_entity.dart';
import '../../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../../practice_recorder/domain/practice_recording_entity.dart';
import '../../../universal_importer/domain/parsed_score_result_entity.dart';
import '../../../universal_importer/domain/compressed_musicxml_exporter.dart';
import '../../../universal_importer/domain/pdf_import_options.dart';
import '../../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../../vocal_autotune/domain/vocal_score_converter.dart';
import '../../../workspaces/domain/workspace_type.dart';
import '../../domain/acoustic_rigor_profile.dart';
import '../../domain/hardware_audio_endpoint.dart';
import '../../domain/tuning_preset_entity.dart';
import 'tuner_vm_base.dart';

/// Mixin de métodos de acción delegados para [TunerViewModel].
mixin TunerVmActionsMixin on TunerVmBase {
  // --- Audio / DSP / Acordes / Telemetría ---
  void clearCaptureErrorMessage() => audioDspCtrl.clearCaptureErrorMessage();
  void setTemperament(String temperamentId) =>
      audioDspCtrl.setTemperament(temperamentId);
  void setTemperamentRoot(int rootKey) =>
      audioDspCtrl.setTemperamentRoot(rootKey);
  void setAnchorA4(bool value) => audioDspCtrl.setAnchorA4(value);
  void setReferencePitch(double pitch) => audioDspCtrl.setReferencePitch(pitch);
  Future<void> toggleRecording() => audioDspCtrl.toggleRecording();
  void toggleChordRecognition() => chordSpectralCtrl.toggleChordRecognition();
  void setChordRecognitionActive(bool active) =>
      chordSpectralCtrl.setChordRecognitionActive(active);
  void ingestBusAudioPcm(List<double> samples) =>
      chordSpectralCtrl.ingestBusAudioPcm(samples);
  void ingestBusPitchFrame({
    required double frequencyHz,
    String noteName = '',
    double centsOffset = 0.0,
    double clarity = 0.95,
  }) => chordSpectralCtrl.ingestBusPitchFrame(
    frequencyHz: frequencyHz,
    noteName: noteName,
    centsOffset: centsOffset,
    clarity: clarity,
  );
  void ingestBusClockTick({required int tickIndex, required double bpm}) =>
      chordSpectralCtrl.ingestBusClockTick(tickIndex: tickIndex, bpm: bpm);
  Future<void> ensureTimbreAnalysisAsync({double? fundamentalHz}) =>
      chordSpectralCtrl.ensureTimbreAnalysisAsync(fundamentalHz: fundamentalHz);
  Future<void> processChordFileSamples(List<double> samples) =>
      chordSpectralCtrl.processChordFileSamples(samples);
  void processChordSamples(List<double> samples) =>
      chordSpectralCtrl.processChordSamples(samples);
  void clearChordHistory() => chordSpectralCtrl.clearChordHistory();

  @visibleForTesting
  void emitTelemetryForTesting({required double frequency}) =>
      audioDspCtrl.emitTelemetryForTesting(frequency: frequency);

  // --- Calibración / Instrumento / Dron / Mixer ---
  void selectSoundFontPatch(int patch) =>
      calibrationInstrumentCtrl.selectSoundFontPatch(patch);
  Uint8List synthesizeSoundFontNote({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
  }) => calibrationInstrumentCtrl.synthesizeSoundFontNote(
    midiPitch: midiPitch,
    durationSeconds: durationSeconds,
    velocity: velocity,
  );
  void setMicrophoneGain(double gain) =>
      calibrationInstrumentCtrl.setMicrophoneGain(gain);
  void setNoiseGateThreshold(double threshold) =>
      calibrationInstrumentCtrl.setNoiseGateThreshold(threshold);
  void toggleDcBlocker(bool enabled) =>
      calibrationInstrumentCtrl.toggleDcBlocker(enabled);
  Future<void> refreshAudioDevices() =>
      calibrationInstrumentCtrl.refreshAudioDevices();
  Future<void> selectAudioDevice(String deviceId) =>
      calibrationInstrumentCtrl.selectAudioDevice(deviceId);
  Future<void> calibrateAmbientNoiseFloor({
    Duration calibrationDuration = const Duration(milliseconds: 1600),
  }) => calibrationInstrumentCtrl.calibrateAmbientNoiseFloor(
    calibrationDuration: calibrationDuration,
  );
  void setInstrumentProfile(InstrumentProfileEntity instrument) =>
      calibrationInstrumentCtrl.setInstrumentProfile(instrument);
  void toggleSmartInstrumentTuning() =>
      calibrationInstrumentCtrl.toggleSmartInstrumentTuning();
  void toggleAutoSwitchInstrument() =>
      calibrationInstrumentCtrl.toggleAutoSwitchInstrument();
  void applyDetectedInstrumentMatch(SmartInstrumentMatch match) =>
      calibrationInstrumentCtrl.applyDetectedInstrumentMatch(match);
  void dismissSmartInstrumentMatch() =>
      calibrationInstrumentCtrl.dismissSmartInstrumentMatch();
  SmartInstrumentMatch? evaluateSmartInstrumentAcoustics({
    required double freqHz,
    required List<double> overtones,
    required double clarity,
    required double centroidHz,
    double minimumConfidence = 0.75,
  }) => calibrationInstrumentCtrl.evaluateSmartInstrumentAcoustics(
    freqHz: freqHz,
    overtones: overtones,
    clarity: clarity,
    centroidHz: centroidHz,
    minimumConfidence: minimumConfidence,
  );
  void toggleInstrumentIsolation() =>
      calibrationInstrumentCtrl.toggleInstrumentIsolation();
  void setInstrumentIsolation(bool active) =>
      calibrationInstrumentCtrl.setInstrumentIsolation(active);
  void setAcousticRigorPreset(AcousticRigorPreset preset) =>
      calibrationInstrumentCtrl.setAcousticRigorPreset(preset);
  void setAcousticRigorAdvancedParameters({
    double? pitchSmoothingMs,
    double? minClarity,
    int? minConsecutiveFrames,
    double? maxCentsDeviation,
    double? noiseGateThreshold,
    double? digitalGain,
    bool? enableDcBlocker,
    bool? enableInstrumentIsolation,
  }) => calibrationInstrumentCtrl.setAcousticRigorAdvancedParameters(
    pitchSmoothingMs: pitchSmoothingMs,
    minClarity: minClarity,
    minConsecutiveFrames: minConsecutiveFrames,
    maxCentsDeviation: maxCentsDeviation,
    noiseGateThreshold: noiseGateThreshold,
    digitalGain: digitalGain,
    enableDcBlocker: enableDcBlocker,
    enableInstrumentIsolation: enableInstrumentIsolation,
  );
  void toggleAcousticRigorAdvancedView() =>
      calibrationInstrumentCtrl.toggleAcousticRigorAdvancedView();
  Future<void> toggleDiapasonTone() =>
      calibrationInstrumentCtrl.toggleDiapasonTone();
  Future<Uint8List> renderGlossaryExample(MusicGlossaryEntry entry) =>
      vmCtx.heavyComputeRunner.run(renderGlossaryJob(entry.tones));

  Future<void> playGlossaryAudio(Uint8List bytes) =>
      vmCtx.audioSynthesizer.playPcmWav(bytes);

  Future<void> stopDiapasonTone() =>
      calibrationInstrumentCtrl.stopDiapasonTone();
  Future<void> playSyntheticTone(
    double frequencyHz, {
    Duration duration = const Duration(milliseconds: 600),
  }) => calibrationInstrumentCtrl.playSyntheticTone(
    frequencyHz,
    duration: duration,
  );
  Future<void> startReferencePitchTone(double frequencyHz) =>
      calibrationInstrumentCtrl.startReferencePitchTone(frequencyHz);
  Future<void> playMidiNoteTone(int midiNote) =>
      calibrationInstrumentCtrl.playMidiNoteTone(midiNote);
  Future<void> stopReferenceTone() =>
      calibrationInstrumentCtrl.stopReferenceTone();
  Future<void> setDroneConfig(HarmonicDroneConfig config) =>
      calibrationInstrumentCtrl.setDroneConfig(config);
  Future<void> toggleDrone() => calibrationInstrumentCtrl.toggleDrone();
  Future<void> stopDrone() => calibrationInstrumentCtrl.stopDrone();
  void setTrackVolume(String trackId, double volume) =>
      calibrationInstrumentCtrl.setTrackVolume(trackId, volume);
  void toggleTrackMute(String trackId) =>
      calibrationInstrumentCtrl.toggleTrackMute(trackId);
  void toggleTrackSolo(String trackId) =>
      calibrationInstrumentCtrl.toggleTrackSolo(trackId);
  void playReferenceTone([String noteName = 'La4']) =>
      calibrationInstrumentCtrl.playReferenceTone(noteName);

  // --- Metrónomo / Práctica / Transporte ---
  void toggleMetronome() => metronomePracticeCtrl.toggleMetronome();
  void stopSong() => metronomePracticeCtrl.stopSong();
  void toggleScorePlayback() => metronomePracticeCtrl.toggleScorePlayback();
  Future<void> startSongWithCountIn() =>
      metronomePracticeCtrl.startSongWithCountIn();
  void togglePracticeMode() => metronomePracticeCtrl.togglePracticeMode();
  void toggleSmartWait() => metronomePracticeCtrl.toggleSmartWait();
  Future<void> completeManualPracticeSession() =>
      metronomePracticeCtrl.completeManualPracticeSession();
  Future<void> toggleSlowPractice() =>
      metronomePracticeCtrl.toggleSlowPractice();

  void updateBpm(int newBpm) => metronomePracticeCtrl.updateBpm(newBpm);
  void incrementBpm([int step = 1]) => metronomePracticeCtrl.incrementBpm(step);
  void decrementBpm([int step = 1]) => metronomePracticeCtrl.decrementBpm(step);
  void recordTapTempo([int? timestampMs]) =>
      metronomePracticeCtrl.recordTapTempo(timestampMs);
  void resetTapTempo() => metronomePracticeCtrl.resetTapTempo();
  void resetSongState() => metronomePracticeCtrl.resetSongState();
  void selectMeasure(int measureIndex) =>
      metronomePracticeCtrl.selectMeasure(measureIndex);
  void nextMeasure() => metronomePracticeCtrl.nextMeasure();
  void previousMeasure() => metronomePracticeCtrl.previousMeasure();
  void setCustomTimeSignature(TimeSignature? signature) =>
      metronomePracticeCtrl.setCustomTimeSignature(signature);
  void armAutoRecord() => metronomePracticeCtrl.armAutoRecord();
  void disarmAutoRecord() => metronomePracticeCtrl.disarmAutoRecord();
  void startProgressiveBpmRamp({int stepBpm = 2, int measuresInterval = 4}) =>
      metronomePracticeCtrl.startProgressiveBpmRamp(
        stepBpm: stepBpm,
        measuresInterval: measuresInterval,
      );
  void stopProgressiveBpmRamp() =>
      metronomePracticeCtrl.stopProgressiveBpmRamp();
  void startGuidedWarmupRoutine() =>
      metronomePracticeCtrl.startGuidedWarmupRoutine();
  void stopGuidedWarmupRoutine() =>
      metronomePracticeCtrl.stopGuidedWarmupRoutine();

  // --- Partitura / Workspace / Sync / Proyectos ---
  void applyRemoteScore(
    HierarchicalScore score, {
    String? scoreId,
    String? composer,
  }) => projectSyncCtrl.applyRemoteScore(
    score,
    scoreId: scoreId,
    composer: composer,
  );
  void startSyncedScorePlayback({
    HierarchicalScore? score,
    int startMeasure = 0,
    int startSubTick = 0,
    double? bpm,
  }) => projectSyncCtrl.startSyncedScorePlayback(
    score: score,
    startMeasure: startMeasure,
    startSubTick: startSubTick,
    bpm: bpm,
  );
  void stopSyncedScorePlayback({bool pause = false}) =>
      projectSyncCtrl.stopSyncedScorePlayback(pause: pause);
  void selectAndPreviewScoreNote(int noteIndex) =>
      scoreWorkspaceCtrl.selectAndPreviewScoreNote(noteIndex);
  void clearSelectedScoreNote() => scoreWorkspaceCtrl.clearSelectedScoreNote();
  Uint8List exportCurrentProjectToTunner({
    String? projectTitle,
    String? author,
  }) => projectSyncCtrl.exportCurrentProjectToTunner(
    projectTitle: projectTitle,
    author: author,
  );
  @Deprecated(
    'Bloquea el hilo llamador; usar importProjectFromTunnerBytesAsync.',
  )
  TunnerProjectPackageEntity importProjectFromTunnerBytes(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) => projectSyncCtrl.importProjectFromTunnerBytes(
    bytes,
    verifyHashes: verifyHashes,
  );
  Future<TunnerProjectPackageEntity> importProjectFromTunnerBytesAsync(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) => projectSyncCtrl.importProjectFromTunnerBytesAsync(
    bytes,
    verifyHashes: verifyHashes,
  );
  Future<ParsedScoreResult?> importScoreFromBytes(
    Uint8List bytes,
    String fileName, {
    PdfImportOptions? pdfOptions,
    Future<ParsedScoreResult?> Function(ParsedScoreResult)? beforeCommit,
  }) => scoreWorkspaceCtrl.importScoreFromBytes(
    bytes,
    fileName,
    pdfOptions: pdfOptions,
    beforeCommit: beforeCommit,
  );
  SongPackage createWorkspaceScore({
    required String title,
    required int bpm,
    required TimeSignature timeSignature,
    int initialMeasures = 4,
  }) => scoreWorkspaceCtrl.createWorkspaceScore(
    title: title,
    bpm: bpm,
    timeSignature: timeSignature,
    initialMeasures: initialMeasures,
  );
  SongPackage importPresetToWorkspace(SongPackage preset) =>
      scoreWorkspaceCtrl.importPresetToWorkspace(preset);
  void deleteWorkspaceScore(String id) =>
      scoreWorkspaceCtrl.deleteWorkspaceScore(id);
  Future<ParsedScoreResult?> importScoreFromFilePicker() =>
      scoreWorkspaceCtrl.importScoreFromFilePicker();
  void saveCustomTuningPreset(TuningPresetEntity preset) =>
      scoreWorkspaceCtrl.saveCustomTuningPreset(preset);
  void deleteCustomTuningPreset(String id) =>
      scoreWorkspaceCtrl.deleteCustomTuningPreset(id);
  void applyTuningPreset(TuningPresetEntity preset) {
    setReferencePitch(preset.referencePitchHz);
    if (preset.temperamentId.isNotEmpty) {
      setTemperament(preset.temperamentId);
    }
    setTemperamentRoot(preset.rootKey);
  }

  void deletePracticeRecording(String id) =>
      vmCtx.recorderController.deletePracticeRecordingById(id);
  void addSongPackage(SongPackage package) =>
      scoreWorkspaceCtrl.addSongPackage(package);
  void loadSongPackage(SongPackage package) =>
      scoreWorkspaceCtrl.loadSongPackage(package);
  void selectInstrumentPart(String? partId) {
    vmCtx.selectedPartId = partId;
    notifyListeners();
  }

  void insertOrUpdateScoreNote({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required String noteName,
    bool playAudibleFeedback = true,
    int voice = 1,
    int staff = 1,
  }) => scoreWorkspaceCtrl.insertOrUpdateScoreNote(
    measureIndex: measureIndex,
    startTick: startTick,
    durationTicks: durationTicks,
    noteName: noteName,
    playAudibleFeedback: playAudibleFeedback,
    voice: voice,
    staff: staff,
  );
  void insertScoreChordNotes({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required List<String> noteNames,
    bool playAudibleFeedback = true,
    int voice = 1,
    int staff = 1,
  }) => scoreWorkspaceCtrl.insertScoreChordNotes(
    measureIndex: measureIndex,
    startTick: startTick,
    durationTicks: durationTicks,
    noteNames: noteNames,
    playAudibleFeedback: playAudibleFeedback,
    voice: voice,
    staff: staff,
  );
  void deleteScoreNote({
    required int measureIndex,
    required int startTick,
    int? voice,
    int? staff,
  }) => scoreWorkspaceCtrl.deleteScoreNote(
    measureIndex: measureIndex,
    startTick: startTick,
    voice: voice,
    staff: staff,
  );
  void undoScoreEdit() => scoreWorkspaceCtrl.undoScoreEdit();
  void redoScoreEdit() => scoreWorkspaceCtrl.redoScoreEdit();
  void fillScoreMeasureRests(int index) =>
      scoreWorkspaceCtrl.fillScoreMeasureRests(index);
  void addScoreMeasure() => scoreWorkspaceCtrl.addScoreMeasure();
  void removeScoreMeasure(int measureIndex) =>
      scoreWorkspaceCtrl.removeScoreMeasure(measureIndex);
  void transposeActiveScore(int semitones) =>
      scoreWorkspaceCtrl.transposeActiveScore(semitones);
  void transposeActiveScoreForInstrument(
    InstrumentProfileEntity targetInstrument,
  ) => scoreWorkspaceCtrl.transposeActiveScoreForInstrument(targetInstrument);
  String exportActiveScoreToMusicXml() => vmCtx.scoreEditorController
      .exportActiveScoreToMusicXml(vmCtx.activePackage);
  Uint8List exportActiveScoreToMxl() =>
      const CompressedMusicXmlExporter().encode(exportActiveScoreToMusicXml());
  Uint8List exportActiveScoreToMidi() =>
      vmCtx.scoreEditorController.exportActiveScoreToMidi(vmCtx.activePackage);
  String exportActiveScoreToAbc() =>
      vmCtx.scoreEditorController.exportActiveScoreToAbc(vmCtx.activePackage);
  Uint8List exportActiveScoreToPdf() =>
      vmCtx.scoreEditorController.exportActiveScoreToPdf(vmCtx.activePackage);
  Future<Uint8List> exportActiveScoreToPdfAsync() => vmCtx.scoreEditorController
      .exportActiveScoreToPdfAsync(vmCtx.activePackage);
  PedagogicalSessionData get currentPedagogicalSessionData =>
      scoreWorkspaceCtrl.currentPedagogicalSessionData;
  Uint8List exportPedagogicalReportPdf(PedagogicalReportConfig config) =>
      vmCtx.scoreEditorController.exportPedagogicalReportPdf(
        sessionData: currentPedagogicalSessionData,
        config: config,
      );
  Future<Uint8List> exportPedagogicalReportPdfAsync(
    PedagogicalReportConfig config,
  ) => vmCtx.scoreEditorController.exportPedagogicalReportPdfAsync(
    sessionData: currentPedagogicalSessionData,
    config: config,
  );
  Future<ParsedScoreResult?> transcribeAudioFileToScore(
    Uint8List audioBytes,
    String fileName,
  ) => importScoreFromBytes(audioBytes, fileName);
  void toggleLiveTranscription() =>
      scoreWorkspaceCtrl.toggleLiveTranscription();
  void togglePolyphonicLiveTranscription() =>
      scoreWorkspaceCtrl.togglePolyphonicLiveTranscription();
  void processPolyphonicTranscriptionFrame({
    required List<String> noteNames,
    double energyRms = 0.1,
  }) => scoreWorkspaceCtrl.processPolyphonicTranscriptionFrame(
    noteNames: noteNames,
    energyRms: energyRms,
  );
  void generateAndLoadExercise({
    required String rootNote,
    required ExerciseType type,
    ExerciseRhythm rhythm = ExerciseRhythm.quarter,
    int bpm = 80,
  }) => scoreWorkspaceCtrl.generateAndLoadExercise(
    rootNote: rootNote,
    type: type,
    rhythm: rhythm,
    bpm: bpm,
  );
  Future<ExportBundleResult> exportStemsAndMidi({
    StemExportConfig config = const StemExportConfig(),
  }) => scoreWorkspaceCtrl.exportStemsAndMidi(config: config);

  // --- Preferencias / Temas / Persistencia ---
  void setActiveStudioThemeId(String id) =>
      preferencesPersistenceCtrl.setActiveStudioThemeId(id);
  void setDisplayMode(AppDisplayMode mode) =>
      preferencesPersistenceCtrl.setDisplayMode(mode);
  void toggleDisplayMode() => preferencesPersistenceCtrl.toggleDisplayMode();
  void setWorkspace(WorkspaceType workspace) =>
      preferencesPersistenceCtrl.setWorkspace(workspace);
  void updateWorkspaceConfiguration(WorkspaceConfigurationEntity config) =>
      preferencesPersistenceCtrl.updateWorkspaceConfiguration(config);
  void updateStudioCustomizations({
    required String dspEngineName,
    required int targetRenderFps,
    required double centsPrecision,
  }) => preferencesPersistenceCtrl.updateStudioCustomizations(
    dspEngineName: dspEngineName,
    targetRenderFps: targetRenderFps,
    centsPrecision: centsPrecision,
  );
  String formatCents(double cents) =>
      preferencesPersistenceCtrl.formatCents(cents);
  void setPalette(TunnerThemePalette palette) =>
      preferencesPersistenceCtrl.setPalette(palette);
  void setThemeMode(TunnerThemeMode mode) =>
      preferencesPersistenceCtrl.setThemeMode(mode);
  void setPaletteById(String paletteId) =>
      preferencesPersistenceCtrl.setPaletteById(paletteId);
  void addCustomPalette(TunnerThemePalette palette) =>
      preferencesPersistenceCtrl.addCustomPalette(palette);
  void updateCustomPalette(TunnerThemePalette palette) =>
      preferencesPersistenceCtrl.updateCustomPalette(palette);
  void deleteCustomPalette(String paletteId) =>
      preferencesPersistenceCtrl.deleteCustomPalette(paletteId);
  bool importPaletteFromJson(String jsonString) =>
      preferencesPersistenceCtrl.importPaletteFromJson(jsonString);
  Future<void> loadPersistedState() =>
      preferencesPersistenceCtrl.loadPersistedState();
  Future<void> savePersistedState() =>
      preferencesPersistenceCtrl.savePersistedState();

  // --- Grabadora ---
  void clearRecordingError() => vmCtx.recorderController.clearRecordingError();
  Future<void> startPracticeRecording() =>
      vmCtx.recorderController.startPracticeRecording();
  Future<void> stopPracticeRecording() =>
      vmCtx.recorderController.stopPracticeRecording(
        songTitle: vmCtx.activePackage.title,
        bpm: vmCtx.bpm,
      );
  Future<void> togglePracticeRecording() =>
      vmCtx.recorderController.togglePracticeRecording(
        songTitle: vmCtx.activePackage.title,
        bpm: vmCtx.bpm,
      );
  Future<void> playActiveRecording([
    PracticeRecordingEntity? targetRecording,
  ]) => vmCtx.recorderController.playActiveRecording(
    targetRecording: targetRecording,
  );
  Future<void> pauseActiveRecording() =>
      vmCtx.recorderController.pauseActiveRecording();
  Future<void> stopActiveRecordingPlayback() =>
      vmCtx.recorderController.stopActiveRecordingPlayback();
  Future<void> seekPlayback(Duration position) =>
      vmCtx.recorderController.seekPlayback(position);
  Future<void> setPlaybackSpeed(double speed) =>
      vmCtx.recorderController.setPlaybackSpeed(speed);
  void clearPlaybackError() => vmCtx.recorderController.clearPlaybackError();
  void discardActiveRecording() =>
      vmCtx.recorderController.discardActiveRecording();
  void selectComparisonTakes({String? takeAId, String? takeBId}) => vmCtx
      .recorderController
      .selectComparisonTakes(takeAId: takeAId, takeBId: takeBId);
  void addPracticeTake(PracticeTakeEntity take) =>
      vmCtx.recorderController.addPracticeTake(take);
  void setTakeMute(String takeId, bool isMuted) =>
      vmCtx.recorderController.setTakeMute(takeId, isMuted);
  void setTakeSolo(String takeId, bool isSolo) =>
      vmCtx.recorderController.setTakeSolo(takeId, isSolo);
  void setTakeGain(String takeId, double gain) =>
      vmCtx.recorderController.setTakeGain(takeId, gain);
  Future<void> playTakeAudio(PracticeTakeEntity take) =>
      vmCtx.recorderController.playTakeAudio(take);

  // --- Pedagogía / Vocal / Minus-One ---
  void setLearnerProfileType(LearnerProfileType type) =>
      pedagogySessionCtrl.setLearnerProfileType(type);
  void updateLearnerProfile(LearnerProfileEntity profile) =>
      pedagogySessionCtrl.updateLearnerProfile(profile);
  void recordEarTrainingAnswer(
    MusicalInterval targetInterval,
    EarTrainingAnswerResult result,
  ) => pedagogySessionCtrl.recordEarTrainingAnswer(targetInterval, result);
  void startPedagogicalTask(PedagogicalTaskEntity task) =>
      pedagogySessionCtrl.startPedagogicalTask(task);
  void markLessonCompleted(String lessonId) =>
      pedagogySessionCtrl.markLessonCompleted(lessonId);
  IStudyPlanStore get _studyPlanStore =>
      vmCtx.studyPlanStore ??
      (throw StateError('Biblioteca de planes no configurada.'));

  Future<void> loadStudyPlans() async {
    await _studyPlanStore.load();
    vmCtx.notifyListeners();
  }

  Future<String> exportStudyPlan() => _studyPlanStore.exportCatalog([
    ...vmCtx.vocalPedagogyController.availableGuidedLessons(
      vmCtx.activeInstrument,
    ),
  ]);

  Future<String> exportImportedStudyPlan(StudyPlan plan) =>
      _studyPlanStore.exportPlan(plan);

  Future<bool> importStudyPlan() async {
    final plan = await _studyPlanStore.importFile();
    if (plan != null) vmCtx.notifyListeners();
    return plan != null;
  }

  List<DateTime> _motivationSeeds() => [
    for (final report in vmCtx.sessionHistory)
      if (report.totalNotes > 0) report.timestamp,
  ];

  Future<void> loadPracticeMotivation() async {
    await vmCtx.motivationStore.load(_motivationSeeds());
    vmCtx.notifyListeners();
  }

  Future<void> setWeeklyPracticeGoal(int goal) async {
    await vmCtx.motivationStore.setGoal(goal, _motivationSeeds());
    vmCtx.notifyListeners();
  }

  void setVirtualLessonInput(bool enabled) {
    if (vmCtx.isVirtualLessonInputActive == enabled) return;
    vmCtx.isVirtualLessonInputActive = enabled;
    vmCtx.vocalPedagogyController.resetVirtualSustain();
  }

  void submitVirtualLessonNote(int midi, {required double seconds}) {
    if (!vmCtx.isVirtualLessonInputActive ||
        midi < 0 ||
        midi > 127 ||
        !seconds.isFinite ||
        seconds <= 0 ||
        seconds > 0.25) {
      return;
    }
    final frequency = PitchConverter.midiToFrequency(
      midi,
      a4: vmCtx.referencePitch,
    );
    final note = NoteEntity.fromFrequency(
      frequency,
      a4Ref: vmCtx.referencePitch,
    );
    vmCtx.vocalPedagogyController.processPitchFrame(
      pitchHz: frequency,
      cents: 0,
      noteName: note.name,
      includeAutoTune: false,
      lessonDeltaSeconds: seconds,
    );
    vmCtx.notifyListeners();
  }

  void releaseVirtualLessonNote() {
    vmCtx.vocalPedagogyController.resetVirtualSustain();
  }

  void startGuidedLesson(GuidedLessonEntity lesson) => vmCtx
      .vocalPedagogyController
      .startGuidedLesson(lesson, toleranceCents: vmCtx.centsTolerance);
  void cancelGuidedLesson() =>
      vmCtx.vocalPedagogyController.cancelGuidedLesson();
  void jumpToLessonStep(int stepIndex) =>
      vmCtx.vocalPedagogyController.jumpToLessonStep(stepIndex);
  SongPackage adaptSongPackageToActiveInstrument(SongPackage package) => vmCtx
      .vocalPedagogyController
      .adaptSongPackageToActiveInstrument(package, vmCtx.activeInstrument);
  void toggleAutoTune() => vmCtx.vocalPedagogyController.toggleAutoTune();
  void updateAutoTuneConfig(AutoTuneConfigEntity config) =>
      vmCtx.vocalPedagogyController.updateAutoTuneConfig(config);
  Future<PracticeTakeEntity?> applyAutoTuneToRecordingTake(String takeId) =>
      pedagogySessionCtrl.applyAutoTuneToRecordingTake(takeId);
  VocalScoreConversionResult? convertActiveRecordingToScorePackage({
    String? takeId,
    bool preferCorrectedPitch = true,
    bool autoLoadAsActivePackage = true,
  }) => pedagogySessionCtrl.convertActiveRecordingToScorePackage(
    takeId: takeId,
    preferCorrectedPitch: preferCorrectedPitch,
    autoLoadAsActivePackage: autoLoadAsActivePackage,
  );
  void snapActiveScoreToScale({int? rootKey, VocalScaleType? scaleType}) =>
      pedagogySessionCtrl.snapActiveScoreToScale(
        rootKey: rootKey,
        scaleType: scaleType,
      );
  void toggleMinusOneMode({String? targetTrackId}) =>
      pedagogySessionCtrl.toggleMinusOneMode(targetTrackId: targetTrackId);
  void setMinusOneUserTrack(String trackId) =>
      pedagogySessionCtrl.setMinusOneUserTrack(trackId);
  void setMinusOneGuideVolume(double volume) =>
      pedagogySessionCtrl.setMinusOneGuideVolume(volume);
  void recordMinusOneEvaluation(NoteEvaluationEntity evaluation) =>
      vmCtx.vocalPedagogyController.recordMinusOneEvaluation(evaluation);

  // --- Drag & Drop (Epic 5: Notación, Transcripción FFT, Vocal AutoTune & Práctica) ---
  int appendMeasuresFromScore(HierarchicalScore incomingScore) =>
      scoreWorkspaceCtrl.appendMeasuresFromScore(incomingScore);
  Future<ParsedScoreResult?> parseAndAppendScoreFromBytes(
    Uint8List bytes,
    String fileName,
  ) => scoreWorkspaceCtrl.parseAndAppendScoreFromBytes(bytes, fileName);
  Future<StudioDropExecutionResult> handleNotationDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier, {
    bool forceAppend = false,
  }) => scoreWorkspaceCtrl.handleNotationDrop(payload, action, modifier, forceAppend: forceAppend);
  Future<StudioDropExecutionResult> handleAudioTranscriptionDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) => scoreWorkspaceCtrl.handleAudioTranscriptionDrop(payload, action, modifier);
  Future<StudioDropExecutionResult> handleVocalAutotuneDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) => pedagogySessionCtrl.handleVocalAutotuneDrop(payload, action, modifier);
  Future<({PracticeReportEntity? report, StudioDropExecutionResult result})>
  handlePracticeEvaluatorDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) => pedagogySessionCtrl.handlePracticeEvaluatorDrop(payload, action, modifier);
  void resetMinusOneEvaluations() => vmCtx.vocalPedagogyController.resetMinusOneEvaluations();
  void setHeadphonesConnected(bool connected) => vmCtx.vocalPedagogyController.setHeadphonesConnected(connected);
  void updateHardwareEndpoints(List<HardwareAudioEndpoint> endpoints) =>
      vmCtx.vocalPedagogyController.updateHardwareEndpoints(endpoints);
  String getLiveMonitoringSafetyWarning() => vmCtx.vocalPedagogyController.getLiveMonitoringSafetyWarning();
  void setAdaptiveAecEnabled(bool enabled) => audioDspCtrl.setAdaptiveAecEnabled(enabled);
}
