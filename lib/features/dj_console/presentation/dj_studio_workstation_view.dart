import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/channels/domain/studio_patchbay_routing_service.dart';
import '../../../core/channels/presentation/studio_channel_patchbay_bar_widget.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'dj_console_view_model.dart';
import 'dj_deck_patchbay_bridge.dart';
import 'widgets/dj_workstation_central_hud.dart';
import 'widgets/dj_workstation_controller.dart';
import 'widgets/dj_workstation_master_header.dart';

/// Espacio de Trabajo Nativo de la Consola DJ Pro (DjStudioWorkstationView).
/// Vista de pantalla completa para mezcla profesional, compatible con resolución de escritorio.
class DjStudioWorkstationView extends StatefulWidget {
  final DjConsoleViewModel? viewModel;
  final IStudioPatchbayRoutingService? patchbayService;
  final String initialViewMode;
  final VoidCallback? onClose;

  const DjStudioWorkstationView({
    super.key,
    this.viewModel,
    this.patchbayService,
    this.initialViewMode = 'modular',
    this.onClose,
  });

  @override
  State<DjStudioWorkstationView> createState() =>
      _DjStudioWorkstationViewState();
}

class _DjStudioWorkstationViewState extends State<DjStudioWorkstationView> {
  late final DjConsoleViewModel _viewModel;
  late final DjWorkstationController _ctrl;
  bool _internalVm = false;
  bool? _uiTelemetryVisible;

  @override
  void initState() {
    super.initState();
    final providedVm = widget.viewModel ?? _tryRead<DjConsoleViewModel>();
    if (providedVm != null) {
      _viewModel = providedVm;
    } else {
      _viewModel = DjConsoleViewModel();
      _internalVm = true;
    }

    final patchbayBridge = DjDeckPatchbayBridge(
      viewModel: _viewModel,
      routingService:
          widget.patchbayService ?? _tryRead<IStudioPatchbayRoutingService>(),
      scopePrefix: DjDeckPatchbayBridge.nextScopePrefix('dj_workstation'),
      includeMasterOut: true,
    );

    _ctrl = DjWorkstationController(
      viewModel: _viewModel,
      initialViewMode: widget.initialViewMode,
      onClose: widget.onClose,
      updateState: _updateState,
      patchbayBridge: patchbayBridge,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ctrl.focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    if (_uiTelemetryVisible == true) {
      _viewModel.setUiTelemetryVisible(false);
    }
    _ctrl.patchbayBridge.dispose();
    _ctrl.ownedMediaVaultVm?.dispose();
    _ctrl.focusNode.dispose();
    if (_internalVm) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_uiTelemetryVisible != visible) {
      _uiTelemetryVisible = visible;
      _viewModel.setUiTelemetryVisible(visible);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final masterHeader = DjWorkstationMasterHeader(_ctrl);
    final hud = DjWorkstationCentralHud(_ctrl);

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final vm = _viewModel;

        return Focus(
          focusNode: _ctrl.focusNode,
          autofocus: true,
          onKeyEvent: (node, event) {
            if (vm.handleKeyEvent(event)) {
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (_) {
              if (!_ctrl.focusNode.hasFocus) {
                _ctrl.focusNode.requestFocus();
              }
            },
            child: StudioDropZoneOverlay(
              key: const Key('dj_console_blueprint_drop_zone'),
              descriptor: _ctrl.dropHandler.blueprintDescriptor(),
              onDrop: (payload, action, modifier) => _ctrl.dropHandler
                  .handleBlueprintDrop(context, payload, action, modifier),
              child: Scaffold(
                backgroundColor: tokens.canvasBackground,
                body: SafeArea(
                  child: Column(
                    children: [
                      masterHeader.buildMasterHeader(context, vm, tokens),
                      hud.buildShortcutsHud(context, tokens, vm),
                      StudioChannelPatchbayBarWidget(
                        routingService: _ctrl.patchbayBridge.routingService,
                        onChannelDrop: (channel, payload, action, modifier) =>
                            _ctrl.dropHandler.handlePatchbayBusDrop(
                              context,
                              channel,
                              payload,
                              action,
                              modifier,
                            ),
                      ),
                      Expanded(
                        child: hud.buildCentralContent(context, vm, tokens),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  T? _tryRead<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  void _updateState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }
}
