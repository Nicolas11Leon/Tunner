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
                                  windowSize = Size(
                                    (windowSize.width + details.delta.dx).clamp(
                                      320.0,
                                      screenSize.width * 0.95,
                                    ),
                                    (windowSize.height + details.delta.dy)
                                        .clamp(220.0, screenSize.height * 0.90),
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

  void _exportToolPreset(BuildContext context) async {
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

  Widget _buildModuleContent(BuildContext context) {
    final tunerViewModel = _resolveTunerViewModel(context);
    final tokens = StudioThemeScope.tokensOf(context);
    switch (module.moduleType) {
      case RackModuleType.strobeTuner:
        return _buildStrobeTunerContent(tunerViewModel, tokens);
      case RackModuleType.metronome:
        return _buildMetronomeContent(tunerViewModel, context);
      case RackModuleType.scoreNotation:
        return _buildScoreNotationContent(tunerViewModel, context);
      case RackModuleType.practiceRecorder:
        return _buildRecorderContent(tunerViewModel, context);
      case RackModuleType.vocalAutoTune:
        return _buildAutoTuneContent(tunerViewModel, context);
      case RackModuleType.harmonicDrone:
        return _buildDroneContent(tunerViewModel, context);
      case RackModuleType.spectrogram:
        return _buildSpectrogramContent(tunerViewModel, context);
      case RackModuleType.chordAnalyzer:
        return _buildChordAnalyzerContent(tunerViewModel, context);
      case RackModuleType.guidedLessons:
        return _buildGuidedLessonsContent(tunerViewModel, context);
      case RackModuleType.earTrainer:
        return _buildEarTrainerContent(tunerViewModel, context);
      case RackModuleType.djConsole:
        return _buildLiveDjConsoleRackPanel(context, module, tunerViewModel);
      case RackModuleType.stemMixer:
        return _buildLiveStemMixerRackPanel(context, module, tunerViewModel);
    }
  }

  Widget _buildLiveDjConsoleRackPanel(
    BuildContext context,
    RackModuleEntity mod,
    TunerViewModel tunerVm,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final telemetryText =
        'SYNC TEMPO: ${tunerVm.bpm} BPM • A4: ${tunerVm.referencePitch.toStringAsFixed(1)} Hz';

    return Container(
      key: const Key('rack_unit_dj_console_live_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.moduleDjConsole,
                color: tokens.accentPrimary,
                size: 18,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  telemetryText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${mod.inputPorts.length}IN/${mod.outputPorts.length}OUT',
                style: const TextStyle(color: Colors.white38, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                key: const Key('rack_dj_nudge_minus_btn'),
                label: Text('-2 BPM'),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                backgroundColor: Colors.white12,
                side: const BorderSide(color: Colors.white24),
                onPressed: () => tunerVm.updateBpm(tunerVm.bpm - 2),
              ),
              ActionChip(
                key: const Key('rack_dj_nudge_plus_btn'),
                label: const Text('+2 BPM'),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                backgroundColor: Colors.white12,
                side: const BorderSide(color: Colors.white24),
                onPressed: () => tunerVm.updateBpm(tunerVm.bpm + 2),
              ),
              ElevatedButton.icon(
                key: const Key('rack_dj_open_modal_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentPrimary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const StudioIcon(
                  StudioIconId.uiWorkspaceLayout,
                  size: 14,
                  tintCustomAsset: true,
                ),
                label: const Text(
                  'ABRIR CONSOLA DJ',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  DjConsoleViewModel? providedDjVm;
                  try {
                    providedDjVm = context.read<DjConsoleViewModel>();
                  } on ProviderNotFoundException {
                    providedDjVm = null;
                  }
                  final djVm = providedDjVm ?? DjConsoleViewModel();
                  unawaited(
                    DjConsoleModal.show(
                      context,
                      djVm,
                      tunerVm.currentPalette,
                    ).whenComplete(() {
                      if (providedDjVm == null) djVm.dispose();
                    }),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStemMixerRackPanel(
    BuildContext context,
    RackModuleEntity mod,
    TunerViewModel tunerVm,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final mixer = tunerVm.mixerConsole;
    final tracks = mixer.stems.isNotEmpty
        ? <AudioTrack>[mixer.metronomeTrack, ...mixer.stems]
        : <AudioTrack>[
            mixer.metronomeTrack,
            ...MixerConsoleEntity.defaultSetup().stems,
          ];
    final isMinusOneActive = tunerVm.isMinusOneActive;

    return Container(
      key: const Key('rack_unit_stem_mixer_live_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tracks.map((track) {
              final isMuted = track.isMuted;
              return ActionChip(
                key: Key('rack_stem_mute_${track.id}'),
                avatar: StudioIcon(
                  isMuted
                      ? StudioIconId.audioMicOff
                      : StudioIconId.audioVolumeOn,
                  size: 14,
                  color: isMuted ? tokens.accentDanger : tokens.accentSuccess,
                  tintCustomAsset: true,
                ),
                label: Text(
                  isMuted ? '${track.title} (M)' : track.title,
                  style: TextStyle(
                    color: isMuted ? tokens.accentDanger : Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                backgroundColor: isMuted
                    ? tokens.accentDanger.withValues(alpha: 0.16)
                    : Colors.white12,
                side: BorderSide(
                  color: isMuted ? tokens.accentDanger : Colors.white24,
                ),
                onPressed: () => tunerVm.toggleTrackMute(track.id),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                key: const Key('rack_stem_minus_one_btn'),
                selected: isMinusOneActive,
                label: Text(
                  'Minus-One',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
                labelStyle: TextStyle(
                  color: isMinusOneActive ? Colors.black : Colors.white,
                ),
                selectedColor: tokens.accentSuccess,
                backgroundColor: Colors.white12,
                checkmarkColor: Colors.black,
                side: BorderSide(
                  color: isMinusOneActive
                      ? tokens.accentSuccess
                      : Colors.white24,
                ),
                onSelected: (_) => tunerVm.toggleMinusOneMode(),
              ),
              OutlinedButton.icon(
                key: const Key('rack_stem_open_mixer_modal_btn'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: tokens.accentSecondary),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.moduleSpectrogram,
                  size: 14,
                  color: tokens.accentSecondary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'MEZCLADOR',
                  style: TextStyle(
                    color: tokens.accentSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => StemMixerModal.show(context, tunerVm),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- SUB-VISTAS INTERACTIVAS POR MÓDULO ---

  Widget _buildStrobeTunerContent(
    TunerViewModel tuner,
    StudioDesignTokens tokens,
  ) {
    final instrument = viewModel.activeInstrument;
    final hasPitch = tuner.frequency > 20.0;
    final displayNote = hasPitch
        ? tuner.writtenNoteName
        : (instrument.acousticRange.standardTuningNoteNames.isNotEmpty
              ? instrument.acousticRange.standardTuningNoteNames.first
              : 'A4');
    final cents = tuner.cents;
    final isInTune = hasPitch && cents.abs() <= tuner.centsTolerance;
    final deviationText = hasPitch
        ? '${cents >= 0 ? "+" : ""}${cents.toStringAsFixed(1)} ¢ (${isInTune ? "EN TONO" : (cents > 0 ? "ALTO" : "BAJO")})'
        : 'EN ESPERA DE SEÑAL';
    final deviationColor = hasPitch
        ? (isInTune
              ? tokens.accentSuccess
              : (cents.abs() < 15 ? tokens.accentWarning : tokens.accentDanger))
        : Colors.white38;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Column(
              children: [
                const Text(
                  'NOTA ACTIVA',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 9,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  displayNote,
                  style: TextStyle(
                    color: instrument.visualProfile.primaryAccentColor,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Column(
              children: [
                const Text(
                  'DESVIACIÓN EN CENTS',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 9,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  deviationText,
                  style: TextStyle(
                    color: deviationColor,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  hasPitch
                      ? '${tuner.frequency.toStringAsFixed(1)} Hz'
                      : '${instrument.acousticRange.minFrequencyHz.toStringAsFixed(1)} Hz (Ref Min)',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        InstrumentEmulationSurfaceWidget(
          instrument: instrument,
          onFrequencyTriggered: (freq) {
            if (freq > 20.0) {
              unawaited(
                tuner.audioSynthesizer.playNoteTone(
                  frequency: freq,
                  duration: const Duration(milliseconds: 350),
                  volume: 0.7,
                ),
              );
            }
          },
          onDrumHitTriggered: (padIndex) {
            unawaited(
              tuner.audioSynthesizer.playMetronomeClick(
                isDownbeat: padIndex == 0,
                volume: 0.8,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMetronomeContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final sig = tuner.currentMeasureTimeSignature;
    final isPlaying = tuner.isMetronomePlaying;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'TEMPO: ${tuner.bpm} BPM • ${sig.numerator}/${sig.denominator}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            Row(
              children: [
                ActionChip(
                  label: Text('TAP TEMPO'),
                  labelStyle: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: Colors.white12,
                  onPressed: () => TapTempoModal.show(context, tuner),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: isPlaying ? 'Pausar Metrónomo' : 'Iniciar Metrónomo',
                  icon: StudioIcon(
                    isPlaying
                        ? StudioIconId.transportPause
                        : StudioIconId.transportPlay,
                    color: isPlaying
                        ? tokens.accentDanger
                        : tokens.accentSuccess,
                    size: 24,
                    tintCustomAsset: true,
                  ),
                  onPressed: tuner.toggleMetronome,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: tuner.bpm.clamp(40, 240).toDouble(),
            min: 40,
            max: 240,
            activeColor: tokens.accentSuccess,
            inactiveColor: Colors.white12,
            onChanged: (val) => tuner.updateBpm(val.round()),
          ),
        ),
      ],
    );
  }

  Widget _buildScoreNotationContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final title = tuner.activePackage.title;
    final currentMeasure = tuner.currentMeasureIndex + 1;
    final totalMeasures = tuner.totalMeasures;

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '𝄞',
                style: TextStyle(fontSize: 28, color: tokens.accentWarning),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isNotEmpty ? title : 'Partitura de Estudio',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Compás $currentMeasure de $totalMeasures • Clave de Sol',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Editar en Editor Canónico SMuFL',
                icon: StudioIcon(
                  StudioIconId.moduleScoreEditor,
                  color: tokens.textSecondary,
                  size: 20,
                  tintCustomAsset: true,
                ),
                onPressed: () => ScoreEditorModal.show(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  side: const BorderSide(color: Colors.white24),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.uiAddRemove,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'NUEVA',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
                onPressed: () => StudioAssetsModals.showNewScoreDialog(
                  context: context,
                  viewModel: tuner,
                  onNavigateToTab: (_) {},
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  side: const BorderSide(color: Colors.white24),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.fileOpen,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                label: const Text(
                  'IMPORTAR',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
                onPressed: () => StudioAssetsModals.showImportScoreDialog(
                  context: context,
                  viewModel: tuner,
                  onNavigateToTab: (_) {},
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _buildRecorderContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final isRecording = tuner.isAudioRecording;
    final hasHistory = tuner.recordingHistory.isNotEmpty;
    final lastRecording = hasHistory ? tuner.recordingHistory.last : null;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            StudioIcon(
              isRecording
                  ? StudioIconId.transportRecord
                  : StudioIconId.moduleSpectrogram,
              color: isRecording ? tokens.accentDanger : tokens.accentPrimary,
              size: 28,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRecording
                      ? 'GRABANDO: ${_formatDuration(tuner.recordingDuration)}'
                      : (lastRecording != null
                            ? '${lastRecording.songTitle} (${_formatDuration(lastRecording.duration)})'
                            : 'GRABADOR DE ESTUDIO EN ESPERA'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  isRecording
                      ? '44.1 kHz • 24-bit PCM Flotante'
                      : '${tuner.recordingHistory.length} tomas en sesión',
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: isRecording
                  ? 'Detener Grabación'
                  : 'Iniciar Grabación de Práctica',
              icon: StudioIcon(
                isRecording
                    ? StudioIconId.transportStop
                    : StudioIconId.transportRecord,
                color: tokens.accentDanger,
                size: 24,
                tintCustomAsset: true,
              ),
              onPressed: () {
                if (isRecording) {
                  unawaited(tuner.stopPracticeRecording());
                } else {
                  unawaited(tuner.startPracticeRecording());
                }
              },
            ),
            IconButton(
              tooltip: hasHistory
                  ? 'Abrir Reproductor de Auto-Escucha'
                  : 'Sin grabaciones en sesión',
              icon: StudioIcon(
                StudioIconId.transportPlay,
                color: hasHistory ? tokens.textPrimary : tokens.textMuted,
                size: 24,
                tintCustomAsset: true,
              ),
              onPressed: hasHistory
                  ? () => PracticeRecordingPlayerModal.show(context)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAutoTuneContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final config = tuner.autoTuneConfig;
    final isActive = tuner.isAutoTuneActive;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'VELOCIDAD: ${config.retuneSpeedMs.toStringAsFixed(0)} ms',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            Text(
              'ESCALA: ${config.scaleType.displayName.toUpperCase()}',
              style: TextStyle(
                color: tokens.accentPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: tokens.accentPrimary),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                icon: StudioIcon(
                  StudioIconId.moduleAutotune,
                  size: 14,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'CONFIGURAR AUTOTUNE',
                  style: TextStyle(color: tokens.accentPrimary, fontSize: 11),
                ),
                onPressed: () => VocalAutoTuneModal.show(context, tuner),
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: isActive,
              activeThumbColor: tokens.accentPrimary,
              onChanged: (_) => tuner.toggleAutoTune(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDroneContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final cfg = tuner.droneConfig;
    final rootName = HarmonicDroneConfig.chromaticNoteNames[cfg.rootNoteIndex];
    final isPlaying = tuner.isDronePlaying;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FUNDAMENTAL: $rootName${cfg.octave}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              cfg.includeFifth
                  ? '+ Quinta Justa • Timbre ${cfg.timbre.name}'
                  : 'Tono simple • Timbre ${cfg.timbre.name}',
              style: TextStyle(color: tokens.accentSecondary, fontSize: 10),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: isPlaying ? 'Detener Tono Pedal' : 'Activar Tono Pedal',
              icon: StudioIcon(
                isPlaying
                    ? StudioIconId.transportPause
                    : StudioIconId.transportPlay,
                color: isPlaying ? tokens.accentDanger : tokens.accentSecondary,
                size: 26,
                tintCustomAsset: true,
              ),
              onPressed: () => tuner.toggleDrone(),
            ),
            IconButton(
              tooltip: 'Configuración Avanzada de Dron',
              icon: StudioIcon(
                StudioIconId.uiSettings,
                color: tokens.textSecondary,
                size: 20,
                tintCustomAsset: true,
              ),
              onPressed: () => HarmonicDroneModal.show(context, tuner),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSpectrogramContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return ValueListenableBuilder<AcousticSpectrumTelemetry>(
      valueListenable: tuner.telemetryBus.spectrum,
      builder: (context, spectrum, _) {
        final hasSignal =
            tuner.frequency > 20.0 ||
            spectrum.timbreAnalysis.harmonics.isNotEmpty;
        final hasSpectrumChroma = spectrum.chromaVector.any((e) => e > 0.0);
        final chroma = hasSpectrumChroma
            ? spectrum.chromaVector
            : tuner.activeChromaVector;

        return InkWell(
          onTap: () => HarmonicSpectrogramModal.show(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(12, (i) {
                    final energy = hasSignal && chroma.length > i
                        ? chroma[i]
                        : 0.05;
                    final barHeight = (8.0 + (energy * 42.0)).clamp(6.0, 50.0);
                    return Container(
                      width: 8,
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: hasSignal
                            ? tokens.accentPrimary.withValues(
                                alpha: (0.4 + energy * 0.6).clamp(0.2, 1.0),
                              )
                            : Colors.white12,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Toca para abrir Laboratorio Acústico y Análisis de Armónicos',
                  style: TextStyle(color: Colors.white38, fontSize: 9),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChordAnalyzerContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    return ValueListenableBuilder<AcousticChordTelemetry>(
      valueListenable: tuner.telemetryBus.chord,
      builder: (context, chordTelemetry, _) {
        final isActive = tuner.isChordRecognitionActive;
        final chord = isActive && chordTelemetry.chord.isRecognized
            ? chordTelemetry.chord
            : tuner.recognizedChord;
        final chordName = chord.displayName.isNotEmpty
            ? chord.displayName
            : 'Sin acordes detectados';

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACORDE: $chordName',
                    style: TextStyle(
                      color: tokens.accentWarning,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    isActive
                        ? 'Escuchando polifonía en vivo'
                        : 'Detector en standby',
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: isActive
                      ? 'Pausar Reconocimiento'
                      : 'Activar Reconocimiento',
                  icon: StudioIcon(
                    isActive
                        ? StudioIconId.moduleSpectrogram
                        : StudioIconId.audioMicOff,
                    color: isActive ? tokens.accentWarning : tokens.textMuted,
                    size: 22,
                    tintCustomAsset: true,
                  ),
                  onPressed: tuner.toggleChordRecognition,
                ),
                IconButton(
                  tooltip: 'Abrir Radar y Voicing Polifónico',
                  icon: StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    color: tokens.textSecondary,
                    size: 20,
                    tintCustomAsset: true,
                  ),
                  onPressed: () => ChordAnalyzerModal.show(context, tuner),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildGuidedLessonsContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final hasLesson = tuner.hasActiveGuidedLesson;
    final progress = tuner.activeLessonProgress;
    final lessonTitle = hasLesson && progress != null
        ? progress.lesson.title
        : 'SIN LECCIÓN ACTIVA';
    final accuracy = hasLesson && progress != null
        ? '${(progress.totalAccumulatedAccuracy * 100).toStringAsFixed(0)}%'
        : '--%';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lessonTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'PRECISIÓN ACÚSTICA: $accuracy',
                style: TextStyle(
                  color: tokens.accentSuccess,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: tokens.accentSuccess),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: StudioIcon(
            StudioIconId.modulePedagogy,
            size: 14,
            color: tokens.accentSuccess,
            tintCustomAsset: true,
          ),
          label: Text(
            hasLesson ? 'VER GUÍA' : 'ELEGIR',
            style: TextStyle(
              color: tokens.accentSuccess,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () => GuidedLessonsModal.show(context, tuner),
        ),
      ],
    );
  }

  Widget _buildEarTrainerContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ENTRENAMIENTO A CIEGAS',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Identificación de intervalos auditivos',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tokens.accentSecondary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const StudioIcon(
            StudioIconId.modulePedagogy,
            size: 14,
            tintCustomAsset: true,
          ),
          label: const Text(
            'ENTRENAR',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
          onPressed: () => BlindEarTrainerModal.show(context, tuner),
        ),
      ],
    );
  }
}
