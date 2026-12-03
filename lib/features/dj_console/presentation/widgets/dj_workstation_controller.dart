import 'package:flutter/material.dart';
import '../../../media_vault/presentation/media_vault_viewmodel.dart';
import '../dj_console_view_model.dart';
import '../dj_deck_patchbay_bridge.dart';

class DjWorkstationController {
  final DjConsoleViewModel viewModel;
  final String initialViewMode;
  final VoidCallback? onClose;
  final void Function(VoidCallback) updateState;
  final FocusNode focusNode = FocusNode();
  final DjDeckPatchbayBridge patchbayBridge;
  MediaVaultViewModel? ownedMediaVaultVm;
  String workstationViewMode;
  bool showHudBar = true;

  DjWorkstationController({
    required this.viewModel,
    required this.initialViewMode,
    required this.onClose,
    required this.updateState,
    required this.patchbayBridge,
  }) : workstationViewMode = initialViewMode;
}
