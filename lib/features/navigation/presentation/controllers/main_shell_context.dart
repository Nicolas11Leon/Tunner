import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../../core/audio/domain/audio_engine_latency_metrics.dart';
import '../../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../../core/logging/domain/i_studio_logger.dart';
import '../../../../core/terminal/application/tunner_os_kernel.dart';
import '../../../../core/terminal/domain/tunner_os_command_entity.dart';
import '../../../dj_console/domain/dj_sampler_bank_entity.dart';
import '../../../dj_console/presentation/dj_console_view_model.dart';
import '../../../media_vault/domain/media_asset_entity.dart';
import '../../../media_vault/domain/media_synergy_target.dart';
import '../../../media_vault/presentation/media_vault_viewmodel.dart';
import '../../../modular_rack/presentation/modular_rack_viewmodel.dart';
import '../../../tuner_viewmodel.dart';

class MainShellContext {
  static const int vocalRingCapacity = 32;

  final BuildContext Function() getContext;
  final bool Function() isMounted;
  final void Function(VoidCallback) updateState;
  final IStudioLogger logger;
  final ModularRackViewModel? widgetModularRackViewModel;
  final DjConsoleViewModel? widgetDjConsoleViewModel;
  final MediaVaultViewModel? widgetMediaVaultViewModel;
  final IStudioPatchbayRoutingService? patchbayService;

  ModularRackViewModel? _modularRackViewModel;
  bool ownsModularRackVm = false;
  ModularRackViewModel? get testModularRackViewModel => _modularRackViewModel;
  ModularRackViewModel? get modularRackViewModelOrNull => _modularRackViewModel;

  DjConsoleViewModel? _djConsoleViewModel;
  bool ownsDjConsoleVm = false;
  DjConsoleViewModel? get testDjConsoleViewModel => _djConsoleViewModel;
  DjConsoleViewModel? get djConsoleViewModelOrNull => _djConsoleViewModel;

  MediaVaultViewModel? _mediaVaultViewModel;
  bool ownsMediaVaultVm = false;
  MediaVaultViewModel? get testMediaVaultViewModel => _mediaVaultViewModel;
  MediaVaultViewModel? get mediaVaultViewModelOrNull => _mediaVaultViewModel;

  late int currentIndex;

  ModularRackViewModel get modularRackViewModel {
    if (_modularRackViewModel != null) return _modularRackViewModel!;
    if (widgetModularRackViewModel != null) {
      _modularRackViewModel = widgetModularRackViewModel;
    } else {
      final ctx = getContext();
      ModularRackViewModel? provided;
      try {
        provided = ctx.read<ModularRackViewModel>();
      } on ProviderNotFoundException {
        provided = null;
      }
      _modularRackViewModel =
          provided ??
          ModularRackViewModel(
            patchbayService: patchbayService,
            logger: logger,
            tunerViewModel: boundViewModel,
          );
      if (provided == null) {
        ownsModularRackVm = true;
      }
    }
    return _modularRackViewModel!;
  }

  DjConsoleViewModel get djConsoleViewModel {
    if (_djConsoleViewModel != null) return _djConsoleViewModel!;
    if (widgetDjConsoleViewModel != null) {
      _djConsoleViewModel = widgetDjConsoleViewModel;
    } else {
      final ctx = getContext();
      DjConsoleViewModel? provided;
      try {
        provided = ctx.read<DjConsoleViewModel>();
      } on ProviderNotFoundException {
        provided = null;
      }
      _djConsoleViewModel = provided ?? DjConsoleViewModel(logger: logger);
      if (provided == null) {
        ownsDjConsoleVm = true;
      }
    }
    return _djConsoleViewModel!;
  }

