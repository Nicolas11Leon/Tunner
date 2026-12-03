import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../../../core/logging/domain/i_studio_logger.dart';
import '../../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../../domain/dj_audio_processor.dart';
import '../../domain/dj_console_blueprint_entity.dart';
import '../../domain/dj_deck_audio_graph_port.dart';
import '../../domain/dj_gamepad_input_service.dart';
import '../../domain/dj_hardware_catalog.dart';
import '../../domain/i_dj_console_blueprint_storage_service.dart';
import '../../domain/i_dj_keymap_persistence_service.dart';
import '../../domain/dj_transition_sfx_synthesizer.dart';
import '../../domain/memory_dj_deck_audio_player.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_channel_fx_entity.dart';
import '../../domain/dj_controller_profile_entity.dart';
import '../../domain/dj_crossfader_entity.dart';
import '../../domain/dj_cue_monitor_entity.dart';
import '../../domain/dj_deck_entity.dart';
import '../../domain/dj_harmonic_camelot_engine.dart';
import '../../domain/dj_hardware_skin_entity.dart';
import '../../domain/dj_keymap_profile_entity.dart';
import '../../domain/dj_live_mix_recorder_entity.dart';
import '../../domain/dj_performance_orchestrator.dart';
import '../../domain/dj_sampler_bank_entity.dart';
import '../../domain/dj_skin_zone_entity.dart';
import '../../domain/dj_smart_automix_engine.dart';
import '../../domain/i_dj_deck_audio_player.dart';

class DjVmContext {
  final DjPerformanceOrchestrator orchestrator;
  final IDjKeymapPersistenceService persistenceService;
  final DjAudioProcessor audioProcessor;
  final IDjDeckAudioPlayer deckAudioPlayer;
  final IAudioSynthesizerService audioSynthesizer;
  final bool ownsSynthesizer;
  final StudioFileSystemRepository fileSystemRepository;
  final IPlatformFileGateway fileGateway;
  final IDjConsoleBlueprintStorageService blueprintStorageService;
  final IStudioLogger logger;
  late final DjGamepadInputService inputService;

  Timer? playbackTicker;
  Timer? momentaryLedTimer;
  Timer? scratchTimerA;
  Timer? scratchTimerB;
  DjAction? momentaryLitAction;
  double rotationAngleA = 0.0;
  double rotationAngleB = 0.0;
  bool isDisposed = false;
  Uint8List? lastRecordedWavBytes;

  /// Telemetría dedicada de alta frecuencia (30 Hz) para medidores VU y fase de beat.
  final ValueNotifier<({double vuA, double vuB, double phaseA, double phaseB})>
  telemetryNotifier =
      ValueNotifier<({double vuA, double vuB, double phaseA, double phaseB})>((
        vuA: 0.0,
        vuB: 0.0,
        phaseA: 0.0,
        phaseB: 0.0,
      ));

  // Hardware Skins & Gamepad Mapping
  DjHardwareSkinEntity baseActiveSkin = DjHardwareCatalog.ddjFlx4();
  bool isHardwareViewActive = false;
  bool isProWorkstationActive = false;
  bool showKeyBadges = true;
  bool isLearnModeActive = false;
  DjSkinZoneEntity? selectedZoneForMapping;
  String? lastCapturedInputToken;

  // Spectral RGB Waveforms & Last Sampler Buffer
  List<SpectralWaveformBucket> waveformA =
      DjTransitionSfxSynthesizer.generateSyntheticTrackWaveform(bpm: 124.0);
  List<SpectralWaveformBucket> waveformB =
      DjTransitionSfxSynthesizer.generateSyntheticTrackWaveform(bpm: 128.0);
  Float32List? lastSamplerBuffer;
  Float32List? deckSamplesA;
  Float32List? deckSamplesB;
  bool isExplicitDemoMode = true;

  // Showcase / Auto-Demo Routine (15s)
  bool isShowcaseRunning = false;
  Timer? showcaseTimer;
  int showcaseStep = 0;

