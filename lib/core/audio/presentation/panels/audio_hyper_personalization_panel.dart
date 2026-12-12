import 'package:flutter/material.dart';
import 'gain_ramp_control.dart';
import '../../../design_system/atoms/studio_icon.dart';
import '../../../design_system/domain/studio_icon_catalog.dart';
import '../../../design_system/studio_design_tokens.dart';
import '../../domain/audio_profile_preset_entity.dart';
import '../../domain/audio_device_matrix_entity.dart';
import '../../domain/i_studio_audio_device_matrix_service.dart';

/// Panel hiperpersonalizado de Presets Pro de Audio, Limitador Maestro y Calibración por Canal.
class AudioHyperPersonalizationPanel extends StatelessWidget {
  final StudioDesignTokens tokens;
  final AudioDeviceMatrixEntity matrix;
  final IStudioAudioDeviceMatrixService matrixService;

  const AudioHyperPersonalizationPanel({
    super.key,
    required this.tokens,
    required this.matrix,
    required this.matrixService,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.panelBackground.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.moduleSpectrogram,
                size: 14,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'HIPER-PERSONALIZACIÓN & PRESETS PRO (AUDIO-US-5.2)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 1. Selector de Presets Pro incorporados
          Text(
            'PERFILES Y PRESETS PRO INTEGRADOS',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: AudioProfilePresetEntity.builtInPresets.map((preset) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    key: Key('preset_chip_${preset.id}'),
                    onTap: () => matrixService.applyAudioProfilePreset(preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panelHeaderBackground,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: tokens.accentPrimary.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          preset.name,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          GainRampControl(
            matrixService: matrixService,
            milliseconds: matrix.gainRampMs,
          ),
          const SizedBox(height: 16),
          // 2. Limitador Maestro y Threshold
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: tokens.panelHeaderBackground.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'LIMITADOR MAESTRO DE BRICKWALL',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    InkWell(
                      key: const Key('master_limiter_toggle_btn'),
                      onTap: () {
                        final currentMatrix = matrixService.matrix;
                        final updated = currentMatrix.copyWith(
                          masterLimiterEnabled:
                              !currentMatrix.masterLimiterEnabled,
                        );
                        matrixService.restoreMatrix(updated);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: matrix.masterLimiterEnabled
                              ? tokens.accentSuccess.withValues(alpha: 0.2)
                              : tokens.panelBackground,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          matrix.masterLimiterEnabled
                              ? 'LIMITADOR ACTIVO'
                              : 'BYPASS',
                          style: TextStyle(
                            color: matrix.masterLimiterEnabled
                                ? tokens.accentSuccess
                                : tokens.textMuted,
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'UMBRAL DEL LIMITADOR (CEILING)',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 8.5,
                      ),
                    ),
                    Text(
                      '${matrix.masterLimiterThresholdDb.toStringAsFixed(1)} dB',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 8.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: tokens.accentPrimary,
                    inactiveTrackColor: tokens.panelBackground,
                    thumbColor: tokens.accentPrimary,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 4,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 8,
                    ),
                    trackHeight: 3,
                  ),
                  child: Slider(
                    key: const Key('master_limiter_threshold_slider'),
                    value: matrix.masterLimiterThresholdDb.clamp(-6.0, 0.0),
                    min: -6.0,
                    max: 0.0,
                    onChanged: (val) {
                      final updated = matrixService.matrix.copyWith(
                        masterLimiterThresholdDb: val,
                      );
                      matrixService.restoreMatrix(updated);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 3. Calibración de Canales Virtuales
          Text(
            'CALIBRACIÓN DE CANALES VIRTUALES Y ROUTINGS',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...matrix.channelRoutings.keys.take(3).map((channelId) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: tokens.panelHeaderBackground.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      channelId.toUpperCase(),
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      'Bus: ${matrix.channelRoutings[channelId]?.toUpperCase() ?? "MASTER"}',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 8,
                      ),
                    ),
                  ),
                  InkWell(
                    key: Key('calibrate_channel_$channelId'),
                    onTap: () {
                      final currentRoutings = Map<String, String>.from(
                        matrix.channelRoutings,
                      );
                      final currentBus = currentRoutings[channelId] ?? 'master';
                      currentRoutings[channelId] = currentBus == 'master'
                          ? 'cue'
                          : 'master';
                      final updated = matrixService.matrix.copyWith(
                        channelRoutings: currentRoutings,
                      );
                      matrixService.restoreMatrix(updated);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panelBackground,
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: Text(
                        'CAMBIAR BUS',
                        style: TextStyle(
                          color: tokens.accentPrimary,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
