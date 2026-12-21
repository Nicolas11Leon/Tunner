import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/i_audio_playback_service.dart';
import '../domain/multitrack_session_entity.dart';
import '../domain/practice_recording_entity.dart';

/// Delegado cohesivo para el estado y transporte de reproducción de tomas
/// de práctica y reporte explícito de errores de audio.
class PracticeRecorderPlaybackDelegate {
  final IAudioPlaybackService _playbackService;
  final void Function() _onNotify;
  final IStudioLogger _logger;

  bool isPlayingAudio = false;
  Duration playbackPosition = Duration.zero;
  Duration playbackDuration = Duration.zero;
  double playbackSpeed = 1.0;
  String? playbackError;

  PracticeRecorderPlaybackDelegate({
    required IAudioPlaybackService playbackService,
    required void Function() onNotify,
    required IStudioLogger logger,
  }) : _playbackService = playbackService,
       _onNotify = onNotify,
       _logger = logger;

  void updatePosition(Duration pos) {
    playbackPosition = pos;
  }

  void updateDuration(Duration dur) {
    playbackDuration = dur;
  }

  void markComplete() {
    isPlayingAudio = false;
    playbackPosition = Duration.zero;
    playbackError = null;
  }

  void clearError({bool notify = true}) {
    if (playbackError == null) return;
    playbackError = null;
    if (notify) {
      _onNotify();
    }
  }

  Future<void> _runGuard(
    String errorPrefix,
    Future<void> Function() action, {
    bool resetPlayingOnError = false,
  }) async {
    try {
      await action();
      playbackError = null;
    } catch (e, st) {
      if (resetPlayingOnError) {
        isPlayingAudio = false;
      }
      playbackError = '$errorPrefix: $e';
      _logger.warning(
        'PracticeRecorderController',
        playbackError!,
        error: e,
        stackTrace: st,
      );
    }
    _onNotify();
  }

  Future<void> _playPath({
    required String id,
    required String rawPath,
    required String label,
  }) async {
    final path = rawPath.trim();
    if (path.isEmpty) {
      if (isPlayingAudio) {
        await _playbackService.stop();
      }
      isPlayingAudio = false;
      playbackPosition = Duration.zero;
      playbackError = 'No existe un archivo de audio válido para reproducir.';
      _logger.warning(
        'PracticeRecorderController',
        'No existe archivo valido para reproducir $label $id.',
      );
      _onNotify();
      return;
    }

    await _runGuard('No se pudo reproducir $label', () async {
      await _playbackService.play(path);
      isPlayingAudio = true;
    }, resetPlayingOnError: true);
  }

  Future<void> playRecording(PracticeRecordingEntity recording) => _playPath(
    id: recording.id,
    rawPath: recording.filePath,
    label: 'la grabacion',
  );

  Future<void> playTake(PracticeTakeEntity take) =>
      _playPath(id: take.id, rawPath: take.filePath, label: 'la toma');

  Future<void> pause() =>
      _runGuard('No se pudo pausar la reproducción', () async {
        await _playbackService.pause();
        isPlayingAudio = false;
      }, resetPlayingOnError: true);

  Future<void> stop() =>
      _runGuard('No se pudo detener la reproducción', () async {
        await _playbackService.stop();
        isPlayingAudio = false;
        playbackPosition = Duration.zero;
      }, resetPlayingOnError: true);

  Future<void> seek(Duration position) =>
      _runGuard('No se pudo posicionar el audio', () async {
        await _playbackService.seek(position);
        playbackPosition = position;
      });

  Future<void> setSpeed(double speed) =>
      _runGuard('No se pudo cambiar la velocidad', () async {
        await _playbackService.setPlaybackRate(speed);
        playbackSpeed = speed;
      });
}