  DjVmContext({
    DjPerformanceOrchestrator? orchestrator,
    IDjKeymapPersistenceService? persistenceService,
    DjAudioProcessor? audioProcessor,
    DjGamepadInputService? inputService,
    IDjDeckAudioPlayer? deckAudioPlayer,
    IAudioSynthesizerService? audioSynthesizer,
    this.ownsSynthesizer = false,
    StudioFileSystemRepository? fileSystemRepository,
    IPlatformFileGateway? fileGateway,
    IDjConsoleBlueprintStorageService? blueprintStorageService,
    this.logger = const NoOpStudioLogger(),
  }) : orchestrator = orchestrator ?? DjPerformanceOrchestrator(),
       persistenceService =
           persistenceService ?? const NoOpDjKeymapPersistenceService(),
       audioProcessor = audioProcessor ?? DjAudioProcessor(),
       deckAudioPlayer = deckAudioPlayer ?? MemoryDjDeckAudioPlayer(),
       audioSynthesizer =
           audioSynthesizer ?? const NoOpAudioSynthesizerService(),
       fileSystemRepository =
           fileSystemRepository ?? const NoOpStudioFileSystemRepository(),
       fileGateway = fileGateway ?? const NoOpPlatformFileGateway(),
       blueprintStorageService =
           blueprintStorageService ??
           const FallbackDjConsoleBlueprintStorageService() {
    final resolvedInputService = this.inputService =
        inputService ??
        DjGamepadInputService(
          profile: DjControllerProfileEntity.defaultUnified(),
        );

    resolvedInputService.onActionTriggered = (action) {
      (onExecuteAction?.call(action));
    };

    resolvedInputService.onInputCaptured = (inputToken) {
      onCapturedInput?.call(inputToken);
    };

    initAudioEngine();
  }

  /// Indica si el ticker periódico de 30 Hz está activo en este momento.
  bool get isTickerActive => playbackTicker?.isActive ?? false;

  bool get hasActiveTickerWork =>
      deckA.isPlaying ||
      deckB.isPlaying ||
      recorder.isRecording ||
      orchestrator.automix.isActive;

  void syncTickerLifecycle() {
    if (isDisposed) return;
    if (hasActiveTickerWork) {
      if (playbackTicker == null || !playbackTicker!.isActive) {
        onStartTicker?.call();
      }
    } else {
      playbackTicker?.cancel();
      playbackTicker = null;
    }
  }

  VoidCallback? onNotifyListeners;
  VoidCallback? onStartTicker;
  VoidCallback? onCancelShowcase;
  void Function(DjAction)? onExecuteAction;
  void Function(String)? onCapturedInput;

  void notifyListeners() {
    if (isDisposed) return;
    syncTickerLifecycle();
    onNotifyListeners?.call();
  }

  /// Indica si este ViewModel es propietario del sintetizador y debe liberarlo
  /// en [dispose]. Es `false` por defecto: el sintetizador inyectado por el
  /// composition root es compartido (dron, click y diapasón) y su ciclo de
  /// vida pertenece a quien lo creó.

  void initAudioEngine() {
    unawaited(deckAudioPlayer.loadDeckTrack('A'));
    unawaited(deckAudioPlayer.loadDeckTrack('B'));
    syncAudioVolumes();
  }

  void syncAudioVolumes() {
    final gains = orchestrator.getEffectiveGains();
    unawaited(deckAudioPlayer.setDeckVolume('A', gains.effectiveGainA));
    unawaited(deckAudioPlayer.setDeckVolume('B', gains.effectiveGainB));
    final player = deckAudioPlayer;
    if (player is IDjDeckAudioGraphFx) {
      unawaited(
        player.setDeckGainDb('A', orchestrator.getEffectiveGainDb('A')),
      );
      unawaited(
        player.setDeckGainDb('B', orchestrator.getEffectiveGainDb('B')),
      );
    }
  }

