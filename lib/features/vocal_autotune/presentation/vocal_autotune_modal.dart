import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../tuner_viewmodel.dart';
import '../domain/autotune_config_entity.dart';
import '../domain/scale_quantizer.dart';
import 'vocal_autotune_dsp_and_scale_cards.dart';
import 'vocal_autotune_post_production_card.dart';

/// Modal interactivo para configurar el motor de Vocal AutoTune en tiempo real
/// y aplicar corrección tonal en post-producción a tomas multitrack grabadas.
class VocalAutoTuneModal extends StatefulWidget {
  const VocalAutoTuneModal({super.key});

  /// Despliega el modal en un bottom sheet responsivo.
  static Future<void> show(BuildContext context, TunerViewModel viewModel) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) => ChangeNotifierProvider<TunerViewModel>.value(
        value: viewModel,
        child: const VocalAutoTuneModal(),
      ),
    );
  }

  @override
  State<VocalAutoTuneModal> createState() => _VocalAutoTuneModalState();
}

class _VocalAutoTuneModalState extends State<VocalAutoTuneModal> {
  bool _isAbBypassOriginalActive = false;
  String _activePresetId = 'natural';
  double _savedDryWetMix = 1.0;
  String? _processingTakeId;

  void _toggleAbBypass(TunerViewModel viewModel, AutoTuneConfigEntity config) {
    setState(() {
      if (!_isAbBypassOriginalActive) {
        _savedDryWetMix = config.leadVocalMix > 0.0 ? config.leadVocalMix : 1.0;
        _isAbBypassOriginalActive = true;
        viewModel.updateAutoTuneConfig(config.copyWith(leadVocalMix: 0.0));
      } else {
        _isAbBypassOriginalActive = false;
        viewModel.updateAutoTuneConfig(
          config.copyWith(leadVocalMix: _savedDryWetMix),
        );
      }
    });
  }

  void _selectPreset(
    TunerViewModel viewModel,
    String presetId,
    AutoTuneConfigEntity nextConfig,
  ) {
    setState(() {
      _activePresetId = presetId;
      _isAbBypassOriginalActive = false;
      if (nextConfig.leadVocalMix > 0.0) {
        _savedDryWetMix = nextConfig.leadVocalMix;
      }
    });
    viewModel.updateAutoTuneConfig(nextConfig);
  }

  void _handleLeadVocalMixChanged(
    TunerViewModel viewModel,
    AutoTuneConfigEntity config,
    double val,
  ) {
    if (val > 0.0 && _isAbBypassOriginalActive) {
      setState(() {
        _isAbBypassOriginalActive = false;
        _savedDryWetMix = val;
      });
    } else if (val > 0.0) {
      _savedDryWetMix = val;
    }
    viewModel.updateAutoTuneConfig(config.copyWith(leadVocalMix: val));
  }

