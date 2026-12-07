import 'dart:collection';
import 'package:flutter/material.dart';
import '../../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../../core/logging/domain/i_studio_logger.dart';
import '../../../../core/terminal/application/tunner_os_kernel.dart';
import '../../../../core/terminal/domain/tunner_os_command_entity.dart';
import '../../../dj_console/presentation/dj_console_view_model.dart';
import '../../../media_vault/presentation/media_vault_viewmodel.dart';
import '../../../modular_rack/presentation/modular_rack_viewmodel.dart';
import '../../../tuner_viewmodel.dart';

class MainShellContext {
  static const int vocalRingCapacity = 32;

  final BuildContext Function() getContext;
  final bool Function() isMounted;
  final void Function(VoidCallback) updateState;
  final IStudioLogger logger;

  late int currentIndex;
  late final ModularRackViewModel modularRackViewModel;
  late final DjConsoleViewModel djConsoleViewModel;
  late final MediaVaultViewModel mediaVaultViewModel;
  late final IStudioWorkspaceFileSystem fileSystemService;
  late final IPlatformFileGateway platformFileGateway;
  late final IAudioTranscoderPort audioTranscoder;
  late final VoidCallback onOpenMasterConsoleModal;
  late final VoidCallback onMasterTogglePlayPause;
  late final VoidCallback onMasterStop;
  late final AudioDeviceMatrixEntity Function() getAudioMatrix;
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
  });

  BuildContext get context => getContext();
  bool get mounted => isMounted();
}
