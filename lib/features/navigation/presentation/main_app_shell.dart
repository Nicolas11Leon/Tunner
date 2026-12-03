import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/studio_composition_root.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../../dj_console/domain/dj_sampler_bank_entity.dart';
import '../../media_vault/domain/media_asset_entity.dart';
import '../../media_vault/domain/media_synergy_target.dart';
import '../../tuner_viewmodel.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../modular_rack/presentation/modular_rack_viewmodel.dart';
import '../../dj_console/presentation/dj_console_view_model.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../core/terminal/application/tunner_os_kernel.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';
import '../../../core/audio/infrastructure/studio_master_clock_service.dart';
import '../../../core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_hardware_persistence_service.dart';
import '../../../core/audio/infrastructure/studio_audio_input_engine.dart';
import '../../../core/audio/presentation/studio_master_hardware_console_widget.dart';
import '../../../core/audio/presentation/studio_master_meter_mini_pill_widget.dart';
import '../../../app/terminal_feature_adapters.dart';
import '../../../core/channels/domain/studio_patchbay_routing_service.dart';
import '../../media_vault/presentation/media_vault_viewmodel.dart';
import 'controllers/main_shell_context.dart';
import 'controllers/main_shell_file_actions.dart';
import 'controllers/main_shell_shortcuts.dart';
import 'widgets/main_shell_body.dart';
import 'widgets/main_shell_inspector.dart';
import 'widgets/main_shell_navigation_tree.dart';

/// el Tutor de Aprendizaje, el Estudio de Grabación y la Biblioteca de Canciones,
/// integrando el Quick Action Dock y el despachador de atajos globales de memoria muscular.
class MainAppShell extends StatefulWidget {
  final int initialIndex;
  final IStudioWorkspaceFileSystem? fileSystemService;
  final IAudioTranscoderPort? audioTranscoder;

  const MainAppShell({
    super.key,
    this.initialIndex = 0,
    this.fileSystemService,
    this.audioTranscoder,
  });

  @override
  State<MainAppShell> createState() => _MainAppShellState();
}

class _MainAppShellState extends State<MainAppShell> {
  late final MainShellContext _ctx;
  late final MainShellFileActions _fileActions;
  late final MainShellShortcuts _shortcuts;
  late final MainShellInspector _inspector;
  late final MainShellNavigationTree _navTree;
  late final MainShellBody _body;
  late final StudioAudioDeviceMatrixService _audioMatrixService;
  late final StudioMasterClockService _masterClockService;
  StudioAudioInputEngine? _ownedAudioInput;
  bool _ownsAudioMatrixService = false;
  bool _ownsClockService = false;

  @override
  void initState() {
    super.initState();
    _ctx = MainShellContext(
      getContext: () => context,
      isMounted: () => mounted,
      updateState: _updateState,
      logger: StudioDebugLogger.instance,
    );
    _fileActions = MainShellFileActions(_ctx);
    _shortcuts = MainShellShortcuts(_ctx, _fileActions);
    _inspector = MainShellInspector(_ctx);
    _navTree = MainShellNavigationTree(_ctx, _fileActions, _inspector);
    _body = MainShellBody(_ctx, _fileActions, _inspector, _navTree);
    _ctx.onOpenMasterConsoleModal = () =>
        StudioMasterHardwareConsoleWidget.show(
          context,
          matrixService: _audioMatrixService,
          clockService: _masterClockService,
        );
    _ctx.onMasterTogglePlayPause = () => _masterClockService.togglePlayPause();
    _ctx.onMasterStop = () => _masterClockService.stopTransport();
    _ctx.getAudioMatrix = () => _audioMatrixService.matrix;
    _ctx.buildMasterMeterPill = (onTap) => StudioMasterMeterMiniPillWidget(
      matrixService: _audioMatrixService,
      onTap: onTap,
    );
    _ctx.globalActions = Map<Type, Action<Intent>>.unmodifiable(
      _shortcuts.buildGlobalActions(),
    );
    _ctx.currentIndex = widget.initialIndex;
    StudioCompositionRoot? root;
    try {
      root = context.read<StudioCompositionRoot>();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'MainAppShell',
        'StudioCompositionRoot opcional no montado en contexto: $e',
        error: e,
        stackTrace: st,
      );
      root = null;
    }

