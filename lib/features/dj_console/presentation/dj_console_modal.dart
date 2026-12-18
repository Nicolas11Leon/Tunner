import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
import '../../../core/channels/presentation/studio_channel_patchbay_bar_widget.dart';
import '../../../core/channels/presentation/studio_modular_plug_widget.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/design_system/atoms/studio_theme_switcher.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../media_vault/domain/media_asset_entity.dart';
import '../../media_vault/domain/media_synergy_target.dart';
import '../../media_vault/presentation/media_vault_viewmodel.dart';
import '../../media_vault/presentation/media_vault_workspace_modal.dart';
import '../domain/dj_hardware_catalog.dart';
import '../domain/dj_channel_fx_entity.dart';
import '../domain/dj_crossfader_entity.dart';
import '../domain/dj_deck_entity.dart';
import '../domain/dj_sampler_bank_entity.dart';
import 'dj_console_view_model.dart';
import 'dj_beatgrid_editor.dart';
import 'dj_deck_patchbay_bridge.dart';
import 'dj_interactive_keymap_visualizer_modal.dart';
import 'dj_keymap_editor_modal.dart';
import 'dj_midi_controller_modal.dart';
import 'dj_pro_workstation_panel.dart';
import 'dj_track_loader_modal.dart';
import 'dj_vertical_channel_strip.dart';
import 'dj_visual_mapping_overlay.dart';
import 'widgets/dj_beat_fx_panel.dart';
import 'widgets/dj_hot_cue_pad_grid.dart';
import 'widgets/dj_quantize_button.dart';
import 'widgets/dj_slip_mode_button.dart';
import 'vector_jog_wheel.dart';

part 'dj_console_modal_decks.dart';
part 'dj_console_modal_mixer.dart';

/// Full-featured Virtual DJ Performance Console Modal with Physical Hardware Skins & Gamepad.
class DjConsoleModal extends StatefulWidget {
  final DjConsoleViewModel viewModel;
  final TunnerThemePalette palette;
  final MediaVaultViewModel? mediaVaultViewModel;
  final IStudioPatchbayRoutingService? patchbayService;

  const DjConsoleModal({
    super.key,
    required this.viewModel,
    required this.palette,
    this.mediaVaultViewModel,
    this.patchbayService,
  });

  static Future<void> show(
    BuildContext context,
    DjConsoleViewModel viewModel,
    TunnerThemePalette palette, {
    MediaVaultViewModel? mediaVaultViewModel,
    IStudioPatchbayRoutingService? patchbayService,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width,
        maxHeight: MediaQuery.of(context).size.height,
      ),
      backgroundColor: Colors.transparent,
      builder: (ctx) => DjConsoleModal(
        viewModel: viewModel,
        palette: palette,
        mediaVaultViewModel: mediaVaultViewModel,
        patchbayService: patchbayService,
      ),
    );
  }

  @override
  State<DjConsoleModal> createState() => _DjConsoleModalState();
}

class _DjConsoleModalState extends State<DjConsoleModal> {
  late final MediaVaultViewModel _mediaVaultViewModel;
  late final bool _ownsMediaVaultViewModel;
  late final DjDeckPatchbayBridge _patchbayBridge;

  final FocusNode _focusNode = FocusNode();

  T? _tryRead<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _patchbayBridge = DjDeckPatchbayBridge(
      viewModel: widget.viewModel,
      routingService:
          widget.patchbayService ?? _tryRead<IStudioPatchbayRoutingService>(),
      scopePrefix: DjDeckPatchbayBridge.nextScopePrefix('dj_modal'),
    );

