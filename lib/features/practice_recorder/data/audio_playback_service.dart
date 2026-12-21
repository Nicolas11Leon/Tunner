import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/studio_transport_status.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../domain/i_audio_playback_service.dart';

/// Implementación de infraestructura para la reproducción de tomas de práctica
/// conectada al motor canónico de audio central [IStudioAudioEngine].
class AudioPlaybackService implements IAudioPlaybackService {
  final IStudioAudioEngine _audioEngine;
  final IStudioAudioChannel _channel;
  final bool _ownsChannel;
  final bool _ownsAudioEngine;
  StreamSubscription<dynamic>? _stateSub;

  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();

  factory AudioPlaybackService({
    IStudioAudioEngine? audioEngine,
    AudioPlayer? player,
    AudioPlayer Function()? playerFactory,
    bool disablePlatformPlugin = false,
  }) {
    final ownsEngine = audioEngine == null;
    final resolvedEngine =
        audioEngine ??
        (disablePlatformPlugin
            ? MemoryStudioAudioEngine()
            : StudioAudioEngine());
    final useCustomChannel =
        player != null || (audioEngine == null && playerFactory != null);
    return AudioPlaybackService._(
      audioEngine: resolvedEngine,
      channel: useCustomChannel
          ? StudioAudioChannel(
              channelId: 'practice_take',
              injectedPlayer: player,
              playerFactory: playerFactory,
              disablePlatformPlugin: disablePlatformPlugin,
            )
          : resolvedEngine.getChannel('practice_take'),
      ownsChannel: useCustomChannel || ownsEngine,
      ownsAudioEngine: ownsEngine,
    );
  }

  AudioPlaybackService._({
    required IStudioAudioEngine audioEngine,
    required IStudioAudioChannel channel,
    required bool ownsChannel,
    required bool ownsAudioEngine,
  }) : _audioEngine = audioEngine,
       _channel = channel,
       _ownsChannel = ownsChannel,
       _ownsAudioEngine = ownsAudioEngine {
    _stateSub = _channel.stateStream.listen((state) {
      _positionController.add(Duration(milliseconds: state.currentPositionMs));
      _durationController.add(Duration(milliseconds: state.durationMs));
      if (state.isStopped && state.currentPositionMs == 0) {
        _completeController.add(null);
      }
    });
  }

  /// Indica si este servicio creó su propio motor de audio y por tanto lo
  /// libera en [dispose]. Es `false` cuando el motor fue inyectado.
  bool get ownsEngine => _ownsAudioEngine;

  /// Retorna la instancia del motor de audio central que reproduce las tomas de práctica.
  IStudioAudioEngine get audioEngine => _audioEngine;

  @override
  bool get isPlaying => _channel.isPlaying;

  @override
  Future<void> play(String filePath) async {
    await _channel.loadSource(
      filePath: filePath,
      loop: false,
      title: 'Practice Take',
    );
    await _channel.play();
    if (_channel.status == StudioTransportStatus.error) {
      throw StateError(
        'No se pudo reproducir el archivo de audio ($filePath).',
      );
    }
  }

  @override
  Future<void> pause() async {
    await _channel.pause();
  }

  @override
  Future<void> stop() async {
    await _channel.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _channel.seek(position);
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    await _channel.setPlaybackRate(rate);
  }

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Stream<Duration> get onDurationChanged => _durationController.stream;

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  void dispose() {
    unawaited(_stateSub?.cancel());
    unawaited(_positionController.close());
    unawaited(_durationController.close());
    unawaited(_completeController.close());
    if (_ownsChannel) {
      unawaited(_channel.dispose());
    } else {
      unawaited(_channel.stop());
    }
    if (_ownsAudioEngine) {
      unawaited(_audioEngine.dispose());
    }
  }
}