  Future<void> _handleAutoTuneTake(
    TunerViewModel viewModel,
    TunnerThemePalette palette,
    PracticeTakeEntity take,
  ) async {
    if (_processingTakeId != null) return;
    setState(() => _processingTakeId = take.id);
    try {
      final tunedTake = await viewModel.applyAutoTuneToRecordingTake(take.id);
      if (!mounted) return;
      if (tunedTake != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Toma afinada creada: ${tunedTake.name}'),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo afinar la toma "${take.name}".'),
            backgroundColor: palette.errorPitchColor,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al afinar "${take.name}": $e'),
          backgroundColor: palette.errorPitchColor,
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingTakeId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<TunerViewModel>();
    final palette = context.select((TunerViewModel v) => v.currentPalette);
    final config = context.select((TunerViewModel v) => v.autoTuneConfig);
    final isEnabled = context.select((TunerViewModel v) => v.isAutoTuneActive);
    final evalResult = context.select(
      (TunerViewModel v) => v.lastAutoTuneResult,
    );
    final takes = context.select(
      (TunerViewModel v) => v.multiTrackSession.takes,
    );

    return StudioDropZoneOverlay(
      key: const Key('vocal_autotune_drop_zone'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      descriptor: StudioDropTargetDescriptor(
        targetId: 'vocal_autotune_modal',
        zone: StudioDropTargetZone.vocalAutotune,
        label: 'Vocal AutoTune & Formantes',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.mediaClip,
          StudioDragPayloadKind.tuningPreset,
        },
      ),
      onDrop: (payload, action, modifier) async {
        final result = await viewModel.handleVocalAutotuneDrop(
          payload,
          action,
          modifier,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return result;
      },
      child: Container(
        key: const Key('vocal_autotune_modal'),
        height: MediaQuery.of(context).size.height * 0.92,
        decoration: BoxDecoration(
          color: palette.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
            color: palette.staffLinesColor.withValues(alpha: 0.2),
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 20,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: palette.staffLinesColor.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            _buildHeader(context, palette),
            const SizedBox(height: 8),
            Divider(
              color: palette.staffLinesColor.withValues(alpha: 0.2),
              height: 1,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                children: [
                  _buildMasterSwitchCard(viewModel, palette, isEnabled),
                  const SizedBox(height: 10),
                  _buildAbBypassToggle(viewModel, palette, config),
                  const SizedBox(height: 14),
                  if (isEnabled) ...[
                    _buildTelemetryCard(palette, evalResult),
                    const SizedBox(height: 14),
                  ],
                  VocalAutoTunePresetsSection(
                    palette: palette,
                    config: config,
                    activePresetId: _activePresetId,
                    onSelectPreset: (id, nextConfig) =>
                        _selectPreset(viewModel, id, nextConfig),
                  ),
                  const SizedBox(height: 16),
                  VocalAutoTuneScaleSelectorCard(
                    viewModel: viewModel,
                    palette: palette,
                    config: config,
                  ),
                  const SizedBox(height: 16),
                  VocalAutoTuneDspParametersCard(
                    viewModel: viewModel,
                    palette: palette,
                    config: config,
                    onLeadVocalMixChanged: (val) =>
                        _handleLeadVocalMixChanged(viewModel, config, val),
                  ),
                  const SizedBox(height: 16),
                  VocalAutoTunePostProductionCard(
                    viewModel: viewModel,
                    palette: palette,
                    config: config,
                    takes: takes,
                    processingTakeId: _processingTakeId,
                    onAutoTuneTake: (take) =>
                        _handleAutoTuneTake(viewModel, palette, take),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAbBypassToggle(
    TunerViewModel viewModel,
    TunnerThemePalette palette,
    AutoTuneConfigEntity config,
  ) {
    final isOriginal = _isAbBypassOriginalActive;
    final accentColor = isOriginal
        ? palette.primaryAccent
        : palette.secondaryAccent;

    return SizedBox(
      width: double.infinity,
      child: ActionChip(
        key: const Key('btn_autotune_ab_bypass_toggle'),
        avatar: StudioIcon(
          isOriginal
              ? StudioIconId.modulePedagogy
              : StudioIconId.moduleAutotune,
          size: 16,
          color: accentColor,
          tintCustomAsset: true,
        ),
        label: Text(
          isOriginal
              ? 'A/B: ESCUCHANDO ORIGINAL (DRY)'
              : 'A/B: ESCUCHANDO AUTOTUNE (WET)',
          style: TextStyle(
            color: accentColor,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.4,
          ),
        ),
        backgroundColor: accentColor.withValues(alpha: 0.14),
        side: BorderSide(color: accentColor, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        onPressed: () => _toggleAbBypass(viewModel, config),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, TunnerThemePalette palette) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.secondaryAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: StudioIcon(
              StudioIconId.moduleSpectrogram,
              color: palette.secondaryAccent,
              size: 22,
              tintCustomAsset: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vocal AutoTune & Corrección Tonal',
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Afinación en tiempo real y post-procesamiento multitrack',
                  style: TextStyle(color: palette.textMutedColor, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('close_autotune_modal_btn'),
            icon: StudioIcon(
              StudioIconId.uiCloseConfirm,
              color: palette.textColor,
              tintCustomAsset: true,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterSwitchCard(
    TunerViewModel viewModel,
    TunnerThemePalette palette,
    bool isEnabled,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isEnabled
            ? palette.secondaryAccent.withValues(alpha: 0.12)
            : palette.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEnabled
              ? palette.secondaryAccent.withValues(alpha: 0.5)
              : palette.staffLinesColor.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Corrección en Tiempo Real',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Procesamiento continuo sobre el micrófono',
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
            ],
          ),
          Switch(
            key: const Key('autotune_master_toggle'),
            value: isEnabled,
            activeThumbColor: palette.secondaryAccent,
            onChanged: (_) => viewModel.toggleAutoTune(),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCard(
    TunnerThemePalette palette,
    ScaleQuantizationResult evalResult,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: evalResult.isVoiced
              ? palette.correctPitchColor.withValues(alpha: 0.5)
              : palette.staffLinesColor.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MONITOR DE AFINACIÓN VOCAL EN VIVO',
            style: TextStyle(
              color: palette.secondaryAccent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          if (evalResult.isVoiced) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nota Cuantizada',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      evalResult.targetNoteName,
                      style: TextStyle(
                        color: palette.correctPitchColor,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${evalResult.detectedFrequencyHz.toStringAsFixed(1)} Hz -> ${evalResult.targetFrequencyHz.toStringAsFixed(1)} Hz',
                      style: TextStyle(
                        color: palette.textColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Desviación: ${evalResult.centsDeviation >= 0 ? "+" : ""}${evalResult.centsDeviation.toStringAsFixed(1)} cents',
                      style: TextStyle(
                        color: evalResult.centsDeviation.abs() <= 10.0
                            ? palette.correctPitchColor
                            : palette.secondaryAccent,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'Factor TD-PSOLA: ${evalResult.pitchShiftRatio.toStringAsFixed(3)}x',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ] else ...[
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  'Emite sonido vocal para monitorizar la corrección acústica...',
                  style: TextStyle(
                    color: palette.textMutedColor,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
