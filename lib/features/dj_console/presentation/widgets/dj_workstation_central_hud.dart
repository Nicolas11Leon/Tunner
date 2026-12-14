import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/dj_action.dart';
import '../../../../core/docking/domain/studio_dock_layout_entity.dart';
import '../../../../core/docking/domain/studio_dock_zone.dart';
import '../../../../core/docking/presentation/studio_dockable_panel_entity.dart';
import '../../../../core/docking/presentation/studio_workspace_docking_container.dart';
import '../dj_console_view_model.dart';
import '../dj_cached_custom_paint.dart';
import '../dj_interactive_keymap_visualizer_modal.dart';
import '../dj_parallel_waveform_painter.dart';
import '../dj_visual_mapping_overlay.dart';
import 'dj_workstation_controller.dart';
import 'dj_workstation_deck_panel.dart';
import 'dj_workstation_master_header.dart';
import 'dj_workstation_mixer_stems.dart';

class DjWorkstationCentralHud {
  final DjWorkstationController ctrl;
  final DjWorkstationMasterHeader masterHeader;
  final DjWorkstationDeckPanel deckPanel;
  final DjWorkstationMixerStems mixerStems;

  DjWorkstationCentralHud(this.ctrl)
    : masterHeader = DjWorkstationMasterHeader(ctrl),
      deckPanel = DjWorkstationDeckPanel(ctrl),
      mixerStems = DjWorkstationMixerStems(ctrl);

