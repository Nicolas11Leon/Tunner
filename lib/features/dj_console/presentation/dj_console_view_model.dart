import '../domain/dj_beatgrid.dart';
import '../domain/dj_track_analysis_cache.dart';
import '../domain/dj_track_history.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../domain/dj_audio_processor.dart';
import '../domain/dj_gamepad_input_service.dart';
import '../domain/i_dj_console_blueprint_storage_service.dart';
import '../domain/i_dj_keymap_persistence_service.dart';
import '../domain/dj_transition_sfx_synthesizer.dart';
import '../domain/dj_action.dart';
import '../domain/dj_channel_fx_entity.dart';
import '../domain/dj_controller_profile_entity.dart';
import '../domain/dj_crossfader_entity.dart';
import '../domain/dj_cue_preview_port.dart';
import '../domain/dj_cue_monitor_entity.dart';
import '../domain/dj_deck_entity.dart';
import '../domain/dj_hot_cue_bank.dart';
import '../domain/dj_harmonic_camelot_engine.dart';
import '../domain/dj_hardware_skin_entity.dart';
import '../domain/dj_jog_wheel_physics.dart';
import '../domain/dj_keymap_profile_entity.dart';
import '../domain/dj_live_mix_recorder_entity.dart';
import '../domain/dj_midi_input_service.dart';
import '../domain/dj_midi_mapping_entity.dart';
import '../domain/dj_midi_message.dart';
import '../domain/dj_performance_orchestrator.dart';
import '../domain/dj_sampler_bank_entity.dart';
import '../domain/dj_session_cue_sheet.dart';
import '../domain/dj_skin_zone_entity.dart';
import '../domain/dj_smart_automix_engine.dart';
import '../domain/dj_stem_isolation_entity.dart';
import '../domain/i_dj_deck_audio_player.dart';
import '../domain/i_dj_midi_device_port.dart';
import '../domain/i_dj_midi_profile_persistence_service.dart';
import 'controllers/dj_vm_context.dart';
import 'controllers/dj_vm_hot_cue_controller.dart';
import 'controllers/dj_vm_deck_transport_controller.dart';
import 'controllers/dj_vm_hardware_input_controller.dart';
import 'controllers/dj_vm_midi_controller.dart';
import 'controllers/dj_vm_mixer_fx_controller.dart';
import 'controllers/dj_vm_ticker_telemetry_controller.dart';
import 'controllers/dj_vm_track_loader_controller.dart';

/// ViewModel managing state, hardware keyboard event dispatch, and UI reactivity
/// for the Virtual DJ Performance Console with Hardware Skins and Gamepad support.
class DjConsoleViewModel extends ChangeNotifier {
  final DjVmContext _ctx;
  late final DjVmHotCueController _hotCues;
  late final DjVmTickerTelemetryController _tickerTelemetry;
  late final DjVmMixerFxController _mixerFx;
  late final DjVmTrackLoaderController _trackLoader;
  late final DjVmDeckTransportController _deckTransport;
  late final DjVmHardwareInputController _hardwareInput;
  late final DjVmMidiController _midi;

