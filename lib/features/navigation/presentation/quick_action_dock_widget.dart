import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/atoms/studio_icon.dart';
import '../../../core/design_system/domain/studio_icon_catalog.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../../core/theme/tunner_theme.dart';
import '../../tuner_viewmodel.dart';

/// Barra flotante ergonómica de control rápido de sesión y transporte.
/// Diseñada para estar permanentemente accesible sobre la barra de navegación
/// reduciendo los toques y aumentando la velocidad de respuesta del músico.
class QuickActionDockWidget extends StatefulWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final VoidCallback onOpenCommandPalette;
  final VoidCallback onOpenShortcutsGuide;
  final VoidCallback onOpenTunerTab;
  final void Function(StudioDragPayload payload)? onPinTool;
  final void Function(StudioDragPayload payload)? onPinnedToolTap;
  final List<StudioDragPayload> initialPinnedTools;
  final StudioDragDropRouter? dragRouter;
  final StudioDragSessionController? dragSessionController;

  const QuickActionDockWidget({
    super.key,
    required this.viewModel,
    required this.palette,
    required this.onOpenCommandPalette,
    required this.onOpenShortcutsGuide,
    required this.onOpenTunerTab,
    this.onPinTool,
    this.onPinnedToolTap,
    this.initialPinnedTools = const <StudioDragPayload>[],
    this.dragRouter,
    this.dragSessionController,
  });

  @override
  State<QuickActionDockWidget> createState() => _QuickActionDockWidgetState();
}

