import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../controllers/composition_workspace_controller.dart';

/// Live audio-to-score transcription bar and FFT audio drop target for the composition workspace.
class CompositionLiveTranscriptionBar extends StatelessWidget {
  final CompositionWorkspaceController ctrl;
  final StudioDesignTokens tokens;

  const CompositionLiveTranscriptionBar({
    super.key,
    required this.ctrl,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = ctrl.viewModel.isLiveTranscriptionActive;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 3.0),
      child: StudioDropZoneOverlay(
        key: const Key('sheet_music_transcription_fft_drop_zone'),
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        descriptor: StudioDropTargetDescriptor(
          targetId: 'sheet_music_transcription_fft',
          zone: StudioDropTargetZone.transcriptionFft,
          label: 'Transcripción Audio FFT',
          acceptedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.alexandriaSong,
          },
        ),
        onDrop: (payload, action, modifier) async {
          final result = await ctrl.viewModel.handleAudioTranscriptionDrop(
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.panelBackground,
            borderRadius: BorderRadius.circular(tokens.radiusMedium),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    StudioIcon(
                      isActive
                          ? StudioIconId.audioMicOn
                          : StudioIconId.audioMicOff,
                      color: isActive ? tokens.accentSuccess : tokens.textMuted,
                      size: 16,
                      tintCustomAsset: true,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isActive
                            ? 'Transcripción en vivo activa • ${ctrl.viewModel.noteName} (${ctrl.viewModel.frequency.toStringAsFixed(1)} Hz)'
                            : 'Transcripción de Audio en Pentagrama',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isActive
                              ? tokens.accentPrimary
                              : tokens.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ActionChip(
                    key: const Key('transcribe_audio_file_to_score_btn'),
                    avatar: StudioIcon(
                      StudioIconId.fileWavAudio,
                      size: 14,
                      color: tokens.accentPrimary,
                      tintCustomAsset: true,
                    ),
                    label: const Text('Transformar Archivo (MP3/WAV)'),
                    backgroundColor: tokens.inputSurface,
                    labelStyle: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(
                      color: tokens.accentPrimary.withValues(alpha: 0.45),
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: ctrl.onOpenLibraryModal,
                  ),
                  const SizedBox(width: 8),
                  Switch.adaptive(
                    value: isActive,
                    activeTrackColor: tokens.accentPrimary,
                    onChanged: (_) => ctrl.viewModel.toggleLiveTranscription(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