    if (widget.mediaVaultViewModel != null) {
      _mediaVaultViewModel = widget.mediaVaultViewModel!;
      _ownsMediaVaultViewModel = false;
    } else {
      _mediaVaultViewModel = MediaVaultViewModel(
        fileGateway: _tryRead<IPlatformFileGateway>(),
        audioEngine: _tryRead<IStudioAudioEngine>(),
        logger: _tryRead<IStudioLogger>() ?? const NoOpStudioLogger(),
      );
      _ownsMediaVaultViewModel = true;
    }
    _mediaVaultViewModel.onDispatchToTool = (asset, target) {
      final samples = (asset.pcmSamples != null && asset.pcmSamples!.isNotEmpty)
          ? Float32List.fromList(asset.pcmSamples!)
          : Float32List(4410);
      switch (target) {
        case MediaSynergyTarget.djDeckA:
        case MediaSynergyTarget.djDeckB:
          final deckId = target == MediaSynergyTarget.djDeckA ? 'A' : 'B';
          widget.viewModel.loadTrackWithBeatTracking(
            deckId,
            title: asset.title,
            artist: asset.kind.displayName,
            audioSamples: samples,
            sampleRate: asset.sampleRate,
          );
          break;
        case MediaSynergyTarget.djSamplerPad:
          widget.viewModel.triggerSamplerBuffer(
            samples,
            sampleRate: asset.sampleRate,
            pad: DjSamplerPadType.stadiumImpact,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Activo "${asset.title}" disparado en Club Sampler Pad.',
                ),
              ),
            );
          }
          break;
        case MediaSynergyTarget.scoreEditor:
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Activo "${asset.title}" enviado al Editor de Partituras.',
                ),
              ),
            );
          }
          break;
        case MediaSynergyTarget.mixerChannel:
          _patchbayBridge.publishMixerChannelAsset(
            title: asset.title,
            bpm: asset.bpm,
            camelotKey: asset.camelotKey,
            pcmBuffer: samples,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Activo "${asset.title}" enrutado al bus Mixer Channel (Canal C).',
                ),
              ),
            );
          }
          break;
      }
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _patchbayBridge.dispose();
    _focusNode.dispose();
    if (_ownsMediaVaultViewModel) {
      _mediaVaultViewModel.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final tokens = StudioThemeScope.of(context);

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;

        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (node, event) {
            if (vm.handleKeyEvent(event)) {
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Container(
            height: MediaQuery.of(context).size.height,
            decoration: BoxDecoration(
              color: tokens.canvasBackground,
              border: Border.all(
                color: tokens.borderHairline,
                width: tokens.borderWidth,
              ),
            ),
            child: Column(
              children: [
                // 1. Studio Header Bar with Skin selector, Theme Switcher, View Toggle, REC & Keymap
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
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
                      StudioIcon(
                        StudioIconId.moduleDjConsole,
                        color: tokens.accentPrimary,
                        size: 20,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CONSOLA DJ STUDIO',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Stems | Camelot | Hardware | Gamepad | WAV',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 10,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 5,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const StudioThemeSwitcher(),

                              // Skin Selector Dropdown
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.inputSurface,
                                  borderRadius: BorderRadius.circular(
                                    tokens.borderRadiusSmall,
                                  ),
                                  border: Border.all(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    key: const Key('skin_selector_dropdown'),
                                    value: vm.activeSkin.id,
                                    dropdownColor: tokens.panelBackground,
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 11,
                                    ),
                                    icon: StudioIcon(
                                      StudioIconId.uiAddRemove,
                                      color: tokens.accentPrimary,
                                      size: 16,
                                    ),
                                    items: DjHardwareCatalog.allSkins().map((
                                      s,
                                    ) {
                                      final shortName = s.name
                                          .split('(')
                                          .first
                                          .trim();
                                      return DropdownMenuItem<String>(
                                        value: s.id,
                                        child: Text(
                                          shortName,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (skinId) {
                                      if (skinId != null) vm.selectSkin(skinId);
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Multimedia Vault & Timeline Studio Button
                              OutlinedButton.icon(
                                key: const Key('open_media_vault_btn'),
                                onPressed: () => MediaVaultWorkspaceModal.show(
                                  context,
                                  viewModel: _mediaVaultViewModel,
                                ),
                                icon: StudioIcon(
                                  StudioIconId.fileFolder,
                                  size: 16,
                                  color: tokens.accentPrimary,
                                  tintCustomAsset: true,
                                ),
                                label: Text(
                                  'Boveda / I/O',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: tokens.borderHairline,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Pro Workstation Toggle (4-Stems, Camelot, RGB Waveforms, Sampler, Split-Cue)
                              OutlinedButton.icon(
                                key: const Key('toggle_pro_workstation_btn'),
                                onPressed: () => vm.toggleProWorkstation(),
                                icon: StudioIcon(
                                  StudioIconId.moduleSpectrogram,
                                  size: 16,
                                  color: vm.isProWorkstationActive
                                      ? tokens.accentSecondary
                                      : tokens.textSecondary,
                                  tintCustomAsset: true,
                                ),
                                label: Text(
                                  vm.isProWorkstationActive
                                      ? 'Pro: ON'
                                      : 'Pro Studio',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: vm.isProWorkstationActive
                                        ? tokens.accentSecondary
                                        : tokens.textSecondary,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: vm.isProWorkstationActive
                                        ? tokens.accentSecondary
                                        : tokens.borderHairline,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // View Toggle (Hardware Skin visibility)
                              OutlinedButton.icon(
                                key: const Key('toggle_hardware_view_btn'),
                                onPressed: () => vm.toggleHardwareView(),
                                icon: StudioIcon(
                                  vm.isHardwareViewActive
                                      ? StudioIconId.uiAutomations
                                      : StudioIconId.uiWorkspaceLayout,
                                  size: 16,
                                  color: vm.isHardwareViewActive
                                      ? tokens.accentPrimary
                                      : tokens.textSecondary,
                                  tintCustomAsset: true,
                                ),
                                label: Text(
                                  vm.isHardwareViewActive
                                      ? 'Hardware: ON'
                                      : 'Hardware: OFF',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: vm.isHardwareViewActive
                                        ? tokens.accentPrimary
                                        : tokens.textSecondary,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: vm.isHardwareViewActive
                                        ? tokens.accentPrimary
                                        : tokens.borderHairline,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Live Mix Recording Master Button
                              ElevatedButton.icon(
                                key: const Key('toggle_live_recording_btn'),
                                onPressed: () {
                                  if (vm.recorder.isRecording) {
                                    final duration =
                                        vm.recorder.durationSeconds;
                                    final wavBytes = vm.stopRecording();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Grabacion finalizada: ${duration}s (${wavBytes?.lengthInBytes ?? 0} bytes WAV)',
                                        ),
                                        duration: const Duration(seconds: 3),
                                      ),
                                    );
                                  } else {
                                    vm.startRecording();
                                  }
                                },
                                icon: StudioIcon(
                                  vm.recorder.isRecording
                                      ? StudioIconId.transportStop
                                      : StudioIconId.transportRecord,
                                  size: 16,
                                  color: vm.recorder.isRecording
                                      ? Colors.white
                                      : tokens.statusError,
                                  tintCustomAsset: true,
                                ),
                                label: Text(
                                  vm.recorder.isRecording
                                      ? 'REC ${vm.recorder.durationSeconds}s'
                                      : 'REC',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: vm.recorder.isRecording
                                      ? tokens.statusError
                                      : tokens.inputSurface,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      tokens.borderRadiusSmall,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              DjMidiControllerModal.buildOpenButton(
                                context,
                                vm,
                                palette,
                                tokens.accentPrimary,
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                key: const Key('open_keymap_editor_btn'),
                                onPressed: () => DjKeymapEditorModal.show(
                                  context,
                                  vm,
                                  palette,
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.uiSettings,
                                  size: 16,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  'Mapear Teclado',
                                  style: TextStyle(fontSize: 12),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: tokens.accentPrimary,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      tokens.borderRadiusSmall,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: StudioIcon(
                          StudioIconId.uiCloseConfirm,
                          color: tokens.textSecondary,
                          size: 18,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: palette.staffLinesColor.withValues(alpha: 0.2),
                ),

                // Barra Troncal y Personalizada de Canales Modulares
                StudioChannelPatchbayBarWidget(
                  routingService: _patchbayBridge.routingService,
                ),

                // 2. Main Mixing Workspace
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        if (vm.isProWorkstationActive) ...[
                          DjProWorkstationPanel(
                            viewModel: vm,
                            palette: palette,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (vm.isHardwareViewActive) ...[
                          // Vector Hardware Console Skin with Interactive Mapping Overlay
                          DjVisualMappingOverlay(
                            skin: vm.activeSkin,
                            selectedZone: vm.selectedZoneForMapping,
                            isLearnModeActive: vm.isLearnModeActive,
                            lastCapturedInput: vm.lastCapturedInputToken,
                            jogRotationA: vm.rotationAngleA,
                            jogRotationB: vm.rotationAngleB,
                            keymapProfile: vm.keymapProfile,
                            showKeyBadges: vm.showKeyBadges,
                            onSkinSelected: (id) => vm.selectSkin(id),
                            onZoneSelected: (zone) =>
                                vm.selectZoneForMapping(zone),
                            onActionTriggered: (action) =>
                                vm.executeAction(action),
                            onToggleLearnMode: () => vm.toggleLearnMode(),
                            getControlValue: (zone) => vm.getControlValue(zone),
                            onContinuousControl: (zone, delta) =>
                                vm.updateContinuousControl(zone, delta),
                            onOpenKeymapVisualizer: () =>
                                DjInteractiveKeymapVisualizerModal.show(
                                  context,
                                  vm,
                                  palette,
                                ),
                          ),
                          const SizedBox(height: 12),

                          // Xbox / Playstation Gamepad quick simulator testbar
                          _buildGamepadSimulatorBar(vm, palette),
                          const SizedBox(height: 16),
                        ],

                        // Classic Modular Cards (Deck A - Mixer - Deck B)
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isNarrow = constraints.maxWidth < 650;
                            if (isNarrow) {
                              return Column(
                                children: [
                                  _buildDeckCard(
                                    vm.deckA,
                                    'A',
                                    palette.primaryAccent,
                                    vm.rotationAngleA,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildMixerCenter(vm),
                                  const SizedBox(height: 12),
                                  _buildDeckCard(
                                    vm.deckB,
                                    'B',
                                    palette.secondaryAccent,
                                    vm.rotationAngleB,
                                  ),
                                ],
                              );
                            } else {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: _buildDeckCard(
                                      vm.deckA,
                                      'A',
                                      palette.primaryAccent,
                                      vm.rotationAngleA,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 3,
                                    child: _buildMixerCenter(vm),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 4,
                                    child: _buildDeckCard(
                                      vm.deckB,
                                      'B',
                                      palette.secondaryAccent,
                                      vm.rotationAngleB,
                                    ),
                                  ),
                                ],
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 8),

                        // 3. Crossfader & Master Section
                        _buildCrossfaderSection(vm),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
