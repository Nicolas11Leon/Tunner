import '../../logging/domain/i_studio_logger.dart';
import '../domain/i_studio_audio_channel.dart';
import '../domain/i_studio_audio_engine.dart';
import 'studio_audio_channel.dart';

/// Implementación oficial del motor central de salida de audio de Tunner Studio.
/// Administra un pool unificado de canales de audio nativos con asignación bajo demanda.
class StudioAudioEngine implements IStudioAudioEngine {
  /// Crea una instancia aislada del motor de salida de audio.
  StudioAudioEngine({IStudioLogger logger = const NoOpStudioLogger()})
    : _logger = logger;

  /// Alias explícito para entornos de prueba e inyección aislada.
  StudioAudioEngine.isolated({IStudioLogger logger = const NoOpStudioLogger()})
    : _logger = logger;

  final IStudioLogger _logger;

  final Map<String, StudioAudioChannel> _channels = {};

  @override
  IStudioAudioChannel getChannel(String channelId) {
    final normalizedId = channelId.trim().toLowerCase();
    final existing = _channels[normalizedId];
    if (existing != null && !existing.isDisposed) {
      return existing;
    }
    final fresh = StudioAudioChannel(channelId: normalizedId, logger: _logger);
    _channels[normalizedId] = fresh;
    return fresh;
  }

  @override
  Future<void> pauseAll() async {
    for (final channel in _channels.values) {
      if (channel.isPlaying) {
        await channel.pause();
      }
    }
  }

  @override
  Future<void> stopAll() async {
    for (final channel in _channels.values) {
      await channel.stop();
    }
  }

  @override
  Future<void> dispose() async {
    for (final channel in _channels.values) {
      await channel.dispose();
    }
    _channels.clear();
  }
}