class _QuickActionDockWidgetState extends State<QuickActionDockWidget> {
  static final StudioDropTargetDescriptor _dockDropDescriptor =
      StudioDropTargetDescriptor(
        targetId: 'quick_action_dock',
        zone: StudioDropTargetZone.quickActionDock,
        label: 'Quick Action Dock',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.rackTool,
          StudioDragPayloadKind.dockPanel,
          StudioDragPayloadKind.tuningPreset,
          StudioDragPayloadKind.djBlueprint,
          StudioDragPayloadKind.alexandriaSong,
        },
      );

  bool _isCollapsed = false;
  late final List<StudioDragPayload> _pinnedTools;

  @override
  void initState() {
    super.initState();
    _pinnedTools = List<StudioDragPayload>.from(widget.initialPinnedTools);
  }

  Future<StudioDropExecutionResult> _handleDockDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final pinKey = payload.toolId ?? payload.id;
    final alreadyPinnedIndex = _pinnedTools.indexWhere(
      (item) => (item.toolId ?? item.id) == pinKey,
    );

    if (mounted) {
      setState(() {
        if (alreadyPinnedIndex >= 0) {
          _pinnedTools[alreadyPinnedIndex] = payload;
        } else {
          _pinnedTools.add(payload);
        }
        _isCollapsed = false;
      });
    }

    widget.onPinTool?.call(payload);

    return StudioDropExecutionResult.ok(
      'Fijado en Quick Action Dock: ${payload.title}',
      undoLabel: 'Quitar ${payload.title}',
    );
  }

  void _unpinTool(StudioDragPayload tool) {
    final pinKey = tool.toolId ?? tool.id;
    setState(() {
      _pinnedTools.removeWhere((item) => (item.toolId ?? item.id) == pinKey);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final palette = widget.palette;
        final tokens = StudioThemeScope.tokensOf(context);

        final isMetroActive = vm.isMetronomeActive;
        final isRecording = vm.isAudioRecording;
        final detectedNote = vm.noteName.isNotEmpty ? vm.noteName : null;

        if (_isCollapsed) {
          return Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 16, bottom: 8),
              child: StudioDropZoneOverlay(
                key: const Key('quick_dock_drop_zone'),
                descriptor: _dockDropDescriptor,
                router: widget.dragRouter,
                sessionController: widget.dragSessionController,
                borderRadius: BorderRadius.circular(12),
                onDrop: _handleDockDrop,
                child: FloatingActionButton.small(
                  key: const Key('quick_dock_expand_btn'),
                  backgroundColor: palette.cardBackground,
                  foregroundColor: palette.primaryAccent,
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: palette.primaryAccent.withValues(alpha: 0.3),
                    ),
                  ),
                  onPressed: () => setState(() => _isCollapsed = false),
                  child: const StudioIcon(
                    StudioIconId.uiAutomations,
                    size: 20,
                    tintCustomAsset: true,
                  ),
                ),
              ),
            ),
          );
        }

        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: StudioDropZoneOverlay(
              key: const Key('quick_dock_drop_zone'),
              descriptor: _dockDropDescriptor,
              router: widget.dragRouter,
              sessionController: widget.dragSessionController,
              borderRadius: BorderRadius.circular(20),
              onDrop: _handleDockDrop,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.cardBackground.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: palette.primaryAccent.withValues(alpha: 0.25),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Play / Pause Transporte Maestro
                      _buildDockButton(
                        key: const Key('quick_dock_play_btn'),
                        studioIconId: isMetroActive
                            ? StudioIconId.transportPause
                            : StudioIconId.transportPlay,
                        label: isMetroActive ? 'Pausar' : 'Play',
                        tooltip: 'Play/Pausa — Espacio',
                        color: isMetroActive
                            ? tokens.accentWarning
                            : palette.primaryAccent,
                        isActive: isMetroActive,
                        onTap: () => vm.toggleMetronome(),
                      ),

                      const SizedBox(width: 6),

                      // 2. Grabar Toma Rápida (Quick Rec)
                      _buildDockButton(
                        key: const Key('quick_dock_rec_btn'),
                        studioIconId: StudioIconId.transportRecord,
                        label: isRecording ? 'Grabando' : 'Grabar',
                        tooltip: 'Grabar toma rápida — R',
                        color: isRecording
                            ? tokens.accentDanger
                            : palette.textMutedColor,
                        isActive: isRecording,
                        isPulsing: isRecording,
                        onTap: () {
                          if (isRecording) {
                            unawaited(vm.stopPracticeRecording());
                          } else {
                            unawaited(vm.startPracticeRecording());
                          }
                        },
                      ),

                      const SizedBox(width: 6),

                      // 3. Tap Tempo
                      _buildDockButton(
                        key: const Key('quick_dock_tap_btn'),
                        studioIconId: StudioIconId.moduleMetronome,
                        label: '${vm.bpm.round()} BPM',
                        tooltip: 'Tap Tempo — T / B',
                        color: tokens.accentSuccess,
                        onTap: () => vm.recordTapTempo(),
                      ),

                      const SizedBox(width: 6),

                      // 4. Salto directo al Afinador
                      Tooltip(
                        message: 'Abrir afinador — A',
                        child: InkWell(
                          key: const Key('quick_dock_tuner_shortcut_btn'),
                          onTap: widget.onOpenTunerTab,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: palette.scaffoldBackground,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: palette.staffLinesColor.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                StudioIcon(
                                  StudioIconId.moduleTuner,
                                  color: palette.primaryAccent,
                                  tintCustomAsset: true,
                                  size: 16,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  detectedNote ?? 'Afinador',
                                  style: TextStyle(
                                    color: palette.textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 4b. Accesos rápidos fijados por Drag & Drop
                      for (final pinned in _pinnedTools) ...[
                        const SizedBox(width: 6),
                        _buildPinnedToolChip(
                          pinned: pinned,
                          accentColor: tokens.accentSecondary,
                          textColor: tokens.textPrimary,
                          surfaceColor: tokens.inputSurface,
                          borderColor: tokens.borderHairline,
                        ),
                      ],

                      const SizedBox(width: 6),

                      // 5. Botón Command Palette (Spotlight)
                      IconButton(
                        key: const Key('quick_dock_command_palette_btn'),
                        tooltip: 'Buscador de comandos — Ctrl+K / Cmd+K',
                        icon: StudioIcon(
                          StudioIconId.uiSearch,
                          color: palette.primaryAccent,
                          tintCustomAsset: true,
                          size: 20,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.onOpenCommandPalette,
                      ),

                      // 6. Botón Guía de Atajos
                      IconButton(
                        key: const Key('quick_dock_shortcuts_btn'),
                        tooltip: 'Guía de atajos — Shift+/ o F1',
                        icon: StudioIcon(
                          StudioIconId.uiSettings,
                          color: palette.textMutedColor,
                          size: 20,
                          tintCustomAsset: true,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.onOpenShortcutsGuide,
                      ),

                      // 7. Colapsar
                      IconButton(
                        key: const Key('quick_dock_collapse_btn'),
                        tooltip: 'Minimizar barra',
                        icon: StudioIcon(
                          StudioIconId.uiCloseConfirm,
                          color: palette.textMutedColor.withValues(alpha: 0.6),
                          tintCustomAsset: true,
                          size: 16,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _isCollapsed = true),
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

  Widget _buildPinnedToolChip({
    required StudioDragPayload pinned,
    required Color accentColor,
    required Color textColor,
    required Color surfaceColor,
    required Color borderColor,
  }) {
    final pinKey = pinned.toolId ?? pinned.id;
    return InkWell(
      key: Key('quick_dock_pinned_$pinKey'),
      onTap: () => widget.onPinnedToolTap?.call(pinned),
      onLongPress: () => _unpinTool(pinned),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accentColor.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StudioIcon(
              StudioIconId.moduleRack,
              color: accentColor,
              size: 14,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 5),
            Text(
              pinned.title,
              style: TextStyle(
                color: textColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDockButton({
    required Key key,
    required StudioIconId studioIconId,
    required String label,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
    bool isActive = false,
    bool isPulsing = false,
  }) {
    final palette = widget.palette;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: 0.18)
                : palette.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? color
                  : palette.staffLinesColor.withValues(alpha: 0.15),
            ),
          ),
          child: Row(
            children: [
              StudioIcon(
                studioIconId,
                color: color,
                size: 16,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: isActive ? color : palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