  Widget buildCentralContent(
    BuildContext context,
    DjConsoleViewModel vm,
    StudioDesignTokens tokens,
  ) {
    if (ctrl.workstationViewMode == 'docking') {
      // Modo Multi-Panel Docking: Arrastre libre a paneles divididos (Left, Center, Right, Bottom)
      final dockablePanels = [
        StudioDockablePanelEntity(
          id: 'panel_hardware_console',
          title: 'Consola Hardware Emulada (${vm.activeSkin.name})',
          icon: Icons.album,
          currentZone: StudioDockZone.center,
          builder: (ctx) => SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: DjVisualMappingOverlay(
              skin: vm.activeSkin,
              selectedZone: vm.selectedZoneForMapping,
              isLearnModeActive: vm.isLearnModeActive,
              lastCapturedInput: vm.lastCapturedInputToken,
              jogRotationA: vm.rotationAngleA,
              jogRotationB: vm.rotationAngleB,
              keymapProfile: vm.keymapProfile,
              showKeyBadges: vm.showKeyBadges,
              onSkinSelected: (skinId) => vm.selectSkin(skinId),
              onZoneSelected: (zone) => vm.selectZoneForMapping(zone),
              onActionTriggered: (action) => vm.executeAction(action),
              onToggleLearnMode: () => vm.toggleLearnMode(),
              getControlValue: (zone) => vm.getControlValue(zone),
              onContinuousControl: (zone, delta) =>
                  vm.updateContinuousControl(zone, delta),
              deckADropDescriptor: ctrl.dropHandler.deckDescriptor('A'),
              deckBDropDescriptor: ctrl.dropHandler.deckDescriptor('B'),
              onDeckADrop: (payload, action, modifier) => ctrl.dropHandler
                  .handleDeckDrop(ctx, 'A', payload, action, modifier),
              onDeckBDrop: (payload, action, modifier) => ctrl.dropHandler
                  .handleDeckDrop(ctx, 'B', payload, action, modifier),
              onOpenKeymapVisualizer: () =>
                  DjInteractiveKeymapVisualizerModal.show(
                    ctx,
                    vm,
                    TunnerThemePalette.obsidianStudio,
                  ),
            ),
          ),
        ),
        StudioDockablePanelEntity(
          id: 'panel_waveforms',
          title: 'Formas de Onda RGB y Espectro',
          icon: Icons.graphic_eq,
          currentZone: StudioDockZone.center,
          builder: (ctx) => Container(
            height: 90,
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.inputSurface,
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              border: Border.all(
                color: tokens.borderHairline,
                width: tokens.borderWidth,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              child: RepaintBoundary(
                child: ValueListenableBuilder(
                  valueListenable: vm.telemetryNotifier,
                  builder: (_, _, _) => DjCachedCustomPaint(
                    painterBuilder: (textLayoutCache) =>
                        DjParallelWaveformPainter(
                          deckA: vm.deckA,
                          deckB: vm.deckB,
                          waveformA: vm.waveformA,
                          waveformB: vm.waveformB,
                          textLayoutCache: textLayoutCache,
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
        StudioDockablePanelEntity(
          id: 'panel_club_mixer',
          title: 'Mezclador Dual de Grado Club',
          icon: Icons.tune,
          currentZone: StudioDockZone.right,
          builder: (ctx) => SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: mixerStems.buildClubMixerCenter(ctx, vm, tokens),
          ),
        ),
        StudioDockablePanelEntity(
          id: 'panel_stems_sampler',
          title: 'Aislamiento 4-Stems y Sampler Pads',
          icon: Icons.grid_view,
          currentZone: StudioDockZone.bottom,
          builder: (ctx) => SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: mixerStems.buildPerformanceStemsAndSampler(ctx, vm, tokens),
          ),
        ),
      ];

      return StudioWorkspaceDockingContainer(
        panels: dockablePanels,
        initialLayout: const StudioDockLayoutEntity(
          zonePanelIds: {
            StudioDockZone.center: [
              'panel_hardware_console',
              'panel_waveforms',
            ],
            StudioDockZone.right: ['panel_club_mixer'],
            StudioDockZone.bottom: ['panel_stems_sampler'],
            StudioDockZone.left: [],
            StudioDockZone.floating: [],
          },
        ),
      );
    }

    if (ctrl.workstationViewMode == 'hardware') {
      // Modo Hardware Fiel Puro a Pantalla Completa
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: DjVisualMappingOverlay(
          skin: vm.activeSkin,
          selectedZone: vm.selectedZoneForMapping,
          isLearnModeActive: vm.isLearnModeActive,
          lastCapturedInput: vm.lastCapturedInputToken,
          jogRotationA: vm.rotationAngleA,
          jogRotationB: vm.rotationAngleB,
          keymapProfile: vm.keymapProfile,
          showKeyBadges: vm.showKeyBadges,
          onSkinSelected: (skinId) => vm.selectSkin(skinId),
          onZoneSelected: (zone) => vm.selectZoneForMapping(zone),
          onActionTriggered: (action) => vm.executeAction(action),
          onToggleLearnMode: () => vm.toggleLearnMode(),
          getControlValue: (zone) => vm.getControlValue(zone),
          onContinuousControl: (zone, delta) =>
              vm.updateContinuousControl(zone, delta),
          deckADropDescriptor: ctrl.dropHandler.deckDescriptor('A'),
          deckBDropDescriptor: ctrl.dropHandler.deckDescriptor('B'),
          onDeckADrop: (payload, action, modifier) => ctrl.dropHandler
              .handleDeckDrop(context, 'A', payload, action, modifier),
          onDeckBDrop: (payload, action, modifier) => ctrl.dropHandler
              .handleDeckDrop(context, 'B', payload, action, modifier),
          onOpenKeymapVisualizer: () => DjInteractiveKeymapVisualizerModal.show(
            context,
            vm,
            TunnerThemePalette.obsidianStudio,
          ),
        ),
      );
    }

    if (ctrl.workstationViewMode == 'split') {
      // Modo Split-Screen: Formas de Onda RGB + Consola Hardware Fiel
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            // Waveforms
            Container(
              height: 85,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                child: RepaintBoundary(
                  child: DjCachedCustomPaint(
                    painterBuilder: (textLayoutCache) =>
                        DjParallelWaveformPainter(
                          deckA: vm.deckA,
                          deckB: vm.deckB,
                          waveformA: vm.waveformA,
                          waveformB: vm.waveformB,
                          textLayoutCache: textLayoutCache,
                        ),
                  ),
                ),
              ),
            ),

            // Hardware Console
            DjVisualMappingOverlay(
              skin: vm.activeSkin,
              selectedZone: vm.selectedZoneForMapping,
              isLearnModeActive: vm.isLearnModeActive,
              lastCapturedInput: vm.lastCapturedInputToken,
              jogRotationA: vm.rotationAngleA,
              jogRotationB: vm.rotationAngleB,
              keymapProfile: vm.keymapProfile,
              showKeyBadges: vm.showKeyBadges,
              onSkinSelected: (skinId) => vm.selectSkin(skinId),
              onZoneSelected: (zone) => vm.selectZoneForMapping(zone),
              onActionTriggered: (action) => vm.executeAction(action),
              onToggleLearnMode: () => vm.toggleLearnMode(),
              getControlValue: (zone) => vm.getControlValue(zone),
              onContinuousControl: (zone, delta) =>
                  vm.updateContinuousControl(zone, delta),
              deckADropDescriptor: ctrl.dropHandler.deckDescriptor('A'),
              deckBDropDescriptor: ctrl.dropHandler.deckDescriptor('B'),
              onDeckADrop: (payload, action, modifier) => ctrl.dropHandler
                  .handleDeckDrop(context, 'A', payload, action, modifier),
              onDeckBDrop: (payload, action, modifier) => ctrl.dropHandler
                  .handleDeckDrop(context, 'B', payload, action, modifier),
              onOpenKeymapVisualizer: () =>
                  DjInteractiveKeymapVisualizerModal.show(
                    context,
                    vm,
                    TunnerThemePalette.obsidianStudio,
                  ),
            ),
          ],
        ),
      );
    }

