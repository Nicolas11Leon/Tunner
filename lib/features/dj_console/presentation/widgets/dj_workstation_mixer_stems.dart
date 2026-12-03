import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_tokens.dart';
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
        color: const Color(0xFF0F1118),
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
              DjVerticalChannelStrip(
                deckId: 'A',
                deck: vm.deckA,
                viewModel: vm,
                accentColor: const Color(0xFF00E5FF),
              ),
              const SizedBox(width: 8),
              DjVerticalChannelStrip(
                deckId: 'B',
                deck: vm.deckB,
                viewModel: vm,
                accentColor: const Color(0xFFFF4081),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Master Output Volume
          Container(
            width: 288,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF141720),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                const Icon(Icons.volume_up, size: 14, color: Color(0xFF10B981)),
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
                      activeTrackColor: const Color(0xFF10B981),
                      inactiveTrackColor: Colors.white12,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      thumbColor: const Color(0xFF10B981),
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
              color: const Color(0xFF141720),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      'A',
                      style: TextStyle(
                        color: Color(0xFF00E5FF),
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
                        color: Color(0xFFFF4081),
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
                      activeColor: const Color(0xFF00E5FF),
                      onTap: () => vm.setCrossfaderPosition(-1.0),
                    ),
                    const SizedBox(width: 4),
                    buildCompactActionChip(
                      chipKey: const Key('dj_crossfader_snap_center'),
                      label: 'CENTRO (0.0)',
                      isActive: vm.crossfader.position.abs() < 0.01,
                      activeColor: const Color(0xFF38BDF8),
                      onTap: () => vm.setCrossfaderPosition(0.0),
                    ),
                    const SizedBox(width: 4),
                    buildCompactActionChip(
                      chipKey: const Key('dj_crossfader_snap_b'),
                      label: 'DECK B (+1.0)',
                      isActive: (vm.crossfader.position - 1.0).abs() < 0.01,
                      activeColor: const Color(0xFFFF4081),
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
        color: const Color(0xFF10121A),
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
              Icon(Icons.grain, color: tokens.accentPrimary, size: 16),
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
                icon: Icon(
                  Icons.swap_horiz,
                  size: 14,
                  color: vm.automix.isActive ? Colors.black : Colors.white,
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
                      ? const Color(0xFF10B981)
                      : const Color(0xFF2563EB),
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
                  'DECK A',
                  'A',
                  vm.deckA.stems,
                  vm,
                  const Color(0xFF00E5FF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildStemStrip(
                  'DECK B',
                  'B',
                  vm.deckB.stems,
                  vm,
                  const Color(0xFFFF4081),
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
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E2230),
                      foregroundColor: const Color(0xFF38BDF8),
                      side: const BorderSide(
                        color: Color(0xFF38BDF8),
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
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget buildStemStrip(
    String title,
    String deckId,
    DjStemIsolationEntity stems,
    DjConsoleViewModel vm,
    Color accentColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF151822),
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
              ),
              buildStemChip(
                'MELODY',
                !stems.isMelodyMuted,
                () => vm.toggleStem(deckId, DjStemType.melody),
              ),
              buildStemChip(
                'BASS',
                !stems.isBassMuted,
                () => vm.toggleStem(deckId, DjStemType.bass),
              ),
              buildStemChip(
                'DRUMS',
                !stems.isDrumsMuted,
                () => vm.toggleStem(deckId, DjStemType.drums),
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

  Widget buildStemChip(String label, bool isActive, VoidCallback onTap) {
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
                  ? const Color(0xFF10B981).withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: isActive ? const Color(0xFF10B981) : Colors.white12,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: isActive ? const Color(0xFF10B981) : Colors.white38,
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
