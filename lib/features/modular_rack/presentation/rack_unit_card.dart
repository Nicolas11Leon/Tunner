import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/design_system/atoms/studio_text_controller_scope.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/rack_module_entity.dart';
import '../domain/port_id.dart';
import 'modular_rack_viewmodel.dart';
import 'studio_patchbay_modal.dart';
import '../../instrument/presentation/visual_interface_profile_ui_ext.dart';
import '../../instrument/presentation/instrument_emulation_surface_widget.dart';
import '../../navigation/presentation/contextual_help_sheet.dart';
import '../../tuner/presentation/acoustic_telemetry_bus.dart';
import '../../tuner_viewmodel.dart';
import '../../metronome/presentation/tap_tempo_modal.dart';
import '../../vocal_autotune/presentation/vocal_autotune_modal.dart';
import '../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../drone/presentation/harmonic_drone_modal.dart';
import '../../drone/domain/harmonic_drone_config.dart';
import '../../acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import '../../chord_analyzer/presentation/chord_analyzer_modal.dart';
import '../../guided_lessons/presentation/guided_lessons_modal.dart';
import '../../ear_training/presentation/blind_ear_trainer_modal.dart';
import '../../score_editor/presentation/score_editor_modal.dart';
import '../../practice_recorder/presentation/practice_recording_player_modal.dart';
import '../../song_library/presentation/studio_assets_modals.dart';
import '../../dj_console/presentation/dj_console_modal.dart';
import '../../dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import '../../tuner/presentation/stem_mixer_modal.dart';

part 'rack_unit_card_live_panels.dart';
part 'rack_unit_card_score_tools.dart';

/// Tarjeta contenedora de una unidad de módulo montada en el Rack de Estudio.
/// Soporta reordenamiento por arrastre, colapso compacto, apagado y puertos In/Out.
class RackUnitCard extends StatelessWidget {
  final RackModuleEntity module;
  final ModularRackViewModel viewModel;
  final int index;
  final IStudioLogger logger;

  const RackUnitCard({
    super.key,
    required this.module,
    required this.viewModel,
    required this.index,
    this.logger = const NoOpStudioLogger(),
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final instrument = viewModel.activeInstrument;
    final primaryColor = instrument.visualProfile.primaryAccentColor;
    final isExpanded = module.viewMode == ModuleViewMode.expanded;
    final isPowered = module.isPoweredOn;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPowered
              ? primaryColor.withValues(alpha: 0.4)
              : Colors.white12,
          width: isPowered ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Barra de cabecera del módulo (Chassis Rack Bar)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.panelHeaderBackground,
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(14),
                bottom: isExpanded ? Radius.zero : const Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                // Manija de arrastre (Drag Handle)
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: StudioIcon(
                      StudioIconId.uiWorkspaceLayout,
                      color: tokens.textMuted,
                      size: 16,
                      tintCustomAsset: true,
                    ),
                  ),
                ),

