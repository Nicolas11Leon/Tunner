import 'dart:async';
import 'dart:typed_data';
import '../../../core/drag_drop/presentation/desktop_file_drop_region.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../tuner_viewmodel.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../modular_rack/presentation/modular_rack_viewmodel.dart';
import '../../dj_console/presentation/dj_console_view_model.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../core/file_system/domain/studio_file_type.dart';
import '../../../core/terminal/application/tunner_os_kernel.dart';
import '../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../core/audio/domain/audio_engine_latency_metrics.dart';
import '../../../core/audio/domain/i_native_audio_latency_metrics_provider.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/ffi/i_native_dsp_bridge.dart';
import '../../../core/audio/domain/i_studio_master_dsp_chain.dart';
import '../../../core/audio/domain/i_studio_audio_device_matrix_service.dart';
import '../../../core/audio/domain/i_studio_master_clock_service.dart';
import '../../../core/audio/domain/reverb/schroeder_reverb_engine.dart';
import '../../../core/audio/domain/spatial/binaural_panner_engine.dart';
import '../../../core/dsl/domain/studio_os_audio_kernel.dart';
import '../../../core/audio/presentation/studio_master_hardware_console_widget.dart';
import '../../../core/audio/presentation/studio_master_meter_mini_pill_widget.dart';
import '../../../app/terminal_feature_adapters.dart';
import '../../../app/terminal_audio_kernel_composition.dart';
import '../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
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
  final IPlatformFileGateway? platformFileGateway;
  final IAudioTranscoderPort? audioTranscoder;
  final IStudioAudioDeviceMatrixService? audioMatrixService;
  final IStudioMasterClockService? masterClockService;
  final IStudioPatchbayRoutingService? patchbayService;
  final IStudioLogger? logger;
  final ModularRackViewModel? modularRackViewModel;
  final DjConsoleViewModel? djConsoleViewModel;
  final MediaVaultViewModel? mediaVaultViewModel;
  final INativeDspBridge? nativeDspBridge;
  final IStudioMasterDspChain? masterDspChain;
  final void Function(MainShellContext)? onContextCreated;

  const MainAppShell({
    super.key,
    this.initialIndex = 0,
    this.fileSystemService,
    this.platformFileGateway,
    this.audioTranscoder,
    this.audioMatrixService,
    this.masterClockService,
    this.patchbayService,
    this.logger,
    this.modularRackViewModel,
    this.djConsoleViewModel,
    this.mediaVaultViewModel,
    this.nativeDspBridge,
    this.masterDspChain,
    this.onContextCreated,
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
  late final IStudioLogger _logger;
  late final IStudioAudioDeviceMatrixService? _audioMatrixService;
  late final IStudioMasterClockService? _masterClockService;
  late final IStudioPatchbayRoutingService? _patchbayService;

  T? _tryRead<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _logger =
        widget.logger ?? _tryRead<IStudioLogger>() ?? const NoOpStudioLogger();
    _audioMatrixService =
        widget.audioMatrixService ??
        _tryRead<IStudioAudioDeviceMatrixService>();
    _masterClockService =
        widget.masterClockService ?? _tryRead<IStudioMasterClockService>();
    _patchbayService =
        widget.patchbayService ?? _tryRead<IStudioPatchbayRoutingService>();

    _ctx = MainShellContext(
      getContext: () => context,
      isMounted: () => mounted,
      updateState: _updateState,
      logger: _logger,
      widgetModularRackViewModel: widget.modularRackViewModel,
      widgetDjConsoleViewModel: widget.djConsoleViewModel,
      widgetMediaVaultViewModel: widget.mediaVaultViewModel,
      patchbayService: _patchbayService,
    );
    widget.onContextCreated?.call(_ctx);
    _fileActions = MainShellFileActions(_ctx);
    _shortcuts = MainShellShortcuts(_ctx, _fileActions);
    _inspector = MainShellInspector(_ctx);
    _navTree = MainShellNavigationTree(_ctx, _fileActions, _inspector);
    _body = MainShellBody(_ctx, _fileActions, _inspector, _navTree);
    _ctx.onOpenMasterConsoleModal =
        (_audioMatrixService != null && _masterClockService != null)
        ? () => StudioMasterHardwareConsoleWidget.show(
            context,
            matrixService: _audioMatrixService,
            clockService: _masterClockService,
          )
        : () {};
    _ctx.onMasterTogglePlayPause = _masterClockService != null
        ? () => _masterClockService.togglePlayPause()
        : () {};
    _ctx.onMasterStop = _masterClockService != null
        ? () => _masterClockService.stopTransport()
        : () {};
    _ctx.getAudioMatrix = _audioMatrixService != null
        ? () => _audioMatrixService.matrix
        : () => AudioDeviceMatrixEntity.defaultConfiguration();
    _ctx.getAudioLatencyMetrics = _audioMatrixService != null
        ? () => _audioMatrixService.audioLatencyMetrics
        : () => const AudioEngineLatencyMetrics.unavailable();
    _ctx.buildMasterMeterPill = _audioMatrixService != null
        ? (onTap) => StudioMasterMeterMiniPillWidget(
            matrixService: _audioMatrixService,
            onTap: onTap,
            logger: _logger,
          )
        : (_) => const SizedBox.shrink();
    _ctx.globalActions = Map<Type, Action<Intent>>.unmodifiable(
      _shortcuts.buildGlobalActions(),
    );
    _ctx.currentIndex = widget.initialIndex;

    _ctx.fileSystemService =
        widget.fileSystemService ??
        _tryRead<IStudioWorkspaceFileSystem>() ??
        NoOpStudioWorkspaceFileSystem();
    _ctx.platformFileGateway =
        widget.platformFileGateway ??
        _tryRead<IPlatformFileGateway>() ??
        const NoOpPlatformFileGateway();
    _ctx.fileSystemService.onOpenFile = _fileActions.handleOpenFile;
    _ctx.fileSystemService.onFileMusicalAction =
        _fileActions.handleFileMusicalAction;
    unawaited(_ctx.fileSystemService.initializeWorkspace());

    final existingVm = _tryRead<TunerViewModel>();
    _ctx.audioTranscoder =
        widget.audioTranscoder ??
        _tryRead<IAudioTranscoderPort>() ??
        ((existingVm != null &&
                existingVm.audioTranscoder is! NoOpAudioTranscoderPort)
            ? existingVm.audioTranscoder
            : const NoOpAudioTranscoderPort());

    _audioMatrixService?.addListener(_fileActions.onAudioMatrixChanged);

    if (_masterClockService != null) {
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
    }

    final terminalAudioKernel = StudioOsAudioKernel();
    final terminalReverbEngine = SchroederReverbEngine();
    final terminalSpatialEngine = BinauralPannerEngine();
    final terminalComposition = TerminalAudioKernelComposition.create(
      kernel: terminalAudioKernel,
      matrixService: _audioMatrixService,
      clockService: _masterClockService,
      reverbEngine: terminalReverbEngine,
      spatialEngine: terminalSpatialEngine,
    );
    _ctx.terminalKernel = TunnerOsKernel(
      onNavigateTab: _fileActions.navigateToTab,
      inputEngine: _audioMatrixService?.inputEngine,
      outputEngine: _audioMatrixService?.outputEngine,
      fileSystemRepository: _ctx.fileSystemService.fileSystemRepository,
      matrixService: _audioMatrixService,
      clockService: _masterClockService,
      earTrainingEngine: EbbinghausTerminalAdapter(),
      vocalEvaluator: const VocalPedagogyTerminalAdapter(),
      nativeDspBridge: widget.nativeDspBridge ?? _tryRead<INativeDspBridge>(),
      masterDspChain:
          widget.masterDspChain ?? _tryRead<IStudioMasterDspChain>(),
      audioKernel: terminalAudioKernel,
      ownsAudioKernel: true,
      reverbEngine: terminalReverbEngine,
      spatialEngine: terminalSpatialEngine,
      kernelBridge: terminalComposition.bridge,
      heavyComputeRunner: terminalComposition.heavyComputeRunner,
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
    _ctx.testModularRackViewModel?.bindTunerViewModel(vm);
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
    _audioMatrixService?.removeListener(_fileActions.onAudioMatrixChanged);
    _unbindTunerViewModel();
    if (_ctx.fileSystemService.onOpenFile == _fileActions.handleOpenFile) {
      _ctx.fileSystemService.onOpenFile = null;
    }
    if (_ctx.fileSystemService.onFileMusicalAction ==
        _fileActions.handleFileMusicalAction) {
      _ctx.fileSystemService.onFileMusicalAction = null;
    }
    if (_masterClockService != null) {
      _masterClockService.onPlayAll = null;
      _masterClockService.onPauseAll = null;
      _masterClockService.onStopAll = null;
      _masterClockService.onBpmChanged = null;
    }
    _ctx.terminalKernel.onReadCapturedFrequencies = null;
    _ctx.terminalKernel.onReadCapturedAmplitudes = null;
    _ctx.terminalKernel.onTriggerSynthNote = null;
    _ctx.terminalKernel.projectPort = null;
    _ctx.terminalKernel.scorePlaybackCoordinator = null;
    _ctx.terminalKernel.synthVoicePool = null;
    _ctx.terminalKernel.dispose();
    _ctx.disposeViewModels();
    super.dispose();
  }

  Future<Uint8List?> _readDroppedFile(String path) async {
    final gateway = _ctx.platformFileGateway;
    if (gateway is IStudioFileBytesReader) {
      return (gateway as IStudioFileBytesReader).readFileBytes(path);
    }
    throw StateError('La lectura de archivos externos no está disponible');
  }

  @override
  Widget build(BuildContext context) => DesktopFileDropRegion(
    readBytes: _readDroppedFile,
    onOpen: (file) async {
      if (_ctx.currentIndex == 5 && file.fileType == StudioFileType.audioWav) {
        await _fileActions.handleFileMusicalAction(
          file,
          StudioFileMusicalAction.loadInDjDeckA,
        );
      } else {
        await _fileActions.handleOpenFile(file);
      }
    },
    onError: (message) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    },
    child: _body.buildShellBody(context),
  );

  void _updateState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }
}