    // Modo Modular DAW (Clásico con Channel Strips)
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          // Waveforms
          Container(
            height: 90,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: tokens.inputSurface,
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              border: Border.all(
                color: tokens.borderHairline,
                width: tokens.borderWidth,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              child: RepaintBoundary(
                child: ValueListenableBuilder(
                  valueListenable: vm.telemetryNotifier,
                  builder: (_, _, _) => DjCachedCustomPaint(
                    painterBuilder: (textLayoutCache) =>
                        DjParallelWaveformPainter(
                          deckA: vm.deckA,
                          deckB: vm.deckB,
                          waveformA: vm.waveformA,
                          waveformB: vm.waveformB,
                          textLayoutCache: textLayoutCache,
                        ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: deckPanel.buildDeckPanel(
                  context,
                  vm.deckA,
                  'A',
                  tokens.accentPrimary,
                  vm.rotationAngleA,
                ),
              ),
              const SizedBox(width: 12),
              mixerStems.buildClubMixerCenter(context, vm, tokens),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: deckPanel.buildDeckPanel(
                  context,
                  vm.deckB,
                  'B',
                  tokens.accentSecondary,
                  vm.rotationAngleB,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          mixerStems.buildPerformanceStemsAndSampler(context, vm, tokens),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget buildShortcutsHud(
    BuildContext context,
    StudioDesignTokens tokens,
    DjConsoleViewModel vm,
  ) {
    if (!ctrl.showHudBar) {
      return Container(
        height: 20,
        color: tokens.panelBackground,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: () => ctrl.updateState(() => ctrl.showHudBar = true),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.keyboard_arrow_down, size: 14, color: Colors.white54),
              SizedBox(width: 4),
              Text(
                'MOSTRAR HUD DE ATAJOS RAPIDOS',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final profile = vm.keymapProfile;
    final playA =
        profile.findKeyBadgeForAction(DjAction.deckAPlayPause) ?? 'ESPACIO';
    final playB =
        profile.findKeyBadgeForAction(DjAction.deckBPlayPause) ?? 'ENTER';
    final cueA = profile.findKeyBadgeForAction(DjAction.deckACue) ?? 'Q';
    final cueB = profile.findKeyBadgeForAction(DjAction.deckBCue) ?? 'U';
    final syncA = profile.findKeyBadgeForAction(DjAction.deckASync) ?? 'E';
    final syncB = profile.findKeyBadgeForAction(DjAction.deckBSync) ?? 'O';
    final xfader =
        profile.findKeyBadgeForAction(DjAction.crossfaderCenter) ?? 'N';
    final pitchA = profile.findKeyBadgeForAction(DjAction.deckAPitchUp) ?? 'S';
    final pitchB = profile.findKeyBadgeForAction(DjAction.deckBPitchUp) ?? 'K';
    final hotCueA =
        profile.findKeyBadgeForAction(DjAction.deckAHotCue1) ?? '1..4';
    final hotCueB =
        profile.findKeyBadgeForAction(DjAction.deckBHotCue1) ?? '5..8';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          StudioIcon(
            StudioIconId.uiAutomations,
            size: 14,
            color: tokens.accentPrimary,
            tintCustomAsset: true,
          ),
          const SizedBox(width: 6),
          Text(
            'HUD EN VIVO:',
            style: TextStyle(
              color: tokens.accentPrimary,
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  buildHudBadge('[$playA]', 'Play/Pause A', tokens),
                  buildHudBadge('[$playB]', 'Play/Pause B', tokens),
                  buildHudBadge('[$cueA / $cueB]', 'CUE A / B', tokens),
                  buildHudBadge('[$syncA / $syncB]', 'SYNC A / B', tokens),
                  buildHudBadge('[$xfader]', 'X-Fader Centro', tokens),
                  buildHudBadge(
                    '[$pitchA / $pitchB]',
                    'Pitch Up A / B',
                    tokens,
                  ),
                  buildHudBadge('[$hotCueA]', 'Hot Cues A', tokens),
                  buildHudBadge('[$hotCueB]', 'Hot Cues B', tokens),
                  buildHudBadge('[PADS 1..8]', 'Sampler Club', tokens),
                  buildHudBadge('[JOG / RUEDA]', 'Scratch / Nudge', tokens),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.keyboard_arrow_up,
              size: 14,
              color: Colors.white54,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Ocultar HUD',
            onPressed: () => ctrl.updateState(() => ctrl.showHudBar = false),
          ),
        ],
      ),
    );
  }

  Widget buildHudBadge(String keyText, String desc, StudioDesignTokens tokens) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            keyText,
            style: TextStyle(
              color: tokens.accentPrimary,
              fontSize: 9,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 4),
          Text(
            desc,
            style: const TextStyle(color: Colors.white70, fontSize: 9),
          ),
        ],
      ),
    );
  }
}
