import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/dj_session_cue_sheet.dart';
import '../dj_console_view_model.dart';

/// Compact live session recording controls (REC/STOP, PAUSE/RESUME, CUE marker,
/// format selector, and 24-bit WAV + .cue export).
class DjSessionRecorderControls extends StatelessWidget {
  final DjConsoleViewModel viewModel;
  final StudioDesignTokens tokens;
  final bool autoSaveOnStop;
  final bool compact;

  const DjSessionRecorderControls({
    super.key,
    required this.viewModel,
    required this.tokens,
    this.autoSaveOnStop = false,
    this.compact = false,
  });

  Future<void> _exportSession(BuildContext context) async {
    final duration = viewModel.recorder.durationSeconds;
    final markers = viewModel.recorder.cueMarkers.length;
    final formatLabel = viewModel.recorder.format.label;
    final filename = 'dj_mix_${DateTime.now().millisecondsSinceEpoch}.wav';
    final saved = await viewModel.saveRecordingToDisk(
      filename,
      includeCueSheet: true,
    );
    if (!context.mounted) return;
    final cueName = DjSessionCueSheet.companionCuePath(filename);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Sesion guardada: $filename + $cueName ($formatLabel, ${duration}s, $markers pistas)'
              : 'No hay audio grabado para exportar.',
        ),
        backgroundColor: saved ? tokens.accentSuccess : tokens.statusError,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recorder = viewModel.recorder;
    final isRecording = recorder.isRecording;
    final isPaused = recorder.isPaused;
    final markerCount = recorder.cueMarkers.length;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isRecording)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: 'Formato de grabacion sin perdida',
              child: OutlinedButton(
                key: const Key('toggle_recording_format_btn'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  side: BorderSide(color: tokens.borderSubtle),
                ),
                onPressed: () {
                  final next =
                      recorder.format == DjSessionRecordingFormat.wav24Bit
                      ? DjSessionRecordingFormat.wav16Bit
                      : DjSessionRecordingFormat.wav24Bit;
                  viewModel.setRecordingFormat(next);
                },
                child: Text(
                  recorder.format == DjSessionRecordingFormat.wav24Bit
                      ? '24b'
                      : '16b',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ElevatedButton.icon(
          key: const Key('toggle_live_recording_btn'),
          icon: StudioIcon(
            isRecording
                ? StudioIconId.transportStop
                : StudioIconId.transportRecord,
            size: compact ? 14 : 16,
            tintCustomAsset: true,
            color: isRecording ? Colors.white : tokens.statusError,
          ),
          label: Text(
            isRecording
                ? (isPaused
                      ? 'PAUSA ${recorder.durationSeconds}s'
                      : 'REC ${recorder.durationSeconds}s')
                : (compact ? 'GRABAR' : 'REC'),
            style: TextStyle(
              fontSize: compact ? 10 : 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: isRecording
                ? (isPaused ? Colors.amber.shade700 : tokens.statusError)
                : (compact ? tokens.elevatedSurface : tokens.inputSurface),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: Size.zero,
          ),
          onPressed: () async {
            if (isRecording) {
              final duration = recorder.durationSeconds;
              final bytes = viewModel.stopRecording();
              if (autoSaveOnStop) {
                await _exportSession(context);
              } else {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Grabacion finalizada: ${duration}s (${bytes?.lengthInBytes ?? 0} bytes ${recorder.format.label}, $markerCount cues)',
                    ),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            } else {
              viewModel.startRecording();
            }
          },
        ),
        if (isRecording) ...[
          const SizedBox(width: 4),
          IconButton(
            key: const Key('pause_resume_recording_btn'),
            tooltip: isPaused ? 'Reanudar grabacion' : 'Pausar grabacion',
            icon: StudioIcon(
              isPaused
                  ? StudioIconId.transportPlay
                  : StudioIconId.transportPause,
              size: 16,
              color: Colors.white,
            ),
            style: IconButton.styleFrom(
              backgroundColor: tokens.elevatedSurface,
              padding: const EdgeInsets.all(6),
              minimumSize: Size.zero,
            ),
            onPressed: viewModel.togglePauseRecording,
          ),
          const SizedBox(width: 4),
          OutlinedButton(
            key: const Key('add_recording_cue_marker_btn'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              side: BorderSide(color: tokens.accentPrimary),
            ),
            onPressed: () => viewModel.addRecordingCueMarker(),
            child: Text(
              'CUE ($markerCount)',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        ] else if (recorder.hasRecordedAudio) ...[
          const SizedBox(width: 4),
          OutlinedButton(
            key: const Key('export_recording_session_btn'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              side: BorderSide(color: tokens.accentSuccess),
            ),
            onPressed: () => _exportSession(context),
            child: Text(
              'EXPORT WAV+CUE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: tokens.accentSuccess,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