                // Insignia técnica del módulo (Studio Code)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: primaryColor.withValues(alpha: 0.35),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    module.moduleType.icon,
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Título del módulo interactivo (Tap para renombrar)
                Expanded(
                  child: InkWell(
                    onTap: () => _showRenameDialog(context),
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            module.title.toUpperCase(),
                            style: TextStyle(
                              color: isPowered ? Colors.white : Colors.white38,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        StudioIcon(
                          StudioIconId.moduleScoreEditor,
                          color: tokens.textMuted,
                          size: 12,
                          tintCustomAsset: true,
                        ),
                      ],
                    ),
                  ),
                ),

                // Botón Exportar Herramienta (.tnt)
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.fileSave,
                    color: tokens.textMuted,
                    size: 16,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Guardar Herramienta como Preset (.tnt)',
                  onPressed: () => _exportToolPreset(context),
                ),

                // Botón Desacoplar Módulo en Ventana Flotante Libre
                IconButton(
                  key: Key('rack_float_module_btn_${module.moduleId}'),
                  icon: StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    color: primaryColor,
                    size: 16,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Desacoplar en Ventana Flotante Movible',
                  onPressed: () => _showFloatingModuleWindow(context),
                ),

                // Insignia de ayuda contextual (?)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 6),
                  child: ContextualHelpBadge(
                    toolId: module.moduleType.code,
                    palette: TunnerThemePalette.obsidianStudio,
                    size: 18,
                  ),
                ),

                // Interruptor de encendido (Power LED)
                InkWell(
                  onTap: () => viewModel.toggleModulePower(module.moduleId),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isPowered
                                ? tokens.accentSuccess
                                : Colors.white24,
                            boxShadow: isPowered
                                ? [
                                    BoxShadow(
                                      color: tokens.accentSuccess,
                                      blurRadius: 6,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isPowered ? 'ON' : 'OFF',
                          style: TextStyle(
                            color: isPowered
                                ? tokens.accentSuccess
                                : Colors.white24,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Botón Compactar / Expandir
                IconButton(
                  icon: StudioIcon(
                    isExpanded
                        ? StudioIconId.uiSidebarToggle
                        : StudioIconId.uiAddRemove,
                    color: tokens.textSecondary,
                    size: 16,
                    tintCustomAsset: true,
                  ),
                  tooltip: isExpanded ? 'Modo Compacto' : 'Modo Expandido',
                  onPressed: () => viewModel.toggleViewMode(module.moduleId),
                ),

                // Botón Quitar del Rack
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiCloseConfirm,
                    color: tokens.textMuted,
                    size: 18,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Quitar del Rack',
                  onPressed: () => viewModel.removeModule(module.moduleId),
                ),
              ],
            ),
          ),

          // Fila de Puertos de Entrada y Salida (Signal Badges)
          if (isExpanded)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: Colors.white.withValues(alpha: 0.02),
              child: Row(
                children: [
                  if (module.inputPorts.isNotEmpty) ...[
                    const Text(
                      'IN: ',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    ...module.inputPorts.map(
                      (p) => _buildPortBadge(context, p, isInput: true),
                    ),
                  ],
                  const Spacer(),
                  if (module.outputPorts.isNotEmpty) ...[
                    const Text(
                      'OUT: ',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    ...module.outputPorts.map(
                      (p) => _buildPortBadge(context, p, isInput: false),
                    ),
                  ],
                ],
              ),
            ),

          // Cuerpo expandido interactivo del módulo
          if (isExpanded && isPowered)
            Padding(
              padding: const EdgeInsets.all(12),
              child: _buildModuleContent(context),
            )
          else if (isExpanded && !isPowered)
            Container(
              height: 60,
              alignment: Alignment.center,
              child: const Text(
                'Módulo apagado en standby para ahorrar batería.',
                style: TextStyle(color: Colors.white24, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  void _showFloatingModuleWindow(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    Offset windowOffset = const Offset(80, 70);
    Size windowSize = const Size(520, 360);

    unawaited(
      showDialog<void>(
        context: context,
        barrierColor: Colors.black26,
        builder: (dialogCtx) {
          return StatefulBuilder(
            builder: (ctx, setFloatingState) {
              final screenSize = MediaQuery.of(ctx).size;
              final maxLeft = (screenSize.width - windowSize.width).clamp(
                0.0,
                screenSize.width,
              );
              final maxTop = (screenSize.height - windowSize.height).clamp(
                0.0,
                screenSize.height,
              );
              final left = windowOffset.dx.clamp(0.0, maxLeft);
              final top = windowOffset.dy.clamp(0.0, maxTop);

              return Stack(
                children: [
                  Positioned(
                    left: left,
                    top: top,
                    width: windowSize.width,
                    height: windowSize.height,
                    child: Material(
                      color: tokens.panelBackground,
                      elevation: 18,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: tokens.accentPrimary,
                          width: 1.5,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Barra de título arrastrable
                              GestureDetector(
                                onPanUpdate: (details) {
                                  setFloatingState(() {
                                    windowOffset = Offset(
                                      (left + details.delta.dx).clamp(
                                        0.0,
                                        maxLeft,
                                      ),
                                      (top + details.delta.dy).clamp(
                                        0.0,
                                        maxTop,
                                      ),
                                    );
                                  });
                                },
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  color: tokens.panelHeaderBackground,
                                  child: Row(
                                    children: [
                                      StudioIcon(
                                        StudioIconId.uiWorkspaceLayout,
                                        color: tokens.accentPrimary,
                                        size: 16,
                                        tintCustomAsset: true,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${module.title.toUpperCase()} (VENTANA FLOTANTE)',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.8,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      IconButton(
                                        icon: StudioIcon(
                                          StudioIconId.uiCloseConfirm,
                                          color: tokens.textSecondary,
                                          size: 16,
                                          tintCustomAsset: true,
                                        ),
                                        tooltip: 'Acoplar de nuevo al Rack',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 24,
                                          minHeight: 24,
                                        ),
                                        onPressed: () =>
                                            Navigator.of(dialogCtx).pop(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(14),
                                  child: ListenableBuilder(
                                    listenable: viewModel,
                                    builder: (innerCtx, _) =>
                                        _buildModuleContent(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          // Tirador de redimensionamiento en esquina inferior derecha
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: GestureDetector(
                              onPanUpdate: (details) {
                                setFloatingState(() {
                                  final nextSize = Size(
                                    (windowSize.width + details.delta.dx)
                                        .clamp(320.0, screenSize.width * 0.95)
                                        .toDouble(),
                                    (windowSize.height + details.delta.dy)
                                        .clamp(220.0, screenSize.height * 0.90)
                                        .toDouble(),
                                  );
                                  windowSize = nextSize;
                                  windowOffset = Offset(
                                    windowOffset.dx
                                        .clamp(
                                          0.0,
                                          (screenSize.width - nextSize.width)
                                              .clamp(0.0, screenSize.width),
                                        )
                                        .toDouble(),
                                    windowOffset.dy
                                        .clamp(
                                          0.0,
                                          (screenSize.height - nextSize.height)
                                              .clamp(0.0, screenSize.height),
                                        )
                                        .toDouble(),
                                  );
                                });
                              },
                              child: Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.bottomRight,
                                padding: const EdgeInsets.all(3),
                                child: StudioIcon(
                                  StudioIconId.uiWorkspaceLayout,
                                  size: 14,
                                  color: tokens.accentPrimary,
                                  tintCustomAsset: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (ctx) => StudioTextControllerScope(
          initialText: module.title,
          builder: (ctx, controller) => AlertDialog(
            backgroundColor: tokens.elevatedSurface,
            title: Text(
              'RENOMBRAR HERRAMIENTA',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                labelText: 'Nombre Personalizado',
                labelStyle: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                ),
                enabledBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.white24),
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: tokens.accentPrimary),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'CANCELAR',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentPrimary,
                  foregroundColor: Colors.black,
                ),
                onPressed: () {
                  if (controller.text.trim().isNotEmpty) {
                    viewModel.renameModule(
                      module.moduleId,
                      controller.text.trim(),
                    );
                  }
                  Navigator.pop(ctx);
                },
                child: const Text(
                  'GUARDAR',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportToolPreset(BuildContext context) async {
    final tokens = StudioThemeScope.tokensOf(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await viewModel.exportToolPresetToFile(module.moduleId);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Herramienta "${module.title}" exportada como preset (.tnt)',
          ),
          backgroundColor: tokens.accentSuccess,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al exportar: $e'),
          backgroundColor: tokens.accentDanger,
        ),
      );
    }
  }

  Widget _buildPortBadge(
    BuildContext context,
    PortId port, {
    required bool isInput,
  }) {
    final tokens = StudioThemeScope.tokensOf(context);
    // Verificar si el puerto tiene una conexión activa en el bus
    final hasActiveConn = viewModel.signalBus.activeConnections.any(
      (c) => (isInput ? c.destinationPort == port : c.sourcePort == port),
    );

    final badgeColor = hasActiveConn
        ? tokens.accentSuccess
        : (isInput ? tokens.accentPrimary : tokens.accentSecondary);

    return InkWell(
      onTap: () =>
          StudioPatchbayModal.show(context, viewModel, focusPort: port),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hasActiveConn ? tokens.accentSuccess : Colors.white38,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              port.id,
              style: TextStyle(
                color: badgeColor,
                fontSize: 9,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static TunerViewModel? _staticFallbackViewModel;
  static TunerViewModel get _fallbackViewModel =>
      _staticFallbackViewModel ??= TunerViewModel();

  TunerViewModel _resolveTunerViewModel(BuildContext context) {
    try {
      final vm = Provider.of<TunerViewModel>(context, listen: true);
      return vm;
    } catch (e, st) {
      logger.warning(
        'RackUnitCard',
        'TunerViewModel no montado en contexto; usando fallback: $e',
        error: e,
        stackTrace: st,
      );
      return _fallbackViewModel;
    }
  }
}