  MediaVaultViewModel get mediaVaultViewModel {
    if (_mediaVaultViewModel != null) return _mediaVaultViewModel!;
    if (widgetMediaVaultViewModel != null) {
      _mediaVaultViewModel = widgetMediaVaultViewModel;
    } else {
      final ctx = getContext();
      MediaVaultViewModel? provided;
      try {
        provided = ctx.read<MediaVaultViewModel>();
      } on ProviderNotFoundException {
        provided = null;
      }
      _mediaVaultViewModel = provided ?? MediaVaultViewModel(logger: logger);
      if (provided == null) {
        ownsMediaVaultVm = true;
      }
    }
    _mediaVaultViewModel!.onDispatchToTool ??= (asset, target) {
      final samples = (asset.pcmSamples != null && asset.pcmSamples!.isNotEmpty)
          ? Float32List.fromList(asset.pcmSamples!)
          : Float32List(4410);
      switch (target) {
        case MediaSynergyTarget.djDeckA:
        case MediaSynergyTarget.djDeckB:
          final deckId = target == MediaSynergyTarget.djDeckA ? 'A' : 'B';
          djConsoleViewModel.loadTrackWithBeatTracking(
            deckId,
            title: asset.title,
            artist: asset.kind.displayName,
            audioSamples: samples,
            sampleRate: asset.sampleRate,
          );
          break;
        case MediaSynergyTarget.djSamplerPad:
          djConsoleViewModel.triggerSamplerPad(DjSamplerPadType.values.first);
          break;
        case MediaSynergyTarget.scoreEditor:
          TunerViewModel? tunerVm = boundViewModel;
          if (tunerVm == null) {
            try {
              tunerVm = getContext().read<TunerViewModel>();
            } catch (_) {}
          }
          if (tunerVm != null && asset.rawBytes != null) {
            unawaited(
              tunerVm.importScoreFromBytes(asset.rawBytes!, asset.fileName),
            );
          }
          break;
        case MediaSynergyTarget.mixerChannel:
          patchbayService?.publishChannelParameters(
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
    return _mediaVaultViewModel!;
  }

  void disposeViewModels() {
    if (ownsModularRackVm && _modularRackViewModel != null) {
      _modularRackViewModel!.dispose();
    }
    if (ownsDjConsoleVm && _djConsoleViewModel != null) {
      _djConsoleViewModel!.dispose();
    }
    if (ownsMediaVaultVm && _mediaVaultViewModel != null) {
      _mediaVaultViewModel!.dispose();
    }
  }

  late final IStudioWorkspaceFileSystem fileSystemService;
  late final IPlatformFileGateway platformFileGateway;
  late final IAudioTranscoderPort audioTranscoder;
  late final VoidCallback onOpenMasterConsoleModal;
  late final VoidCallback onMasterTogglePlayPause;
  late final VoidCallback onMasterStop;
  late final AudioDeviceMatrixEntity Function() getAudioMatrix;
  late final AudioEngineLatencyMetrics Function() getAudioLatencyMetrics;
  late final Widget Function(VoidCallback onTap) buildMasterMeterPill;
  bool isTerminalOpen = false;
  late final TunnerOsKernel terminalKernel;
  static const int maxTerminalHistoryEntries = 500;
  final List<TunnerOsCommandHistoryItem> terminalExternalHistory =
      <TunnerOsCommandHistoryItem>[];

  void addTerminalHistory(TunnerOsCommandHistoryItem item) {
    terminalExternalHistory.add(item);
    if (terminalExternalHistory.length > maxTerminalHistoryEntries) {
      terminalExternalHistory.removeAt(0);
    }
  }

  final GlobalKey<StudioDesktopAppShellState> desktopShellKey =
      GlobalKey<StudioDesktopAppShellState>();
  TunerViewModel? boundViewModel;
  final ListQueue<double> capturedFrequenciesRing = ListQueue<double>(
    vocalRingCapacity,
  );
  final ListQueue<double> capturedAmplitudesRing = ListQueue<double>(
    vocalRingCapacity,
  );
  double latestObservedRms = 0.0;
  bool pendingRmsSampleUpdate = false;
  late Map<Type, Action<Intent>> globalActions;

  MainShellContext({
    required this.getContext,
    required this.isMounted,
    required this.updateState,
    this.logger = const NoOpStudioLogger(),
    this.widgetModularRackViewModel,
    this.widgetDjConsoleViewModel,
    this.widgetMediaVaultViewModel,
    this.patchbayService,
  });

  BuildContext get context => getContext();
  bool get mounted => isMounted();
}
