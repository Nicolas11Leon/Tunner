import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../tuner_viewmodel.dart';
import '../domain/autotune_config_entity.dart';

/// Sección de presets canónicos para configuración rápida de Vocal AutoTune.
class VocalAutoTunePresetsSection extends StatelessWidget {
  final TunnerThemePalette palette;
  final AutoTuneConfigEntity config;
  final String activePresetId;
  final void Function(String presetId, AutoTuneConfigEntity nextConfig)
  onSelectPreset;

  const VocalAutoTunePresetsSection({
    super.key,
    required this.palette,
    required this.config,
    required this.activePresetId,
    required this.onSelectPreset,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PRESETS CANÓNICOS',
          style: TextStyle(
            color: palette.textMutedColor,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildPresetChip(
                chipKey: const Key('preset_natural_studio'),
                presetId: 'natural',
                label: 'Estudio Natural',
                icon: StudioIconId.audioMicOn,
                accentColor: palette.secondaryAccent,
                onTap: () => onSelectPreset(
                  'natural',
                  AutoTuneConfigEntity.naturalStudio(
                    scaleRoot: config.scaleRoot,
                    scaleType: config.scaleType,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                chipKey: const Key('preset_smooth_pop'),
                presetId: 'pop',
                label: 'Pop Suave',
                icon: StudioIconId.fileMusicXmlMidi,
                accentColor: palette.secondaryAccent,
                onTap: () => onSelectPreset(
                  'pop',
                  AutoTuneConfigEntity.smoothPop(
                    scaleRoot: config.scaleRoot,
                    scaleType: config.scaleType,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                chipKey: const Key('preset_hard_tune'),
                presetId: 'hard_tune',
                label: 'Hard Tune Urbano',
                icon: StudioIconId.uiAutomations,
                accentColor: palette.secondaryAccent,
                onTap: () => onSelectPreset(
                  'hard_tune',
                  AutoTuneConfigEntity.hardTuneUrban(
                    scaleRoot: config.scaleRoot,
                    scaleType: config.scaleType,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                chipKey: const Key('preset_vocal_doubler'),
                presetId: 'doubler',
                label: 'Vocal Doubler',
                icon: StudioIconId.modulePedagogy,
                accentColor: palette.primaryAccent,
                onTap: () => onSelectPreset(
                  'doubler',
                  AutoTuneConfigEntity.vocalDoubler(
                    scaleRoot: config.scaleRoot,
                    scaleType: config.scaleType,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPresetChip({
    required Key chipKey,
    required String presetId,
    required String label,
    required StudioIconId icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final isActive = activePresetId == presetId;
    return ActionChip(
      key: chipKey,
      label: Text(label),
      avatar: StudioIcon(
        icon,
        size: 14,
        color: isActive ? accentColor : palette.textColor,
        tintCustomAsset: true,
      ),
      backgroundColor: isActive
          ? accentColor.withValues(alpha: 0.18)
          : palette.cardBackground,
      labelStyle: TextStyle(
        color: isActive ? accentColor : palette.textColor,
        fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
        fontSize: 11,
      ),
      side: BorderSide(
        color: isActive
            ? accentColor
            : palette.staffLinesColor.withValues(alpha: 0.3),
        width: isActive ? 2.0 : 1.0,
      ),
      onPressed: onTap,
    );
  }
}

/// Tarjeta de selección de tónica y escala musical objetivo para Vocal AutoTune.
class VocalAutoTuneScaleSelectorCard extends StatelessWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final AutoTuneConfigEntity config;

  const VocalAutoTuneScaleSelectorCard({
    super.key,
    required this.viewModel,
    required this.palette,
    required this.config,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: palette.staffLinesColor.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ESCALA Y TONALIDAD OBJETIVO',
            style: TextStyle(
              color: palette.secondaryAccent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tónica: ${config.rootNoteDisplayName}',
            style: TextStyle(
              color: palette.textColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(12, (index) {
                final isSelected = config.scaleRoot == index;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('autotune_root_chip_$index'),
                    label: Text(kChromaticNoteNames[index]),
                    selected: isSelected,
                    selectedColor: palette.secondaryAccent,
                    backgroundColor: palette.staffBackground,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.black : palette.textColor,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 11,
                    ),
                    onSelected: (_) {
                      viewModel.updateAutoTuneConfig(
                        config.copyWith(scaleRoot: index),
                      );
                    },
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Modo de Escala:',
            style: TextStyle(
              color: palette.textColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: VocalScaleType.values.map((scale) {
              final isSelected = config.scaleType == scale;
              return ChoiceChip(
                key: Key('scale_type_${scale.name}'),
                label: Text(scale.displayName),
                selected: isSelected,
                selectedColor: palette.primaryAccent,
                backgroundColor: palette.staffBackground,
                labelStyle: TextStyle(
                  color: isSelected ? Colors.black : palette.textColor,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 11,
                ),
                onSelected: (_) {
                  viewModel.updateAutoTuneConfig(
                    config.copyWith(scaleType: scale),
                  );
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Text(
            'Notas Activas en la Escala:',
            style: TextStyle(color: palette.textMutedColor, fontSize: 10),
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(12, (index) {
              final isAllowed = config.isPitchClassAllowed(index);
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: isAllowed
                        ? palette.secondaryAccent.withValues(alpha: 0.25)
                        : palette.staffLinesColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isAllowed
                          ? palette.secondaryAccent
                          : Colors.transparent,
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    kChromaticNoteNamesInternational[index],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isAllowed
                          ? palette.secondaryAccent
                          : palette.textMutedColor,
                      fontSize: 9,
                      fontWeight: isAllowed
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de parámetros acústicos DSP (retune speed, corrección, mezcla y formantes).
class VocalAutoTuneDspParametersCard extends StatelessWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final AutoTuneConfigEntity config;
  final ValueChanged<double> onLeadVocalMixChanged;

  const VocalAutoTuneDspParametersCard({
    super.key,
    required this.viewModel,
    required this.palette,
    required this.config,
    required this.onLeadVocalMixChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: palette.staffLinesColor.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PARÁMETROS ACÚSTICOS DSP',
            style: TextStyle(
              color: palette.secondaryAccent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Velocidad de Retune (Inercia)',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                config.retuneSpeedMs <= 0.0
                    ? '0 ms (Hard Tune)'
                    : '${config.retuneSpeedMs.toStringAsFixed(0)} ms',
                style: TextStyle(
                  color: config.retuneSpeedMs <= 0.0
                      ? palette.secondaryAccent
                      : palette.textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('retune_speed_slider'),
            value: config.retuneSpeedMs,
            min: 0.0,
            max: 60.0,
            divisions: 12,
            activeColor: palette.secondaryAccent,
            inactiveColor: palette.staffLinesColor.withValues(alpha: 0.2),
            onChanged: (val) {
              viewModel.updateAutoTuneConfig(
                config.copyWith(retuneSpeedMs: val),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Intensidad de Corrección',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${(config.correctionAmount * 100).toInt()}%',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('correction_amount_slider'),
            value: config.correctionAmount,
            min: 0.0,
            max: 1.0,
            divisions: 10,
            activeColor: palette.primaryAccent,
            inactiveColor: palette.staffLinesColor.withValues(alpha: 0.2),
            onChanged: (val) {
              viewModel.updateAutoTuneConfig(
                config.copyWith(correctionAmount: val),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Mezcla Dry / Wet',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${(config.leadVocalMix * 100).toInt()}% Wet',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('lead_vocal_mix_slider'),
            value: config.leadVocalMix,
            min: 0.0,
            max: 1.0,
            divisions: 10,
            activeColor: palette.primaryAccent,
            inactiveColor: palette.staffLinesColor.withValues(alpha: 0.2),
            onChanged: onLeadVocalMixChanged,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preservación de Formantes',
                      style: TextStyle(
                        color: palette.textColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Mantiene las resonancias del tracto vocal natural',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('formant_preservation_switch'),
                value: config.formantPreservation,
                activeThumbColor: palette.secondaryAccent,
                onChanged: (val) {
                  viewModel.updateAutoTuneConfig(
                    config.copyWith(formantPreservation: val),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
