import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../domain/dj_hardware_catalog.dart';
import '../domain/dj_action.dart';
import '../domain/dj_hardware_skin_entity.dart';
import '../domain/dj_keymap_profile_entity.dart';
import '../domain/dj_skin_zone_entity.dart';
import 'dj_cached_custom_paint.dart';
import 'dj_hardware_console_painter.dart';

/// Interactive vector overlay rendering real hardware DJ consoles and capturing keyboard/touch inputs.
class DjVisualMappingOverlay extends StatefulWidget {
  final DjHardwareSkinEntity skin;
  final DjSkinZoneEntity? selectedZone;
  final bool isLearnModeActive;
  final String? lastCapturedInput;
  final ValueChanged<DjSkinZoneEntity>? onZoneSelected;
  final ValueChanged<DjAction>? onActionTriggered;
  final VoidCallback? onToggleLearnMode;
  final double jogRotationA;
  final double jogRotationB;
  final DjKeymapProfileEntity? keymapProfile;
  final bool showKeyBadges;
  final ValueChanged<bool>? onToggleShowKeyBadges;
  final ValueChanged<String>? onSkinSelected;
  final VoidCallback? onOpenKeymapVisualizer;
  final double Function(DjSkinZoneEntity zone)? getControlValue;
  final void Function(DjSkinZoneEntity zone, double delta)? onContinuousControl;
  final StudioDropTargetDescriptor? deckADropDescriptor;
  final StudioDropTargetDescriptor? deckBDropDescriptor;
  final StudioDropHandler? onDeckADrop;
  final StudioDropHandler? onDeckBDrop;

  const DjVisualMappingOverlay({
    super.key,
    required this.skin,
    this.selectedZone,
    this.isLearnModeActive = false,
    this.lastCapturedInput,
    this.onZoneSelected,
    this.onActionTriggered,
    this.onToggleLearnMode,
    this.jogRotationA = 0.0,
    this.jogRotationB = 0.0,
    this.keymapProfile,
    this.showKeyBadges = true,
    this.onToggleShowKeyBadges,
    this.onSkinSelected,
    this.onOpenKeymapVisualizer,
    this.getControlValue,
    this.onContinuousControl,
    this.deckADropDescriptor,
    this.deckBDropDescriptor,
    this.onDeckADrop,
    this.onDeckBDrop,
  });

  @override
  State<DjVisualMappingOverlay> createState() => _DjVisualMappingOverlayState();
}

class _DjVisualMappingOverlayState extends State<DjVisualMappingOverlay> {
  late bool _showBadges;
  DjSkinZoneEntity? _activeDragZone;
  Offset? _lastPanPosition;

  @override
  void initState() {
    super.initState();
    _showBadges = widget.showKeyBadges;
  }

