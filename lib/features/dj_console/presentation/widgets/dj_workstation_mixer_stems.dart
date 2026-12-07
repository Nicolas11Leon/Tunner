import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../domain/dj_sampler_bank_entity.dart';
import '../../domain/dj_smart_automix_engine.dart';
import '../../domain/dj_stem_isolation_entity.dart';
import '../dj_console_view_model.dart';
import '../dj_vertical_channel_strip.dart';
import 'dj_workstation_controller.dart';

class DjWorkstationMixerStems {
  final DjWorkstationController ctrl;

  const DjWorkstationMixerStems(this.ctrl);

  Widget buildClubMixerCenter(
    BuildContext context,
    DjConsoleViewModel vm,
    StudioDesignTokens tokens,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12, width: 1.0),
      ),
      child: Column(
        children: [
          Text(
            'MEZCLADOR DUAL CLUB',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),

          // Tiras de Canales Verticales (CH A y CH B)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudioDropZoneOverlay(
                key: const Key('dj_mixer_channel_a_drop_zone'),
                descriptor: ctrl.dropHandler.patchbayChannelDescriptor(
                  'mixer_ch_a',
                  'CH A',
                ),
                onDrop: (payload, action, modifier) =>
                    ctrl.dropHandler.handlePatchbayChannelDrop(
                      context,
                      'canal_a',
                      'CH A',
                      payload,
                      action,
                      modifier,
                    ),
                child: DjVerticalChannelStrip(
                  deckId: 'A',
                  deck: vm.deckA,
                  viewModel: vm,
                  accentColor: tokens.accentPrimary,
                ),
              ),
              const SizedBox(width: 8),
              StudioDropZoneOverlay(
                key: const Key('dj_mixer_channel_b_drop_zone'),
                descriptor: ctrl.dropHandler.patchbayChannelDescriptor(
                  'mixer_ch_b',
                  'CH B',
                ),
                onDrop: (payload, action, modifier) =>
                    ctrl.dropHandler.handlePatchbayChannelDrop(
                      context,
                      'canal_b',
                      'CH B',
                      payload,
                      action,
                      modifier,
                    ),
                child: DjVerticalChannelStrip(
                  deckId: 'B',
                  deck: vm.deckB,
                  viewModel: vm,
                  accentColor: tokens.accentSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Master Output Volume
          Container(
            width: 288,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.inputSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                StudioIcon(
                  StudioIconId.audioVolumeOn,
                  size: 14,
                  color: tokens.accentSuccess,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 6),
                const Text(
                  'MASTER',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      activeTrackColor: tokens.accentSuccess,
                      inactiveTrackColor: Colors.white12,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      thumbColor: tokens.accentSuccess,
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Slider(
                      value: vm.masterVolume.clamp(0.0, 1.0),
                      min: 0.0,
                      max: 1.0,
                      onChanged: (val) => vm.setMasterVolume(val),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${(vm.masterVolume * 100).toInt()}%',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 9,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Crossfader Horizontal
          Container(
            width: 288,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.inputSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'A',
                      style: TextStyle(
                        color: tokens.accentPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'CROSSFADER',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 8.5,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'B',
                      style: TextStyle(
                        color: tokens.accentSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: Colors.white30,
                    inactiveTrackColor: Colors.white12,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 8,
                    ),
                    thumbColor: Colors.white,
                  ),
                  child: Slider(
                    value: vm.crossfader.position.clamp(-1.0, 1.0),
                    min: -1.0,
                    max: 1.0,
                    onChanged: (val) => vm.setCrossfaderPosition(val),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    buildCompactActionChip(
                      chipKey: const Key('dj_crossfader_snap_a'),
                      label: 'DECK A (-1.0)',
                      isActive: (vm.crossfader.position - (-1.0)).abs() < 0.01,
                      activeColor: tokens.accentPrimary,
                      onTap: () => vm.setCrossfaderPosition(-1.0),
                    ),
                    const SizedBox(width: 4),
                    buildCompactActionChip(
                      chipKey: const Key('dj_crossfader_snap_center'),
                      label: 'CENTRO (0.0)',
                      isActive: vm.crossfader.position.abs() < 0.01,
                      activeColor: tokens.accentPrimary,
                      onTap: () => vm.setCrossfaderPosition(0.0),
                    ),
                    const SizedBox(width: 4),
                    buildCompactActionChip(
                      chipKey: const Key('dj_crossfader_snap_b'),
                      label: 'DECK B (+1.0)',
                      isActive: (vm.crossfader.position - 1.0).abs() < 0.01,
                      activeColor: tokens.accentSecondary,
                      onTap: () => vm.setCrossfaderPosition(1.0),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildPerformanceStemsAndSampler(
    BuildContext context,
    DjConsoleViewModel vm,
    StudioDesignTokens tokens,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.moduleSpectrogram,
                color: tokens.accentPrimary,
                size: 16,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'EQ DE BANDAS & BANCO DE SAMPLER (8 PADS)',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              // Smart Automix Button
              ElevatedButton.icon(
                icon: StudioIcon(
                  StudioIconId.modulePatchbay,
                  size: 14,
                  color: vm.automix.isActive ? Colors.black : Colors.white,
                  tintCustomAsset: true,
                ),
                label: Text(
                  vm.automix.isActive
                      ? 'AUTOMIX: EN CURSO'
                      : 'SMART AUTOMIX (BASS-SWAP)',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: vm.automix.isActive
                      ? tokens.accentSuccess
                      : tokens.accentPrimary,
                  foregroundColor: vm.automix.isActive
                      ? Colors.black
                      : Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                ),
                onPressed: () {
                  if (vm.automix.isActive) {
                    vm.cancelSmartAutomix();
                  } else {
                    final dir = vm.crossfader.position <= 0.0
                        ? AutomixDirection.deckAToDeckB
                        : AutomixDirection.deckBToDeckA;
                    vm.startSmartAutomix(dir);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Stems Isolation Controls (Deck A & Deck B)
          Row(
            children: [
              Expanded(
                child: buildStemStrip(
                  context,
                  tokens,
                  'DECK A',
                  'A',
                  vm.deckA.stems,
                  vm,
                  tokens.accentPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildStemStrip(
                  context,
                  tokens,
                  'DECK B',
                  'B',
                  vm.deckB.stems,
                  vm,
                  tokens.accentSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 8 Performance Sampler Pads
          Text(
            'BANCO DE SAMPLER TÁCTIL (ONE-SHOTS DE CLUB)',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: DjSamplerPadType.values.map((pad) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: StudioDropZoneOverlay(
                    key: Key('dj_sampler_pad_drop_${pad.name}'),
                    descriptor: ctrl.dropHandler.samplerPadDescriptor(pad),
                    onDrop: (payload, action, modifier) =>
                        ctrl.dropHandler.handleSamplerPadDrop(
                          context,
                          pad,
                          payload,
                          action,
                          modifier,
                        ),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tokens.elevatedSurface,
                        foregroundColor: tokens.accentPrimary,
                        side: BorderSide(
                          color: tokens.accentPrimary,
                          width: 0.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: Size.zero,
                      ),
                      onPressed: () => vm.triggerSamplerPad(pad),
                      child: Text(
                        pad.label.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget buildStemStrip(
    BuildContext context,
    StudioDesignTokens tokens,
    String title,
    String deckId,
    DjStemIsolationEntity stems,
    DjConsoleViewModel vm,
    Color accentColor,
  ) {
    return StudioDropZoneOverlay(
      key: Key('dj_stems_splitter_drop_${deckId.toLowerCase()}'),
      descriptor: ctrl.dropHandler.stemsSplitterDescriptor(deckId),
      onDrop: (payload, action, modifier) => ctrl.dropHandler
          .handleStemsSplitterDrop(context, deckId, payload, action, modifier),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: accentColor,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                buildStemChip(
                  'VOCAL',
                  !stems.isVocalMuted,
                  () => vm.toggleStem(deckId, DjStemType.vocals),
                  tokens,
                ),
                buildStemChip(
                  'MELODY',
                  !stems.isMelodyMuted,
                  () => vm.toggleStem(deckId, DjStemType.melody),
                  tokens,
                ),
                buildStemChip(
                  'BASS',
                  !stems.isBassMuted,
                  () => vm.toggleStem(deckId, DjStemType.bass),
                  tokens,
                ),
                buildStemChip(
                  'DRUMS',
                  !stems.isDrumsMuted,
                  () => vm.toggleStem(deckId, DjStemType.drums),
                  tokens,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                buildCompactActionChip(
                  chipKey: Key('dj_stem_preset_acapella_$deckId'),
                  label: 'Acapella',
                  isActive:
                      !stems.isVocalMuted &&
                      stems.isDrumsMuted &&
                      stems.isBassMuted &&
                      stems.isMelodyMuted,
                  activeColor: accentColor,
                  onTap: () => vm.applyStemPreset(deckId, 'acapella'),
                ),
                const SizedBox(width: 4),
                buildCompactActionChip(
                  chipKey: Key('dj_stem_preset_instrumental_$deckId'),
                  label: 'Instrumental',
                  isActive:
                      stems.isVocalMuted &&
                      !stems.isDrumsMuted &&
                      !stems.isBassMuted &&
                      !stems.isMelodyMuted,
                  activeColor: accentColor,
                  onTap: () => vm.applyStemPreset(deckId, 'instrumental'),
                ),
                const SizedBox(width: 4),
                buildCompactActionChip(
                  chipKey: Key('dj_stem_preset_all_$deckId'),
                  label: 'Todos',
                  isActive:
                      !stems.isVocalMuted &&
                      !stems.isDrumsMuted &&
                      !stems.isBassMuted &&
                      !stems.isMelodyMuted,
                  activeColor: accentColor,
                  onTap: () => vm.applyStemPreset(deckId, 'all'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget buildCompactActionChip({
    required Key chipKey,
    required String label,
    required bool isActive,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: chipKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: isActive
                ? activeColor.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: isActive ? activeColor : Colors.white12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isActive ? activeColor : Colors.white70,
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget buildStemChip(
    String label,
    bool isActive,
    VoidCallback onTap,
    StudioDesignTokens tokens,
  ) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: isActive
                  ? tokens.accentSuccess.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: isActive ? tokens.accentSuccess : Colors.white12,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: isActive ? tokens.accentSuccess : Colors.white38,
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