  void syncDeckEffects(String deckId) {
    final player = deckAudioPlayer;
    if (player is! IDjDeckAudioGraphFx) return;
    final id = normalizeDeckId(deckId);
    final deck = id == 'A' ? deckA : deckB;
    final fx = id == 'A' ? fxA : fxB;

    unawaited(
      player.setDeckEq(
        id,
        low: deck.gainLow,
        mid: deck.gainMid,
        high: deck.gainHigh,
        killLow: deck.isKillLow,
        killMid: deck.isKillMid,
        killHigh: deck.isKillHigh,
        bypassed: fx.isEqBypassed,
      ),
    );
    unawaited(
      player.setDeckFilter(
        id,
        fx.filterPosition,
        bypassed: fx.isFilterBypassed,
      ),
    );
    unawaited(
      player.setDeckDelay(
        id,
        active: fx.isDelayActive,
        delaySamples: fx.calculateDelaySamples(
          bpm: deck.effectiveBpm,
          sampleRate: audioProcessor.sampleRate,
        ),
        feedback: fx.delayFeedback,
        dryWet: fx.delayDryWet,
      ),
    );
    unawaited(player.setDeckReverbSend(id, sendLevel: fx.reverbSend));
  }

  DjDeckEntity get deckA => orchestrator.deckA;
  DjDeckEntity get deckB => orchestrator.deckB;
  DjCrossfaderEntity get crossfader => orchestrator.crossfader;
  DjKeymapProfileEntity get keymapProfile => orchestrator.keymapProfile;
  DjChannelFxEntity get fxA => orchestrator.fxA;
  DjChannelFxEntity get fxB => orchestrator.fxB;
  DjLiveMixRecorderEntity get recorder => orchestrator.recorder;
  double get masterVolume => orchestrator.masterVolume;

  /// Retorna el nivel VU calibrado [0.0, 1.2] midiendo la energía RMS real del audio
  /// en la ventana actual de 33 ms alrededor de la posición del cabezal de reproducción.
  double getVuLevel(String deckId) {
    final id = normalizeDeckId(deckId);
    final deck = id == 'A' ? deckA : deckB;
    if (!deck.isPlaying) return 0.0;
    final samples = id == 'A'
        ? (deckSamplesA ??
              (isExplicitDemoMode
                  ? audioProcessor.generateDemoGroove(
                      bpm: deck.effectiveBpm,
                      frequencyHz: 55.0,
                      durationMs: 4000,
                    )
                  : Float32List(0)))
        : (deckSamplesB ??
              (isExplicitDemoMode
                  ? audioProcessor.generateDemoGroove(
                      bpm: deck.effectiveBpm,
                      frequencyHz: 65.4,
                      durationMs: 4000,
                    )
                  : Float32List(0)));
    if (samples.isEmpty) return 0.0;

    final sampleRate = audioProcessor.sampleRate;
    final sliceLen = (sampleRate * 0.033).round();
    final maxStart = math.max(1, samples.length - sliceLen);
    final start =
        ((deck.currentPositionMs / 1000.0) * sampleRate).round() % maxStart;

    double sumSq = 0.0;
    int count = 0;
    for (int i = 0; i < sliceLen && (start + i) < samples.length; i++) {
      final s = samples[start + i];
      sumSq += s * s;
      count++;
    }
    if (count == 0) return 0.0;
    final rms = math.sqrt(sumSq / count);
    final isAllKilled = deck.isKillLow && deck.isKillMid && deck.isKillHigh;
    final effectiveLevel = isAllKilled
        ? 0.0
        : (rms *
              deck.volume *
              (deck.gainLow * 0.4 + deck.gainMid * 0.4 + deck.gainHigh * 0.2));
    return (effectiveLevel * 1.8).clamp(0.0, 1.2);
  }

  // Hardware skins & Pro Workstation getters
  DjHardwareSkinEntity get activeSkin =>
      baseActiveSkin.withActiveActions(activeLitActions);
  DjControllerProfileEntity get controllerProfile => inputService.profile;
  DjSamplerBankEntity get sampler => orchestrator.sampler;
  DjSmartAutomixEngine get automix => orchestrator.automix;
  DjCueMonitorEntity get cueMonitor => orchestrator.cueMonitor;
  CamelotCompatibility get harmonicCompatibility =>
      orchestrator.harmonicCompatibility;