    _ctx.modularRackViewModel = root != null
        ? root.createModularRackViewModel()
        : ModularRackViewModel();
    _ctx.djConsoleViewModel = root != null
        ? root.createDjConsoleViewModel()
        : DjConsoleViewModel();
    _ctx.mediaVaultViewModel = root != null
        ? root.createMediaVaultViewModel()
        : MediaVaultViewModel();
    _ctx.mediaVaultViewModel.onDispatchToTool = (asset, target) {
      final samples = (asset.pcmSamples != null && asset.pcmSamples!.isNotEmpty)
          ? Float32List.fromList(asset.pcmSamples!)
          : Float32List(4410);
      switch (target) {
        case MediaSynergyTarget.djDeckA:
        case MediaSynergyTarget.djDeckB:
          final deckId = target == MediaSynergyTarget.djDeckA ? 'A' : 'B';
          _ctx.djConsoleViewModel.loadTrackWithBeatTracking(
            deckId,
            title: asset.title,
            artist: asset.kind.displayName,
            audioSamples: samples,
            sampleRate: asset.sampleRate,
          );
          break;
        case MediaSynergyTarget.djSamplerPad:
          _ctx.djConsoleViewModel.triggerSamplerPad(
            DjSamplerPadType.values.first,
          );
          break;
        case MediaSynergyTarget.scoreEditor:
          TunerViewModel? tunerVm;
          try {
            tunerVm = context.read<TunerViewModel>();
          } on ProviderNotFoundException {
            tunerVm = null;
          }
          if (tunerVm != null && asset.rawBytes != null) {
            unawaited(
              tunerVm.importScoreFromBytes(asset.rawBytes!, asset.fileName),
            );
          }
          break;
        case MediaSynergyTarget.mixerChannel:
          StudioPatchbayRoutingService().publishChannelParameters(
            'canal_c',
            title: asset.title,
            bpm: asset.bpm,
            key: asset.camelotKey,
            isPlaying: true,
            pcmBuffer: samples,
          );
          break;
      }
    };

    IStudioWorkspaceFileSystem? injectedFileSystem;
    if (widget.fileSystemService != null) {
      injectedFileSystem = widget.fileSystemService;
    } else {
      try {
        injectedFileSystem = context.read<IStudioWorkspaceFileSystem>();
      } on ProviderNotFoundException {
        injectedFileSystem = null;
      }
    }
    _ctx.fileSystemService =
        injectedFileSystem ??
        root?.fileSystemService ??
        NoOpStudioWorkspaceFileSystem();
    _ctx.platformFileGateway =
        root?.platformFileGateway ?? const NoOpPlatformFileGateway();
    _ctx.fileSystemService.onOpenFile = _fileActions.handleOpenFile;
    _ctx.fileSystemService.onFileMusicalAction =
        _fileActions.handleFileMusicalAction;
    unawaited(_ctx.fileSystemService.initializeWorkspace());

