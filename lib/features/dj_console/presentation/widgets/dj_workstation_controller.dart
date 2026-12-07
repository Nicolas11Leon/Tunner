import 'package:flutter/material.dart';
import '../../../media_vault/presentation/media_vault_viewmodel.dart';
import '../dj_console_view_model.dart';
import '../dj_deck_patchbay_bridge.dart';
import 'dj_workstation_drop_handler.dart';

class DjWorkstationController implements IDjWorkstationDropHost {
  @override
  final DjConsoleViewModel viewModel;
  final String initialViewMode;
  final VoidCallback? onClose;
  final void Function(VoidCallback) updateState;
  final FocusNode focusNode = FocusNode();
  @override
  final DjDeckPatchbayBridge patchbayBridge;
  late final DjWorkstationDropHandler dropHandler;
  MediaVaultViewModel? ownedMediaVaultVm;
  String workstationViewMode;
  bool showHudBar = true;

  DjWorkstationController({
    required this.viewModel,
    required this.initialViewMode,
    required this.onClose,
    required this.updateState,
    required this.patchbayBridge,
  }) : workstationViewMode = initialViewMode {
    dropHandler = DjWorkstationDropHandler(this);
  }
}