  @override
  void didUpdateWidget(covariant DjVisualMappingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showKeyBadges != widget.showKeyBadges) {
      _showBadges = widget.showKeyBadges;
    }
  }

  Map<String, double> _controlValueSnapshot() {
    final getValue = widget.getControlValue;
    if (getValue == null) return const {};
    return Map.unmodifiable({
      for (final zone in widget.skin.zones) zone.id: getValue(zone),
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final allSkins = DjHardwareCatalog.allSkins();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mode & Model Selector Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          decoration: BoxDecoration(
            color: widget.isLearnModeActive
                ? tokens.accentWarning.withValues(alpha: 0.18)
                : tokens.panelBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            border: Border.all(
              color: widget.isLearnModeActive
                  ? tokens.accentWarning
                  : tokens.borderHairline,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              StudioIcon(
                widget.isLearnModeActive
                    ? StudioIconId.uiAutomations
                    : StudioIconId.moduleDjConsole,
                color: widget.isLearnModeActive
                    ? tokens.accentWarning
                    : tokens.accentPrimary,
                size: 20,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8.0),

              // Console Model Dropdown Switcher
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: widget.skin.id,
                  dropdownColor: tokens.elevatedSurface,
                  icon: StudioIcon(
                    StudioIconId.uiAddRemove,
                    color: tokens.accentPrimary,
                    size: 14,
                    tintCustomAsset: true,
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  items: allSkins.map((s) {
                    return DropdownMenuItem<String>(
                      value: s.id,
                      child: Text(s.name),
                    );
                  }).toList(),
                  onChanged: (newId) {
                    if (newId != null) {
                      widget.onSkinSelected?.call(newId);
                    }
                  },
                ),
              ),

              const SizedBox(width: 12.0),
              Expanded(
                child: Text(
                  widget.isLearnModeActive
                      ? (widget.selectedZone != null
                            ? 'ASIGNANDO [${widget.selectedZone!.label}]: Presiona cualquier tecla...'
                            : 'MODO MAPEO: Haz clic en un botón o perilla para asignarle una tecla')
                      : 'Acabado Industrial Fiel | 60 FPS Vector Canvas',
                  style: TextStyle(
                    color: widget.isLearnModeActive
                        ? tokens.accentWarning
                        : tokens.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Last Captured Input Pill
              if (widget.lastCapturedInput != null &&
                  widget.isLearnModeActive) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 4.0,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.borderSubtle,
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    widget.lastCapturedInput!,
                    style: TextStyle(
                      color: tokens.accentSuccess,
                      fontSize: 11.0,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 8.0),
              ],

              // Toggle Key Badges Switch
              IconButton(
                tooltip: _showBadges
                    ? 'Ocultar Atajos de Teclas'
                    : 'Mostrar Atajos de Teclas',
                icon: StudioIcon(
                  StudioIconId.uiSearch,
                  size: 18,
                  color: _showBadges ? tokens.accentPrimary : tokens.textMuted,
                  tintCustomAsset: true,
                ),
                onPressed: () {
                  setState(() {
                    _showBadges = !_showBadges;
                  });
                  widget.onToggleShowKeyBadges?.call(_showBadges);
                },
              ),
              const SizedBox(width: 4.0),

              // Open QWERTY Keymap Visualizer Button
              if (widget.onOpenKeymapVisualizer != null) ...[
                TextButton.icon(
                  key: const Key('open_qwerty_visualizer_btn'),
                  onPressed: widget.onOpenKeymapVisualizer,
                  icon: StudioIcon(
                    StudioIconId.uiSettings,
                    size: 15,
                    color: tokens.accentPrimary,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    'Teclado QWERTY',
                    style: TextStyle(fontSize: 11, color: tokens.accentPrimary),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    backgroundColor: tokens.elevatedSurface,
                  ),
                ),
                const SizedBox(width: 8.0),
              ],

              // Toggle Learn Mode Button
              TextButton.icon(
                key: const Key('toggle_learn_mode_btn'),
                onPressed: widget.onToggleLearnMode,
                icon: StudioIcon(
                  widget.isLearnModeActive
                      ? StudioIconId.uiLock
                      : StudioIconId.moduleTuner,
                  size: 16,
                  color: widget.isLearnModeActive
                      ? tokens.accentSuccess
                      : tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  widget.isLearnModeActive ? 'Terminar' : 'Modo Mapeo',
                  style: TextStyle(
                    fontSize: 12,
                    color: widget.isLearnModeActive
                        ? tokens.accentSuccess
                        : tokens.textSecondary,
                  ),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  backgroundColor: tokens.elevatedSurface,
                ),
              ),
            ],
          ),
        ),

        // Responsive Console Canvas
        AspectRatio(
          aspectRatio: widget.skin.aspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final interactiveCanvas = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final localPos = details.localPosition;
                  final nx = localPos.dx / constraints.maxWidth;
                  final ny = localPos.dy / constraints.maxHeight;

                  final hitZone = widget.skin.findZoneAt(nx, ny);
                  if (hitZone != null) {
                    if (widget.isLearnModeActive) {
                      widget.onZoneSelected?.call(hitZone);
                    } else {
                      widget.onActionTriggered?.call(hitZone.action);
                    }
                  }
                },
                onPanStart: (details) {
                  final localPos = details.localPosition;
                  final nx = localPos.dx / constraints.maxWidth;
                  final ny = localPos.dy / constraints.maxHeight;

                  final hitZone = widget.skin.findZoneAt(nx, ny);
                  if (hitZone != null) {
                    if (widget.isLearnModeActive) {
                      widget.onZoneSelected?.call(hitZone);
                    } else {
                      _activeDragZone = hitZone;
                      _lastPanPosition = localPos;
                      if (hitZone.controlType == DjControlType.button ||
                          hitZone.controlType == DjControlType.pad) {
                        widget.onActionTriggered?.call(hitZone.action);
                      }
                    }
                  }
                },
                onPanUpdate: (details) {
                  final hitZone = _activeDragZone;
                  if (hitZone != null && !widget.isLearnModeActive) {
                    if (hitZone.controlType == DjControlType.button ||
                        hitZone.controlType == DjControlType.pad) {
                      return;
                    }
                    final lastPos = _lastPanPosition ?? details.localPosition;
                    final deltaPos = details.localPosition - lastPos;
                    _lastPanPosition = details.localPosition;

                    double delta = 0.0;
                    if (hitZone.controlType == DjControlType.fader) {
                      final isHorizontal =
                          hitZone.normalizedWidth > hitZone.normalizedHeight;
                      delta = isHorizontal
                          ? (deltaPos.dx /
                                (constraints.maxWidth *
                                    hitZone.normalizedWidth))
                          : (deltaPos.dy /
                                (constraints.maxHeight *
                                    hitZone.normalizedHeight));
                    } else if (hitZone.controlType == DjControlType.knob) {
                      delta =
                          deltaPos.dy /
                          (constraints.maxHeight * hitZone.normalizedHeight);
                    } else if (hitZone.controlType == DjControlType.jogWheel) {
                      delta =
                          deltaPos.dx /
                          (constraints.maxWidth * hitZone.normalizedWidth);
                    }

                    if (widget.onContinuousControl != null) {
                      widget.onContinuousControl!(hitZone, delta);
                    } else {
                      widget.onActionTriggered?.call(hitZone.action);
                    }
                  }
                },
                onPanEnd: (_) {
                  _activeDragZone = null;
                  _lastPanPosition = null;
                },
                onPanCancel: () {
                  _activeDragZone = null;
                  _lastPanPosition = null;
                },
                child: RepaintBoundary(
                  child: DjCachedCustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painterBuilder: (textLayoutCache) =>
                        DjHardwareConsolePainter(
                          skin: widget.skin,
                          selectedZone: widget.selectedZone,
                          isLearnModeActive: widget.isLearnModeActive,
                          jogRotationA: widget.jogRotationA,
                          jogRotationB: widget.jogRotationB,
                          keymapProfile: widget.keymapProfile,
                          showKeyBadges: _showBadges,
                          controlValues: _controlValueSnapshot(),
                          textLayoutCache: textLayoutCache,
                        ),
                  ),
                ),
              );

              final hasDeckDrops =
                  (widget.deckADropDescriptor != null &&
                      widget.onDeckADrop != null) ||
                  (widget.deckBDropDescriptor != null &&
                      widget.onDeckBDrop != null);
              if (!hasDeckDrops) {
                return interactiveCanvas;
              }

              return Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  interactiveCanvas,
                  Positioned.fill(
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child:
                              widget.deckADropDescriptor != null &&
                                  widget.onDeckADrop != null
                              ? StudioDropZoneOverlay(
                                  key: const Key('dj_deck_a_drop_zone'),
                                  descriptor: widget.deckADropDescriptor!,
                                  onDrop: widget.onDeckADrop!,
                                  child: const SizedBox.expand(),
                                )
                              : const SizedBox.expand(),
                        ),
                        Expanded(
                          child:
                              widget.deckBDropDescriptor != null &&
                                  widget.onDeckBDrop != null
                              ? StudioDropZoneOverlay(
                                  key: const Key('dj_deck_b_drop_zone'),
                                  descriptor: widget.deckBDropDescriptor!,
                                  onDrop: widget.onDeckBDrop!,
                                  child: const SizedBox.expand(),
                                )
                              : const SizedBox.expand(),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