    TunerViewModel? existingVm;
    try {
      existingVm = context.read<TunerViewModel>();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'MainAppShell',
        'TunerViewModel opcional no montado en contexto: $e',
        error: e,
        stackTrace: st,
      );
      existingVm = null;
    }

    _ctx.audioTranscoder =
        widget.audioTranscoder ??
        root?.audioTranscoder ??
        ((existingVm != null &&
                existingVm.audioTranscoder is! NoOpAudioTranscoderPort)
            ? existingVm.audioTranscoder
            : const FfmpegAudioTranscoderService());

    if (root != null) {
      _audioMatrixService = root.audioMatrixService;
      _ownsAudioMatrixService = false;
      _masterClockService = root.masterClockService;
      _ownsClockService = false;
    } else if (existingVm?.audioDeviceMatrixService
        is StudioAudioDeviceMatrixService) {
      _audioMatrixService =
          existingVm!.audioDeviceMatrixService!
              as StudioAudioDeviceMatrixService;
      _ownsAudioMatrixService = false;
      _masterClockService = StudioMasterClockService(initialBpm: 120.0);
      _ownsClockService = true;
    } else {
      final audioEngine = StudioAudioEngine();
      final audioInput = StudioAudioInputEngine();
      final audioPersistence = StudioAudioHardwarePersistenceService();
      _ownedAudioInput = audioInput;
      _audioMatrixService = StudioAudioDeviceMatrixService(
        outputEngine: audioEngine,
        inputEngine: audioInput,
        persistenceService: audioPersistence,
      );
      _ownsAudioMatrixService = true;
      _masterClockService = StudioMasterClockService(initialBpm: 120.0);
      _ownsClockService = true;
    }
    _audioMatrixService.addListener(_fileActions.onAudioMatrixChanged);

    _masterClockService.onPlayAll = () {
      final vm = context.read<TunerViewModel>();
      if (!vm.isMetronomeActive) vm.toggleMetronome();
      _ctx.djConsoleViewModel.playDeck('A');
    };
    _masterClockService.onPauseAll = () {
      final vm = context.read<TunerViewModel>();
      if (vm.isMetronomeActive) vm.toggleMetronome();
      _ctx.djConsoleViewModel.pauseDeck('A');
    };
    _masterClockService.onStopAll = () {
      final vm = context.read<TunerViewModel>();
      if (vm.isMetronomeActive) vm.toggleMetronome();
      _ctx.djConsoleViewModel.stopAll();
    };
    _masterClockService.onBpmChanged = (bpm) {
      final vm = context.read<TunerViewModel>();
      vm.updateBpm(bpm.round());
      _ctx.djConsoleViewModel.syncDeckToBpm('A', bpm);
      _ctx.djConsoleViewModel.syncDeckToBpm('B', bpm);
    };

    _ctx.terminalKernel = TunnerOsKernel(
      onNavigateTab: _fileActions.navigateToTab,
      inputEngine: _audioMatrixService.inputEngine,
      outputEngine: _audioMatrixService.outputEngine,
      fileSystemRepository: _ctx.fileSystemService.fileSystemRepository,
      matrixService: _audioMatrixService,
      clockService: _masterClockService,
      earTrainingEngine: EbbinghausTerminalAdapter(),
      vocalEvaluator: const VocalPedagogyTerminalAdapter(),
      onDjLoadTrack: (deckId, track) {
        if (track.toLowerCase().contains('elisa')) {
          _ctx.djConsoleViewModel.loadCuratedSong(deckId, 'elisa');
        } else {
          _ctx.djConsoleViewModel.loadPresetTrack(deckId, track);
        }
      },
      onDjTogglePlay: (deckId) => _ctx.djConsoleViewModel.togglePlay(deckId),
      onDjPlayDeck: (deckId) => _ctx.djConsoleViewModel.playDeck(deckId),
      onDjPauseDeck: (deckId) => _ctx.djConsoleViewModel.pauseDeck(deckId),
      onDjSetCrossfader: (val) =>
          _ctx.djConsoleViewModel.setCrossfaderPosition(val),
      onSetTheme: (themeId) {
        final vm = context.read<TunerViewModel>();
        vm.setPaletteById(themeId);
        vm.setActiveStudioThemeId(themeId);
        StudioThemeScope.controllerOf(context)?.selectById(themeId);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm = context.read<TunerViewModel>();
    if (identical(_ctx.boundViewModel, vm)) return;
    _bindTunerViewModel(vm);
  }

  void _bindTunerViewModel(TunerViewModel vm) {
    _unbindTunerViewModel();
    _ctx.boundViewModel = vm;
    _ctx.modularRackViewModel.bindTunerViewModel(vm);
    _ctx.terminalKernel.synthVoicePool = vm.polyphonicVoicePool;
    _ctx.terminalKernel.scorePlaybackCoordinator = ScorePlaybackTerminalAdapter(
      vm.scorePlaybackCoordinator,
    );
    _ctx.terminalKernel.projectPort = TunerProjectTerminalAdapter(vm);
    _ctx.terminalKernel.onTriggerSynthNote = (midi, vel) =>
        vm.playMidiNoteTone(midi);
    _ctx.terminalKernel.onReadCapturedFrequencies = () =>
        List<double>.unmodifiable(_ctx.capturedFrequenciesRing);
    _ctx.terminalKernel.onReadCapturedAmplitudes = () =>
        List<double>.unmodifiable(_ctx.capturedAmplitudesRing);

    final double initialRms = vm.telemetryBus.rms.value;
    _ctx.latestObservedRms = (initialRms.isFinite ? initialRms : 0.0).clamp(
      0.0,
      1.0,
    );
    final double initialPitch = vm.telemetryBus.pitch.value.frequency;
    if (initialPitch.isFinite && initialPitch > 0.0) {
      _pushVocalTelemetrySample(initialPitch, _ctx.latestObservedRms);
    }

    vm.telemetryBus.rms.addListener(_onTelemetryRmsChanged);
    vm.telemetryBus.pitch.addListener(_onTelemetryPitchChanged);
  }

  void _unbindTunerViewModel() {
    final TunerViewModel? previousVm = _ctx.boundViewModel;
    if (previousVm != null) {
      previousVm.telemetryBus.rms.removeListener(_onTelemetryRmsChanged);
      previousVm.telemetryBus.pitch.removeListener(_onTelemetryPitchChanged);
    }
    _ctx.boundViewModel = null;
    _ctx.capturedFrequenciesRing.clear();
    _ctx.capturedAmplitudesRing.clear();
    _ctx.latestObservedRms = 0.0;
    _ctx.pendingRmsSampleUpdate = false;
  }

  void _onTelemetryRmsChanged() {
    final TunerViewModel? vm = _ctx.boundViewModel;
    if (vm == null) return;
    final double rawRms = vm.telemetryBus.rms.value;
    final double normalizedRms = (rawRms.isFinite ? rawRms : 0.0).clamp(
      0.0,
      1.0,
    );
    _ctx.latestObservedRms = normalizedRms;
    if (_ctx.pendingRmsSampleUpdate && _ctx.capturedAmplitudesRing.isNotEmpty) {
      // AcousticTelemetryBus publica pitch antes que rms dentro del mismo vsync;
      // actualizamos la amplitud de la muestra recien insertada para mantener el par real.
      _ctx.capturedAmplitudesRing.removeLast();
      _ctx.capturedAmplitudesRing.addLast(normalizedRms);
      _ctx.pendingRmsSampleUpdate = false;
    }
  }

  void _onTelemetryPitchChanged() {
    final TunerViewModel? vm = _ctx.boundViewModel;
    if (vm == null) return;
    final double f0 = vm.telemetryBus.pitch.value.frequency;
    if (!f0.isFinite || f0 <= 0.0) {
      _ctx.pendingRmsSampleUpdate = false;
      return;
    }
    _pushVocalTelemetrySample(f0, _ctx.latestObservedRms);
    _ctx.pendingRmsSampleUpdate = true;
    scheduleMicrotask(() {
      _ctx.pendingRmsSampleUpdate = false;
    });
  }

  void _pushVocalTelemetrySample(double frequencyHz, double rms) {
    if (_ctx.capturedFrequenciesRing.length >=
        MainShellContext.vocalRingCapacity) {
      _ctx.capturedFrequenciesRing.removeFirst();
    }
    if (_ctx.capturedAmplitudesRing.length >=
        MainShellContext.vocalRingCapacity) {
      _ctx.capturedAmplitudesRing.removeFirst();
    }
    _ctx.capturedFrequenciesRing.addLast(frequencyHz);
    _ctx.capturedAmplitudesRing.addLast(rms);
  }

  @override
  void dispose() {
    _audioMatrixService.removeListener(_fileActions.onAudioMatrixChanged);
    _unbindTunerViewModel();
    if (_ctx.fileSystemService.onOpenFile == _fileActions.handleOpenFile) {
      _ctx.fileSystemService.onOpenFile = null;
    }
    if (_ctx.fileSystemService.onFileMusicalAction ==
        _fileActions.handleFileMusicalAction) {
      _ctx.fileSystemService.onFileMusicalAction = null;
    }
    _masterClockService.onPlayAll = null;
    _masterClockService.onPauseAll = null;
    _masterClockService.onStopAll = null;
    _masterClockService.onBpmChanged = null;
    _ctx.terminalKernel.onReadCapturedFrequencies = null;
    _ctx.terminalKernel.onReadCapturedAmplitudes = null;
    _ctx.terminalKernel.onTriggerSynthNote = null;
    _ctx.terminalKernel.projectPort = null;
    _ctx.terminalKernel.scorePlaybackCoordinator = null;
    _ctx.terminalKernel.synthVoicePool = null;
    _ctx.terminalKernel.dispose();
    _ctx.modularRackViewModel.dispose();
    _ctx.djConsoleViewModel.dispose();
    _ctx.mediaVaultViewModel.dispose();
    if (_ownsAudioMatrixService) {
      _audioMatrixService.dispose();
    }
    _ownedAudioInput?.dispose();
    if (_ownsClockService) {
      _masterClockService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _body.buildShellBody(context);

  void _updateState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }
}