  DjConsoleViewModel({
    DjPerformanceOrchestrator? orchestrator,
    IDjKeymapPersistenceService? persistenceService,
    IDjHotCueStore? hotCueStore,
    IDjTrackAnalysisCache? trackCache,
    DjAudioProcessor? audioProcessor,
    DjGamepadInputService? inputService,
    IDjDeckAudioPlayer? deckAudioPlayer,
    IAudioSynthesizerService? audioSynthesizer,
    IAudioTranscoderPort? audioTranscoder,
    bool ownsSynthesizer = false,
    StudioFileSystemRepository? fileSystemRepository,
    IPlatformFileGateway? fileGateway,
    IDjConsoleBlueprintStorageService? blueprintStorageService,
    double initialJogSensitivity = DjJogWheelPhysics.defaultSensitivity,
    Future<double> Function()? loadJogSensitivity,
    Future<void> Function(double sensitivity)? onJogSensitivityChanged,
    IDjMidiDevicePort? midiDevicePort,
    IDjMidiProfilePersistenceService? midiPersistenceService,
    DjMidiInputService? midiInputService,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _ctx = DjVmContext(
         orchestrator: orchestrator,
         persistenceService: persistenceService,
         hotCueStore: hotCueStore,
         trackCache: trackCache,
         audioProcessor: audioProcessor,
         inputService: inputService,
         deckAudioPlayer: deckAudioPlayer,
         audioSynthesizer: audioSynthesizer,
         audioTranscoder: audioTranscoder,
         ownsSynthesizer: ownsSynthesizer,
         fileSystemRepository: fileSystemRepository,
         fileGateway: fileGateway,
         blueprintStorageService: blueprintStorageService,
         initialJogSensitivity: initialJogSensitivity,
         loadJogSensitivity: loadJogSensitivity,
         onJogSensitivityChanged: onJogSensitivityChanged,
         logger: logger,
       ) {
    _hotCues = DjVmHotCueController(_ctx);
    _ctx.persistHotCues = _hotCues.persist;
    _ctx.restoreHotCues = (deck) => unawaited(_hotCues.restore(deck));
    _tickerTelemetry = DjVmTickerTelemetryController(_ctx);
    _mixerFx = DjVmMixerFxController(_ctx);
    _trackLoader = DjVmTrackLoaderController(_ctx);
    _deckTransport = DjVmDeckTransportController(_ctx, _mixerFx);
    _hardwareInput = DjVmHardwareInputController(
      _ctx,
      _mixerFx,
      _deckTransport,
    );
    _midi = DjVmMidiController(
      ctx: _ctx,
      mixerFx: _mixerFx,
      deckTransport: _deckTransport,
      hardwareInput: _hardwareInput,
      devicePort: midiDevicePort ?? InMemoryDjMidiDevicePort(),
      persistenceService:
          midiPersistenceService ?? const NoOpDjMidiProfilePersistenceService(),
      inputService: midiInputService,
    );
    _ctx.onNotifyListeners = () => super.notifyListeners();
    _ctx.onStartTicker = _tickerTelemetry.startTicker;
    _ctx.onCancelShowcase = _hardwareInput.cancelShowcaseRoutine;
    _ctx.onExecuteAction = _hardwareInput.executeAction;
    _ctx.onCapturedInput = _hardwareInput.handleCapturedInput;
    _ctx.initAudioEngine();
    unawaited(_tickerTelemetry.initPersistenceAndKeyHandler());
    unawaited(_midi.init());
  }

  @override
  void notifyListeners() => _ctx.notifyListeners();

  IDjConsoleBlueprintStorageService get blueprintStorageService =>
      _ctx.blueprintStorageService;
  ValueNotifier<({double vuA, double vuB, double phaseA, double phaseB})>
  get telemetryNotifier => _ctx.telemetryNotifier;
  bool get isTickerActive => _ctx.isTickerActive;

  /// Stops high-frequency UI snapshots while the DJ surface is hidden.
  void setUiTelemetryVisible(bool visible) {
    if (_ctx.isUiTelemetryVisible == visible) return;
    _ctx.isUiTelemetryVisible = visible;
    if (visible) _tickerTelemetry.publishTelemetrySnapshot();
  }

  IDjDeckAudioPlayer get deckAudioPlayer => _ctx.deckAudioPlayer;

  Future<bool> previewCueTrack(Float32List samples, {required int sampleRate}) {
    final player = _ctx.deckAudioPlayer;
    if (player is! IDjCuePreviewPlayer) return Future.value(false);
    return (player as IDjCuePreviewPlayer).previewCueTrack(
      samples,
      sampleRate: sampleRate,
    );
  }

  void stopCuePreview() {
    final player = _ctx.deckAudioPlayer;
    if (player is IDjCuePreviewPlayer) {
      (player as IDjCuePreviewPlayer).stopCuePreview();
    }
  }

  IAudioSynthesizerService get audioSynthesizer => _ctx.audioSynthesizer;
  bool get ownsSynthesizer => _ctx.ownsSynthesizer;
  StudioFileSystemRepository get fileSystemRepository =>
      _ctx.fileSystemRepository;
  IPlatformFileGateway get fileGateway => _ctx.fileGateway;
  DjPerformanceOrchestrator get orchestrator => _ctx.orchestrator;
  DjDeckEntity get deckA => _ctx.deckA;
  DjDeckEntity get deckB => _ctx.deckB;
  Float32List? get deckSamplesA => _ctx.deckSamplesA;
  set deckSamplesA(Float32List? value) => _ctx.deckSamplesA = value;
  Float32List? get deckSamplesB => _ctx.deckSamplesB;
  set deckSamplesB(Float32List? value) => _ctx.deckSamplesB = value;
  DjCrossfaderEntity get crossfader => _ctx.crossfader;
  DjKeymapProfileEntity get keymapProfile => _ctx.keymapProfile;
  DjChannelFxEntity get fxA => _ctx.fxA;
  DjChannelFxEntity get fxB => _ctx.fxB;
  DjLiveMixRecorderEntity get recorder => _ctx.recorder;
  double get masterVolume => _ctx.masterVolume;
  double get rotationAngleA => _ctx.rotationAngleA;
  double get rotationAngleB => _ctx.rotationAngleB;
  DjJogMode get jogMode => _ctx.jogMode;
  double get jogTorque => _ctx.jogTorque;
  double get jogSensitivity => _ctx.jogSensitivity;
  bool isJogTouching(String deckId) => _ctx.jogStateFor(deckId).isTouching;
  bool isJogCoasting(String deckId) => _ctx.jogStateFor(deckId).isCoasting;
  double jogAngularVelocity(String deckId) =>
      _ctx.jogStateFor(deckId).angularVelocityRadPerSec;
  Uint8List? get lastRecordedWavBytes => _ctx.lastRecordedWavBytes;
  String? get lastRecordedCueSheet => _ctx.lastRecordedCueSheet;
  double getVuLevel(String deckId) => _ctx.getVuLevel(deckId);
  DjHardwareSkinEntity get activeSkin => _ctx.activeSkin;
  bool get isHardwareViewActive => _ctx.isHardwareViewActive;
  bool get isProWorkstationActive => _ctx.isProWorkstationActive;
  bool get showKeyBadges => _ctx.showKeyBadges;
  bool get isLearnModeActive => _ctx.isLearnModeActive;
  DjSkinZoneEntity? get selectedZoneForMapping => _ctx.selectedZoneForMapping;
  String? get lastCapturedInputToken => _ctx.lastCapturedInputToken;
  DjControllerProfileEntity get controllerProfile => _ctx.controllerProfile;
  DjSamplerBankEntity get sampler => _ctx.sampler;
  DjSmartAutomixEngine get automix => _ctx.automix;
  DjCueMonitorEntity get cueMonitor => _ctx.cueMonitor;
  bool get supportsSplitCue => _ctx.supportsSplitCue;
  CamelotCompatibility get harmonicCompatibility => _ctx.harmonicCompatibility;
  List<SpectralWaveformBucket> get waveformA => _ctx.waveformA;
  List<SpectralWaveformBucket> get waveformB => _ctx.waveformB;
  Float32List? get lastSamplerBuffer => _ctx.lastSamplerBuffer;
  bool get isShowcaseRunning => _ctx.isShowcaseRunning;
  int get showcaseStep => _ctx.showcaseStep;
  DjAction? get momentaryLitAction => _ctx.momentaryLitAction;
  Set<DjAction> get activeLitActions => _ctx.activeLitActions;

  double loadTrackWithBeatTracking(
    String deckId, {
    required String title,
    required String artist,
    required Float32List audioSamples,
    int sampleRate = 44100,
  }) => _trackLoader.loadTrackWithBeatTracking(
    deckId,
    title: title,
    artist: artist,
    audioSamples: audioSamples,
    sampleRate: sampleRate,
  );
  Future<double> loadTrackWithBeatTrackingAsync(
    String deckId, {
    required String title,
    required String artist,
    required Float32List audioSamples,
    int sampleRate = 44100,
    double? explicitBpm,
  }) => _trackLoader.loadTrackWithBeatTrackingAsync(
    deckId,
    title: title,
    artist: artist,
    audioSamples: audioSamples,
    sampleRate: sampleRate,
    explicitBpm: explicitBpm,
  );
  double loadSongPartToDeck(
    String deckId, {
    required SongPackage package,
    InstrumentPartEntity? part,
    int durationMs = 16000,
    bool includeBeatGroove = true,
  }) => _trackLoader.loadSongPartToDeck(
    deckId,
    package: package,
    part: part,
    durationMs: durationMs,
    includeBeatGroove: includeBeatGroove,
  );
  void loadCuratedSong(String deckId, String songQuery) =>
      _trackLoader.loadCuratedSong(deckId, songQuery);
  void loadPresetTrack(String deckId, String trackName) =>
      _trackLoader.loadPresetTrack(deckId, trackName);
  void loadTrackSimple(
    String deckId, {
    required String title,
    required double bpm,
    String camelotKey = '8B',
    String artist = 'Estudio',
    bool reloadAudioPlayer = true,
  }) => _trackLoader.loadTrackSimple(
    deckId,
    title: title,
    bpm: bpm,
    camelotKey: camelotKey,
    artist: artist,
    reloadAudioPlayer: reloadAudioPlayer,
  );
  Future<void> loadDeckTrack({
    required String deckId,
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    String? artist,
    double? bpm,
  }) => _trackLoader.loadDeckTrack(
    deckId: deckId,
    filePath: filePath,
    wavBytes: wavBytes,
    title: title,
    artist: artist,
    bpm: bpm,
  );
  void setCrossfaderPosition(double position) =>
      _mixerFx.setCrossfaderPosition(position);
  void setCrossfaderCurve(CrossfaderCurve curve) =>
      _mixerFx.setCrossfaderCurve(curve);
  void setMasterVolume(double volume) => _mixerFx.setMasterVolume(volume);
  void togglePlay(String deckId) => _mixerFx.togglePlay(deckId);
  void playDeck(String deckId) => _mixerFx.playDeck(deckId);
  void pauseDeck(String deckId) => _mixerFx.pauseDeck(deckId);
  void stopAll() => _mixerFx.stopAll();
  void triggerCue(String deckId) => _mixerFx.triggerCue(deckId);
  void syncBpm(String deckId) => _mixerFx.syncBpm(deckId);
  void adjustPitch(String deckId, double delta) =>
      _mixerFx.adjustPitch(deckId, delta);
  void resetPitch(String deckId) => _mixerFx.resetPitch(deckId);
  void syncDeckToBpm(String deckId, double targetBpm) =>
      _mixerFx.syncDeckToBpm(deckId, targetBpm);
  void triggerHotCue(String deckId, int index) =>
      _mixerFx.triggerHotCue(deckId, index);
  void setQuantize(String deckId, bool active) {
    _ctx.orchestrator.setQuantize(deckId, active);
    if (!_ctx.isDisposed) _ctx.notifyListeners();
  }

  void setBeatGrid(String deckId, DjBeatGrid grid) {
    if (!grid.isValid) return;
    _ctx.orchestrator.setBeatGrid(deckId, grid);
    _ctx.syncDeckTempoEffects(deckId);
    final deck = deckId == 'A' ? deckA : deckB;
    final path = deck.audioPath;
    if (path != null && path.isNotEmpty) {
      unawaited(
        _ctx.updateTrackGrid(
          path,
          grid,
          fallback: DjTrackAnalysisEntry(
            bpm: grid.bpm,
            offsetMs: grid.offsetMs,
            durationMs: deck.durationMs,
            waveform: deckId == 'A' ? waveformA : waveformB,
          ),
        ),
      );
    }
    if (!_ctx.isDisposed) _ctx.notifyListeners();
  }

  void setHotCueStyle(String deckId, int index, DjHotCueStyle style) {
    _ctx.orchestrator.setHotCueStyle(deckId, index, style);
    _ctx.persistHotCues?.call(deckId, index);
    if (!_ctx.isDisposed) _ctx.notifyListeners();
  }

  void clearHotCue(String deckId, int index) =>
      _mixerFx.clearHotCue(deckId, index);
  void toggleEqKill(String deckId, String band) =>
      _mixerFx.toggleEqKill(deckId, band);
  void setEqGains(String deckId, {double? low, double? mid, double? high}) =>
      _mixerFx.setEqGains(deckId, low: low, mid: mid, high: high);
  void setEqBypass(String deckId, bool bypassed) =>
      _mixerFx.setEqBypass(deckId, bypassed);
  void setChannelFilter(String deckId, double position) =>
      _mixerFx.setChannelFilter(deckId, position);
  void setFilterBypass(String deckId, bool bypassed) =>
      _mixerFx.setFilterBypass(deckId, bypassed);
  void toggleChannelDelay(String deckId) => _mixerFx.toggleChannelDelay(deckId);
  void setChannelDelayDivision(String deckId, DjDelayDivision division) =>
      _mixerFx.setChannelDelayDivision(deckId, division);
  void setChannelDelayParams(
    String deckId, {
    double? feedback,
    double? dryWet,
  }) => _mixerFx.setChannelDelayParams(
    deckId,
    feedback: feedback,
    dryWet: dryWet,
  );
  void toggleBeatFx(String deckId) => _mixerFx.toggleBeatFx(deckId);
  void setBeatFxType(String deckId, DjBeatFxType type) =>
      _mixerFx.setBeatFxType(deckId, type);
  void setBeatFxDivision(String deckId, DjBeatFxDivision division) =>
      _mixerFx.setBeatFxDivision(deckId, division);
  void setBeatFxParams(String deckId, {double? dryWet, double? param}) =>
      _mixerFx.setBeatFxParams(deckId, dryWet: dryWet, param: param);
  void setDeckReverbSend(String deckId, double sendLevel) =>
      _mixerFx.setDeckReverbSend(deckId, sendLevel);
  void startRecording({DjSessionRecordingFormat? format}) =>
      _mixerFx.startRecording(format: format);
  void pauseRecording() => _mixerFx.pauseRecording();
  void resumeRecording() => _mixerFx.resumeRecording();
  void togglePauseRecording() => _mixerFx.togglePauseRecording();
  void setRecordingFormat(DjSessionRecordingFormat format) =>
      _mixerFx.setRecordingFormat(format);
  void addRecordingCueMarker({
    String? deckId,
    String? title,
    String? performer,
  }) => _mixerFx.addRecordingCueMarker(
    deckId: deckId,
    title: title,
    performer: performer,
  );
  String buildRecordingCueSheet({
    String audioFileName = 'dj_session.wav',
    String sessionTitle = 'Tunner Live DJ Set',
    String sessionPerformer = 'Tunner DJ',
  }) => _mixerFx.buildRecordingCueSheet(
    audioFileName: audioFileName,
    sessionTitle: sessionTitle,
    sessionPerformer: sessionPerformer,
  );
  Uint8List? stopRecording() => _mixerFx.stopRecording();
  void clearRecording() => _mixerFx.clearRecording();
  Future<bool> exportTrackHistory(DjTrackHistoryFormat format) =>
      _mixerFx.exportTrackHistory(format);

  Future<bool> saveRecordingToDisk(
    String filePath, {
    bool includeCueSheet = true,
  }) =>
      _mixerFx.saveRecordingToDisk(filePath, includeCueSheet: includeCueSheet);
  Future<bool> exportRecordingCueSheet(
    String filePath, {
    String? audioFileName,
  }) =>
      _mixerFx.exportRecordingCueSheet(filePath, audioFileName: audioFileName);
  void setDeckVolume(String deckId, double volume) =>
      _deckTransport.setDeckVolume(deckId, volume);
  void seekDeck(String deckId, int positionMs) =>
      _deckTransport.seekDeck(deckId, positionMs);
  void setJogMode(DjJogMode mode) => _deckTransport.setJogMode(mode);
  void setJogTorque(double torque) => _deckTransport.setJogTorque(torque);
  void setJogSensitivity(double sensitivity) =>
      _deckTransport.setJogSensitivity(sensitivity);
  void beginJogTouch(String deckId) => _deckTransport.beginJogTouch(deckId);
  void endJogTouch(String deckId, {double angularVelocity = 0.0}) =>
      _deckTransport.endJogTouch(deckId, angularVelocity: angularVelocity);
  void beginScratch(String deckId) => _deckTransport.beginScratch(deckId);
  void endScratch(String deckId) => _deckTransport.endScratch(deckId);
  void scratchDeck(String deckId, double deltaRadians) =>
      _deckTransport.scratchDeck(deckId, deltaRadians);
  void rewindDeck(String deckId, {int milliseconds = 5000}) =>
      _deckTransport.rewindDeck(deckId, milliseconds: milliseconds);
  void fastForwardDeck(String deckId, {int milliseconds = 5000}) =>
      _deckTransport.fastForwardDeck(deckId, milliseconds: milliseconds);
  void jumpToStart(String deckId) => _deckTransport.jumpToStart(deckId);
  void adjustDeckVolume(String deckId, double delta) =>
      _deckTransport.adjustDeckVolume(deckId, delta);
  String formatDeckVolumeDb(String deckId) =>
      _deckTransport.formatDeckVolumeDb(deckId);
  Future<void> bindKey(String keyLabel, DjAction action) =>
      _deckTransport.bindKey(keyLabel, action);
  Future<void> resetKeymapToDefault() => _deckTransport.resetKeymapToDefault();
  double getControlValue(DjSkinZoneEntity zone) =>
      _deckTransport.getControlValue(zone);
  void updateContinuousControl(DjSkinZoneEntity zone, double delta) =>
      _deckTransport.updateContinuousControl(zone, delta);
  void toggleShowKeyBadges([bool? val]) =>
      _hardwareInput.toggleShowKeyBadges(val);
  void setKeymapProfile(DjKeymapProfileEntity profile) =>
      _hardwareInput.setKeymapProfile(profile);
  bool handleKeyEvent(KeyEvent event) => _hardwareInput.handleKeyEvent(event);
  void selectSkin(String skinId) => _hardwareInput.selectSkin(skinId);
  void toggleHardwareView() => _hardwareInput.toggleHardwareView();
  void toggleProWorkstation() => _hardwareInput.toggleProWorkstation();
  void setStemGain(String deckId, DjStemType type, double gain) =>
      _hardwareInput.setStemGain(deckId, type, gain);
  void toggleStem(String deckId, DjStemType type) =>
      _hardwareInput.toggleStem(deckId, type);
  void applyStemPreset(String deckId, String preset) =>
      _hardwareInput.applyStemPreset(deckId, preset);
  void toggleKeyLock(String deckId) => _hardwareInput.toggleKeyLock(deckId);
  void syncKey(String deckId) => _hardwareInput.syncKey(deckId);
  void setTrim(String deckId, double trim) =>
      _hardwareInput.setTrim(deckId, trim);
  void toggleLoop(String deckId) => _hardwareInput.toggleLoop(deckId);
  void setLoopBeats(String deckId, double beats) =>
      _hardwareInput.setLoopBeats(deckId, beats);
  void beginLoopRoll(String deckId) => _hardwareInput.beginLoopRoll(deckId);
  void endLoopRoll(String deckId) => _hardwareInput.endLoopRoll(deckId);
  bool isLoopRollActive(String deckId) =>
      _ctx.loopRollSnapshots.containsKey(deckId);

  void halveLoop(String deckId) => _hardwareInput.halveLoop(deckId);
  void doubleLoop(String deckId) => _hardwareInput.doubleLoop(deckId);
  void toggleSlipMode(String deckId) => _hardwareInput.toggleSlipMode(deckId);
  void beginHotCueHold(String deckId, int slot) =>
      _hardwareInput.beginHotCueHold(deckId, slot);
  void endHotCueHold(String deckId, int slot) =>
      _hardwareInput.endHotCueHold(deckId, slot);
  void beatJump(String deckId, double beats) =>
      _hardwareInput.beatJump(deckId, beats);
  void triggerSamplerPad(DjSamplerPadType pad) =>
      _hardwareInput.triggerSamplerPad(pad);
  void triggerSamplerBuffer(
    Float32List audioSamples, {
    int sampleRate = 44100,
    DjSamplerPadType pad = DjSamplerPadType.stadiumImpact,
  }) => _hardwareInput.triggerSamplerBuffer(
    audioSamples,
    sampleRate: sampleRate,
    pad: pad,
  );
  void startSmartAutomix(AutomixDirection dir, {int durationBars = 8}) =>
      _hardwareInput.startSmartAutomix(dir, durationBars: durationBars);
  void cancelSmartAutomix() => _hardwareInput.cancelSmartAutomix();
  void toggleCueMonitor(String deckId) =>
      _hardwareInput.toggleCueMonitor(deckId);
  void toggleSplitCue() => _hardwareInput.toggleSplitCue();
  Float32List generateSplitCueChunk({
    required Float32List sliceA,
    required Float32List sliceB,
  }) => _hardwareInput.generateSplitCueChunk(sliceA: sliceA, sliceB: sliceB);
  void runShowcaseRoutine() => _hardwareInput.runShowcaseRoutine();
  void cancelShowcaseRoutine() => _hardwareInput.cancelShowcaseRoutine();
  void toggleLearnMode() => _hardwareInput.toggleLearnMode();
  void selectZoneForMapping(DjSkinZoneEntity? zone) =>
      _hardwareInput.selectZoneForMapping(zone);
  void bindInputToZone(String inputToken, DjSkinZoneEntity zone) =>
      _hardwareInput.bindInputToZone(inputToken, zone);
  void injectGamepadInput(String token, {bool isDown = true}) =>
      _hardwareInput.injectGamepadInput(token, isDown: isDown);
  void executeAction(DjAction action) => _hardwareInput.executeAction(action);

  // External USB MIDI Controller & MIDI Learn API
  DjMidiProfileEntity get midiProfile => _midi.activeProfile;
  List<DjMidiProfileEntity> get savedMidiProfiles => _midi.savedProfiles;
  List<DjMidiDeviceInfo> get midiDevices => _midi.availableDevices;
  List<DjMidiDeviceInfo> get connectedMidiDevices => _midi.connectedDevices;
  bool get isMidiLearnActive => _midi.isLearnModeActive;
  DjAction? get pendingMidiLearnAction => _midi.pendingLearnAction;
  DjMidiContinuousParam? get pendingMidiLearnParam =>
      _midi.pendingLearnContinuousParam;
  DjMidiMessage? get lastMidiCapturedMessage => _midi.lastCapturedMessage;
  DjMidiConflict? get pendingMidiConflict => _midi.pendingConflict;

  Future<void> refreshMidiDevices() => _midi.refreshDevices();
  Future<bool> connectMidiDevice(String deviceId) =>
      _midi.connectDevice(deviceId);
  Future<void> disconnectMidiDevice(String deviceId) =>
      _midi.disconnectDevice(deviceId);
  Future<void> selectMidiProfile(DjMidiProfileEntity profile) =>
      _midi.selectProfile(profile);
  Future<void> saveMidiProfileAs(String name, {String? deviceName}) =>
      _midi.saveProfileAs(name, deviceName: deviceName);
  Future<void> deleteMidiProfile(String profileId) =>
      _midi.deleteProfile(profileId);
  Future<void> resetMidiProfileToDefault() => _midi.resetToDefault();
  void startMidiLearnAction(
    DjAction action, {
    DjMidiControlMode mode = DjMidiControlMode.momentary,
  }) => _midi.startLearnAction(action, mode: mode);
  void startMidiLearnContinuous(
    DjMidiContinuousParam param, {
    DjMidiControlMode? mode,
    DjMidiRelativeEncoding relativeEncoding =
        DjMidiRelativeEncoding.twosComplement,
  }) => _midi.startLearnContinuous(
    param,
    mode: mode,
    relativeEncoding: relativeEncoding,
  );
  void cancelMidiLearn() => _midi.cancelLearn();
  void resolveMidiConflict(DjMidiConflictResolution resolution) =>
      _midi.resolveConflict(resolution);
  void unbindMidiControl(
    String controlKey, {
    DjAction? action,
    DjMidiContinuousParam? param,
  }) => _midi.unbindControl(controlKey, action: action, param: param);
  bool injectMidiMessage(DjMidiMessage message) =>
      _midi.injectMidiMessage(message);
  bool injectRawMidiBytes(List<int> bytes, {String deviceId = 'default'}) =>
      _midi.injectRawMidiBytes(bytes, deviceId: deviceId);

  @override
  void dispose() {
    _ctx.isDisposed = true;
    _hardwareInput.cancelShowcaseRoutine();
    _ctx.playbackTicker?.cancel();
    _ctx.momentaryLedTimer?.cancel();
    _ctx.scratchTimerA?.cancel();
    _ctx.scratchTimerB?.cancel();
    _ctx.telemetryNotifier.dispose();
    _ctx.inputService.dispose();
    _midi.dispose();
    if (_ctx.cueMonitor.isSplitCueActive) {
      _ctx.orchestrator.toggleSplitCue();
      _ctx.syncCueRouting();
    }
    _ctx.deckAudioPlayer.dispose();
    if (_ctx.ownsSynthesizer) {
      _ctx.audioSynthesizer.dispose();
    }
    super.dispose();
  }
}