  /// Returns the set of active actions currently illuminating physical LEDs.
  Set<DjAction> get activeLitActions {
    final lit = <DjAction>{};
    if (deckA.isPlaying) lit.add(DjAction.deckAPlayPause);
    if (deckB.isPlaying) lit.add(DjAction.deckBPlayPause);
    if (deckA.isSyncActive) lit.add(DjAction.deckASync);
    if (deckB.isSyncActive) lit.add(DjAction.deckBSync);
    if (deckA.isLoopActive) lit.add(DjAction.deckALoopToggle);
    if (deckB.isLoopActive) lit.add(DjAction.deckBLoopToggle);
    if (recorder.isRecording) lit.add(DjAction.toggleMixRecording);
    if (fxA.isDelayActive) lit.add(DjAction.deckAToggleDelay);
    if (fxB.isDelayActive) lit.add(DjAction.deckBToggleDelay);
    if (fxA.filterPosition.abs() > 0.05) lit.add(DjAction.deckAFilterReset);
    if (fxB.filterPosition.abs() > 0.05) lit.add(DjAction.deckBFilterReset);

    collectHotCueLitActions(deckA.hotCues, const [
      DjAction.deckAHotCue1,
      DjAction.deckAHotCue2,
      DjAction.deckAHotCue3,
      DjAction.deckAHotCue4,
    ], lit);
    collectHotCueLitActions(deckB.hotCues, const [
      DjAction.deckBHotCue1,
      DjAction.deckBHotCue2,
      DjAction.deckBHotCue3,
      DjAction.deckBHotCue4,
    ], lit);

    // Momentary action pulse (e.g. CUE hit, pad hit)
    if (momentaryLitAction != null) {
      lit.add(momentaryLitAction!);
    }

    return lit;
  }

  void triggerMomentaryPulse(DjAction action) {
    momentaryLitAction = action;
    momentaryLedTimer?.cancel();
    momentaryLedTimer = Timer(const Duration(milliseconds: 140), () {
      if (!isDisposed) {
        momentaryLitAction = null;
        notifyListeners();
      }
    });
  }

  void syncDeckPlaybackRate(String deckId) {
    final id = normalizeDeckId(deckId);
    final deck = id == 'A' ? deckA : deckB;
    final rate = deck.effectivePlaybackRate.clamp(0.5, 2.0);
    unawaited(deckAudioPlayer.setDeckPlaybackRate(id, rate));
    final player = deckAudioPlayer;
    if (player is IDjDeckAudioGraphFx) {
      unawaited(
        player.setDeckTimePitch(
          id,
          keyLock: deck.isKeyLockEnabled,
          tempoRatio: deck.pitchMultiplier.clamp(0.5, 2.0),
          pitchSemitones: deck.pitchSemitonesShift,
        ),
      );
    }
  }

  String normalizeDeckId(String deckId) {
    final lower = deckId.trim().toLowerCase();
    if (lower == 'a' || lower == 'deck_a') return 'A';
    if (lower == 'b' || lower == 'deck_b') return 'B';
    return deckId.trim().toUpperCase();
  }

  void collectHotCueLitActions(
    Map<int, int> hotCues,
    List<DjAction> actions,
    Set<DjAction> lit,
  ) {
    if (hotCues[0] != null || hotCues[1] != null) lit.add(actions[0]);
    if (hotCues[2] != null || (hotCues[1] != null && hotCues[0] != null)) {
      lit.add(actions[1]);
    }
    if (hotCues[3] != null || (hotCues[2] != null && hotCues[0] != null)) {
      lit.add(actions[2]);
    }
    if (hotCues[4] != null || (hotCues[3] != null && hotCues[0] != null)) {
      lit.add(actions[3]);
    }
  }
}

class FallbackDjConsoleBlueprintStorageService
    implements IDjConsoleBlueprintStorageService {
  const FallbackDjConsoleBlueprintStorageService();

  @override
  Future<void> saveBlueprint(DjConsoleBlueprintEntity blueprint) async {}

  @override
  Future<List<DjConsoleBlueprintEntity>> loadAllBlueprints() async => const [];

  @override
  Future<DjConsoleBlueprintEntity?> loadBlueprintById(String id) async => null;

  @override
  Future<void> deleteBlueprint(String id) async {}
}
