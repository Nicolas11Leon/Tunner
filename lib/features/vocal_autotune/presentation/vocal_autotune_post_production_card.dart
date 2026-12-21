import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../tuner_viewmodel.dart';
import '../domain/autotune_config_entity.dart';

/// Tarjeta de post-producción multitrack para audicionar, afinar en disco
/// o convertir a pentagrama las tomas grabadas.
class VocalAutoTunePostProductionCard extends StatelessWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final AutoTuneConfigEntity config;
  final List<PracticeTakeEntity> takes;
  final String? processingTakeId;
  final Future<void> Function(PracticeTakeEntity take) onAutoTuneTake;

  const VocalAutoTunePostProductionCard({
    super.key,
    required this.viewModel,
    required this.palette,
    required this.config,
    required this.takes,
    required this.processingTakeId,
    required this.onAutoTuneTake,
  });

  @override
  Widget build(BuildContext context) {
    final isAnyTakeProcessing = processingTakeId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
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
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.fileWavAudio,
                    color: palette.primaryAccent,
                    size: 18,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'POST-PRODUCCIÓN MULTITRACK',
                    style: TextStyle(
                      color: palette.primaryAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Aplica AutoTune a las tomas grabadas en la consola para afinarlas antes de exportar stems o mezclar.',
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
              const SizedBox(height: 12),
              if (takes.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.staffBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      'No hay tomas grabadas en la sesión multitrack actual.',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                ...takes.map((take) {
                  final isProcessingThisTake = processingTakeId == take.id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.staffBackground,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: palette.staffLinesColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                take.name,
                                style: TextStyle(
                                  color: palette.textColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${take.duration.inSeconds}s • ${take.pitchTrack.length} muestras',
                                style: TextStyle(
                                  color: palette.textMutedColor,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: Key('play_take_btn_${take.id}'),
                          icon: StudioIcon(
                            viewModel.isPlayingAudio
                                ? StudioIconId.transportPause
                                : StudioIconId.transportPlay,
                            color: palette.primaryAccent,
                            size: 24,
                            tintCustomAsset: true,
                          ),
                          tooltip: viewModel.isPlayingAudio
                              ? 'Pausar Audición'
                              : 'Escuchar Toma',
                          onPressed: () {
                            if (viewModel.isPlayingAudio) {
                              unawaited(
                                viewModel.stopActiveRecordingPlayback(),
                              );
                            } else {
                              unawaited(viewModel.playTakeAudio(take));
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton.icon(
                          key: Key('autotune_take_btn_${take.id}'),
                          onPressed: isAnyTakeProcessing
                              ? null
                              : () => unawaited(onAutoTuneTake(take)),
                          icon: isProcessingThisTake
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      palette.secondaryAccent,
                                    ),
                                  ),
                                )
                              : const StudioIcon(
                                  StudioIconId.moduleAutotune,
                                  size: 14,
                                  tintCustomAsset: true,
                                ),
                          label: Text(
                            isProcessingThisTake ? 'Afinando...' : 'Afinar',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.secondaryAccent,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton.icon(
                          key: Key('vocal_to_score_btn_${take.id}'),
                          onPressed: () {
                            final result = viewModel
                                .convertActiveRecordingToScorePackage(
                                  takeId: take.id,
                                  preferCorrectedPitch: true,
                                );
                            Navigator.of(context).pop();
                            if (result != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Partitura creada desde ${take.name} (${result.totalNotes} notas).',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          icon: const StudioIcon(
                            StudioIconId.moduleScoreSheet,
                            size: 14,
                            tintCustomAsset: true,
                          ),
                          label: const Text('Pentagrama'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.cardBackground,
                            foregroundColor: palette.primaryAccent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                            side: BorderSide(
                              color: palette.primaryAccent.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const Key('snap_active_score_to_scale_btn'),
            onPressed: () {
              viewModel.snapActiveScoreToScale();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Partitura alineada a la escala ${config.scaleType.displayName}.',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            icon: const StudioIcon(
              StudioIconId.moduleTuner,
              size: 16,
              tintCustomAsset: true,
            ),
            label: Text(
              'Alinear Partitura a ${config.scaleType.displayName} (Melodyne Snap)',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.primaryAccent,
              side: BorderSide(
                color: palette.primaryAccent.withValues(alpha: 0.6),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
