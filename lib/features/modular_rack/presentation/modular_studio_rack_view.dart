import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../instrument/presentation/visual_interface_profile_ui_ext.dart';
import '../../../../core/design_system/studio_theme_provider.dart';
import 'modular_rack_viewmodel.dart';
import '../domain/rack_module_entity.dart';
import 'multitask_master_console_widget.dart';
import 'rack_unit_card.dart';
import 'studio_smart_controls_macro_bar.dart';

/// Vista principal del Rack de Estudio Modular y Consola Multitarea.
/// Permite arrastrar, reorganizar, conectar y emular instrumentos libremente.
class ModularStudioRackView extends StatefulWidget {
  final ModularRackViewModel? viewModel;

  const ModularStudioRackView({super.key, this.viewModel});

  @override
  State<ModularStudioRackView> createState() => _ModularStudioRackViewState();
}

class _ModularStudioRackViewState extends State<ModularStudioRackView> {
  bool _isSmartControlsVisible = true;

  void _toggleSmartControls() {
    setState(() {
      _isSmartControlsVisible = !_isSmartControlsVisible;
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = _ModularStudioRackBody(
      isSmartControlsVisible: _isSmartControlsVisible,
      onToggleSmartControls: _toggleSmartControls,
    );

    if (widget.viewModel != null) {
      return ChangeNotifierProvider<ModularRackViewModel>.value(
        value: widget.viewModel!,
        child: body,
      );
    }
    return ChangeNotifierProvider<ModularRackViewModel>(
      create: (ctx) {
        return ModularRackViewModel(
          audioEngine: _tryRead<IStudioAudioEngine>(ctx),
          audioInputEngine: _tryRead<IStudioAudioInputEngine>(ctx),
          fileGateway: _tryRead<IPlatformFileGateway>(ctx),
          patchbayService: _tryRead<IStudioPatchbayRoutingService>(ctx),
          logger: _tryRead<IStudioLogger>(ctx),
        );
      },
      child: body,
    );
  }

  T? _tryRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _ModularStudioRackBody extends StatelessWidget {
  final bool isSmartControlsVisible;
  final VoidCallback onToggleSmartControls;

  const _ModularStudioRackBody({
    required this.isSmartControlsVisible,
    required this.onToggleSmartControls,
  });

  void _showAddModuleSheet(
    BuildContext context,
    ModularRackViewModel viewModel,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: tokens.panelBackground,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
        builder: (ctx) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.borderHairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'BIBLIOTECA DE MÓDULOS DE ESTUDIO',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Toca cualquier herramienta para montarla de inmediato en tu rack de trabajo.',
                  style: TextStyle(color: tokens.textMuted, fontSize: 11),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.builder(
                    itemCount: RackModuleType.values.length,
                    itemBuilder: (context, index) {
                      final type = RackModuleType.values[index];
                      final isAlreadyActive = viewModel.activeModules.any(
                        (m) => m.moduleType == type,
                      );

                      return ListTile(
                        leading: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.elevatedSurface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSmall,
                            ),
                            border: Border.all(
                              color: tokens.borderHairline,
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            type.icon,
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              color: tokens.accentPrimary,
                            ),
                          ),
                        ),
                        title: Text(
                          type.displayName,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: isAlreadyActive
                            ? Text(
                                'Ya montado en el rack. Puedes crear otra instancia.',
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: 10,
                                ),
                              )
                            : null,
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isAlreadyActive
                                ? tokens.elevatedSurface
                                : tokens.accentPrimary,
                            foregroundColor: isAlreadyActive
                                ? tokens.accentPrimary
                                : Colors.black,
                            side: isAlreadyActive
                                ? BorderSide(
                                    color: tokens.accentPrimary.withValues(
                                      alpha: 0.5,
                                    ),
                                  )
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () {
                            viewModel.addModule(type);
                            Navigator.pop(context);
                          },
                          child: Text(
                            isAlreadyActive ? '+ NUEVA INSTANCIA' : '+ AGREGAR',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        onTap: () {
                          viewModel.addModule(type);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<StudioDropExecutionResult> _handleRackDrop(
    ModularRackViewModel viewModel,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final rawTargetIndex = payload.metadata['targetIndex'];
    final targetIndex = rawTargetIndex is int
        ? rawTargetIndex
        : viewModel.activeModules.length;

    if (payload.kind == StudioDragPayloadKind.rackTool) {
      final type = ModularRackViewModel.resolveModuleType(
        payload.toolId ?? payload.metadata['moduleType'] as String?,
      );
      final inserted = viewModel.insertModuleAt(
        type,
        targetIndex,
        customTitle: payload.title,
        autoConnectPatchbay: true,
      );
      return StudioDropExecutionResult.ok(
        'Módulo "${inserted.title}" insertado en posición ${inserted.orderIndex}',
      );
    }

    if (payload.kind == StudioDragPayloadKind.audioFile ||
        payload.kind == StudioDragPayloadKind.mediaClip) {
      final inserted = viewModel.insertModuleAt(
        RackModuleType.practiceRecorder,
        targetIndex,
        customTitle: payload.title,
        autoConnectPatchbay: true,
      );
      return StudioDropExecutionResult.ok(
        'Módulo de audio "${inserted.title}" insertado en Rack Modular',
      );
    }

    return StudioDropExecutionResult.failure(
      'Tipo de payload no soportado en Rack Modular: ${payload.kind.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<ModularRackViewModel>();
    final primaryColor = context.select<ModularRackViewModel, Color>(
      (vm) => vm.activeInstrument.visualProfile.primaryAccentColor,
    );
    final modules = context
        .select<ModularRackViewModel, List<RackModuleEntity>>(
          (vm) => vm.activeModules,
        );
    final tokens = StudioThemeScope.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.canvasBackground,
      body: SafeArea(
        child: Column(
          children: [
            // Consola Multitarea de Control Maestro en la cabecera
            MultitaskMasterConsoleWidget(viewModel: viewModel),

            // Barra de cabecera con interruptor de Smart Controls
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: tokens.panelHeaderBackground,
                border: Border(
                  bottom: BorderSide(
                    color: tokens.borderHairline,
                    width: tokens.borderWidth,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    'RACK DE UNIDADES (${modules.length})',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    key: const Key('btn_toggle_smart_controls_bar'),
                    onTap: onToggleSmartControls,
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSmartControlsVisible
                            ? tokens.accentPrimary.withValues(alpha: 0.16)
                            : tokens.elevatedSurface,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: isSmartControlsVisible
                              ? tokens.accentPrimary
                              : tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.tune,
                            size: 12,
                            color: isSmartControlsVisible
                                ? tokens.accentPrimary
                                : tokens.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'SMART CONTROLS',
                            style: TextStyle(
                              color: isSmartControlsVisible
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Barra de Macro-Perillas Smart Controls (Apple Logic Pro style)
            if (isSmartControlsVisible) const StudioSmartControlsMacroBar(),

            // Lienzo de Módulos Reordenables (Drag & Drop Studio Rack)
            Expanded(
              child: StudioDropZoneOverlay(
                descriptor: StudioDropTargetDescriptor(
                  targetId: 'modular_rack',
                  zone: StudioDropTargetZone.modularRack,
                  label: 'Rack Modular',
                  acceptedKinds: const <StudioDragPayloadKind>{
                    StudioDragPayloadKind.rackTool,
                    StudioDragPayloadKind.audioFile,
                    StudioDragPayloadKind.mediaClip,
                  },
                ),
                onDrop: (payload, action, modifier) =>
                    _handleRackDrop(viewModel, payload, action, modifier),
                child: modules.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.dashboard_customize_outlined,
                              color: tokens.textMuted,
                              size: 54,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Tu rack de estudio está vacío',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Agrega módulos desde la bandeja inferior o carga un preset.',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('EXPLORAR HERRAMIENTAS'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () =>
                                  _showAddModuleSheet(context, viewModel),
                            ),
                          ],
                        ),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.only(top: 8, bottom: 80),
                        itemCount: modules.length,
                        onReorder: viewModel.reorderModules,
                        itemBuilder: (context, index) {
                          final mod = modules[index];
                          return RackUnitCard(
                            key: ValueKey(mod.moduleId),
                            module: mod,
                            viewModel: viewModel,
                            index: index,
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
      // Botón flotante para desplegar la bandeja de módulos
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add, size: 20),
        label: const Text(
          'AGREGAR MÓDULO',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 11,
            letterSpacing: 1.0,
          ),
        ),
        onPressed: () => _showAddModuleSheet(context, viewModel),
      ),
    );
  }
}
