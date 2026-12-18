import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/dj_channel_fx_entity.dart';
import '../dj_console_view_model.dart';

/// Panel de efectos Beat FX sincronizados al BPM por canal (Echo, Flanger,
/// Phaser, Gater, Vinyl Brake) con divisiones metricas, Mix y Depth/Feedback.
class DjBeatFxPanel extends StatelessWidget {
  final String deckId;
  final DjConsoleViewModel vm;
  final Color accentColor;

  const DjBeatFxPanel({
    super.key,
    required this.deckId,
    required this.vm,
    required this.accentColor,
  });

  static const List<DjBeatFxType> _selectableTypes = [
    DjBeatFxType.echo,
    DjBeatFxType.flanger,
    DjBeatFxType.phaser,
    DjBeatFxType.gater,
    DjBeatFxType.vinylBrake,
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final deck = deckId == 'A' ? vm.deckA : vm.deckB;
    final fx = deckId == 'A' ? vm.fxA : vm.fxB;
    final bpm = deck.effectiveBpm;
    final periodMs = fx.calculateBeatFxPeriodMs(bpm: bpm);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: fx.isBeatFxActive
              ? accentColor.withValues(alpha: 0.5)
              : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'BEAT FX',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${bpm.toStringAsFixed(1)} BPM • ${periodMs.round()} ms',
                style: TextStyle(
                  color: accentColor,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
              const Spacer(),
              ActionChip(
                key: Key('deck_${deckId}_beat_fx_toggle'),
                label: Text(
                  fx.isBeatFxActive ? 'ON' : 'OFF',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                backgroundColor: fx.isBeatFxActive
                    ? accentColor
                    : tokens.elevatedSurface,
                labelStyle: TextStyle(
                  color: fx.isBeatFxActive ? Colors.black : tokens.textMuted,
                ),
                onPressed: () => vm.toggleBeatFx(deckId),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: _selectableTypes.map((type) {
              final selected = fx.beatFxType == type;
              return ChoiceChip(
                key: Key('deck_${deckId}_beat_fx_type_${type.name}'),
                label: Text(
                  type.label,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: selected ? Colors.black : tokens.textMuted,
                  ),
                ),
                selected: selected,
                selectedColor: accentColor,
                backgroundColor: tokens.elevatedSurface,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (_) => vm.setBeatFxType(deckId, type),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'Beat:',
                style: TextStyle(color: tokens.textPrimary, fontSize: 10),
              ),
              const SizedBox(width: 6),
              DropdownButton<DjBeatFxDivision>(
                key: Key('deck_${deckId}_beat_fx_division'),
                value: fx.beatFxDivision,
                dropdownColor: tokens.panelBackground,
                style: TextStyle(color: tokens.textPrimary, fontSize: 10),
                underline: const SizedBox(),
                isDense: true,
                items: DjBeatFxDivision.values
                    .map(
                      (div) =>
                          DropdownMenuItem(value: div, child: Text(div.label)),
                    )
                    .toList(),
                onChanged: (div) {
                  if (div != null) vm.setBeatFxDivision(deckId, div);
                },
              ),
              const SizedBox(width: 8),
              Text(
                'Mix',
                style: TextStyle(color: tokens.textMuted, fontSize: 9),
              ),
              Expanded(
                child: Slider(
                  key: Key('deck_${deckId}_beat_fx_mix_slider'),
                  value: fx.beatFxDryWet.clamp(0.0, 1.0),
                  activeColor: accentColor,
                  onChanged: (v) => vm.setBeatFxParams(deckId, dryWet: v),
                ),
              ),
              Text(
                'Depth',
                style: TextStyle(color: tokens.textMuted, fontSize: 9),
              ),
              Expanded(
                child: Slider(
                  key: Key('deck_${deckId}_beat_fx_param_slider'),
                  value: fx.beatFxParam.clamp(0.0, 1.0),
                  activeColor: accentColor,
                  onChanged: (v) => vm.setBeatFxParams(deckId, param: v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
