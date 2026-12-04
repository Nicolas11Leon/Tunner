import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/i_studio_audio_channel.dart';
import '../domain/studio_audio_track_state.dart';
import '../domain/studio_transport_status.dart';

/// Implementación de infraestructura para un canal de audio individual con [AudioPlayer].
/// Garantiza transiciones de transporte deterministas e inmunidad absoluta a reanudaciones
/// accidentales durante la aplicación de curvas de fader y volumen.
class StudioAudioChannel implements IStudioAudioChannel {
  @override
  final String channelId;

  AudioPlayer? _playerInstance;
  final AudioPlayer? _injectedPlayer;
  final AudioPlayer Function()? _playerFactory;
  final bool _disablePlatformPlugin;
  final IStudioLogger _logger;
  bool _pluginUnavailable = false;

  bool _isUnavailablePluginError(Object error) {
    if (error is MissingPluginException || error is UnimplementedError) {
      return true;
    }
    if (error is FlutterError ||
        error is AssertionError ||
        error is StateError) {
      final msg = error.toString();
      return msg.contains('Binding') ||
          msg.contains('MissingPluginException') ||
          msg.contains('defaultBinaryMessenger');
    }
    return false;
  }

  void _markPluginUnavailable(Object error, [StackTrace? stackTrace]) {
    if (_pluginUnavailable) return;
    _pluginUnavailable = true;
    _playerInstance = null;
    _logger.warning(
      'StudioAudioChannel',
      '[$channelId] Canal nativo de audioplayers no disponible; operando sin plugin: $error',
      error: error,
      stackTrace: stackTrace,
    );
  }

  bool _hasServicesBinding() {
    try {
      ServicesBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  AudioPlayer? get _player {
    if (_injectedPlayer != null) return _injectedPlayer;
    if (_disablePlatformPlugin || _pluginUnavailable) return null;
    final existing = _playerInstance;
    if (existing != null) return existing;
    if (!_hasServicesBinding() && _playerFactory == null) {
      _markPluginUnavailable(
        StateError('ServicesBinding has not yet been initialized'),
      );
      return null;
    }
    try {
      final created = _playerFactory != null ? _playerFactory() : AudioPlayer();
      if (_playerFactory == null) {
        unawaited(
          created
              .setReleaseMode(_isLooping ? ReleaseMode.loop : ReleaseMode.stop)
              .catchError((Object error, StackTrace stackTrace) {
                if (_isUnavailablePluginError(error)) {
                  _markPluginUnavailable(error, stackTrace);
                } else {
                  _logger.warning(
                    'StudioAudioChannel',
                    '[$channelId] Error inicializando AudioPlayer: $error',
                    error: error,
                    stackTrace: stackTrace,
                  );
                }
              }),
        );
      }
      return _playerInstance = created;
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
        return null;
      }
      rethrow;
    }
  }

  StudioTransportStatus _status = StudioTransportStatus.stopped;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;
  double _volume = 1.0;
  double _playbackRate = 1.0;
  bool _isLooping = false;
  String? _sourceTitle;

  String? _loadedFilePath;
  Uint8List? _loadedBytes;

  final StreamController<StudioAudioTrackState> _stateController =
      StreamController<StudioAudioTrackState>.broadcast();

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  double? _queuedVolume;
  bool _isProcessingVolume = false;
  bool _isStartingPlayback = false;
  bool _isDisposed = false;

  static String? _detectBytesMimeType(Uint8List bytes, String? title) {
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45) {
      return 'audio/wav';
    }
    if (bytes.length >= 3 &&
        ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
            (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0))) {
      return 'audio/mpeg';
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return 'audio/flac';
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return 'audio/ogg';
    }
    final lower = title?.toLowerCase() ?? '';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    return null;
  }

  StudioAudioChannel({
    required this.channelId,
    AudioPlayer? injectedPlayer,
    AudioPlayer Function()? playerFactory,
    bool disablePlatformPlugin = false,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _injectedPlayer = injectedPlayer,
       _playerFactory = playerFactory,
       _disablePlatformPlugin = disablePlatformPlugin,
       _logger = logger {
    _initPlayerListeners();
  }

  void _initPlayerListeners() {
    final p = _player;
    if (p == null) return;

    try {
      _positionSub = p.onPositionChanged.listen(
        (pos) {
          _currentPosition = pos;
          _emitState();
        },
        onError: (Object e, StackTrace st) {
          if (_isUnavailablePluginError(e)) {
            _markPluginUnavailable(e, st);
          }
        },
      );

      _durationSub = p.onDurationChanged.listen(
        (dur) {
          _totalDuration = dur;
          _emitState();
        },
        onError: (Object e, StackTrace st) {
          if (_isUnavailablePluginError(e)) {
            _markPluginUnavailable(e, st);
          }
        },
      );

      _completeSub = p.onPlayerComplete.listen(
        (_) {
          if (!_isLooping) {
            _status = StudioTransportStatus.stopped;
            _currentPosition = Duration.zero;
            _emitState();
          }
        },
        onError: (Object e, StackTrace st) {
          if (_isUnavailablePluginError(e)) {
            _markPluginUnavailable(e, st);
          }
        },
      );
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        rethrow;
      }
    }
  }

  void _emitState() {
    if (_stateController.isClosed) return;
    _stateController.add(
      StudioAudioTrackState(
        channelId: channelId,
        status: _status,
        currentPositionMs: _currentPosition.inMilliseconds,
        durationMs: _totalDuration.inMilliseconds,
        volume: _volume,
        playbackRate: _playbackRate,
        isLooping: _isLooping,
        sourceTitle: _sourceTitle,
      ),
    );
  }

  @override
  StudioTransportStatus get status => _status;

  @override
  bool get isPlaying => _status == StudioTransportStatus.playing;

  @override
  bool get isPaused => _status == StudioTransportStatus.paused;

  @override
  bool get isDisposed => _isDisposed;

  @override
  Duration get currentPosition => _currentPosition;

  @override
  double get volume => _volume;

  @override
  double get playbackRate => _playbackRate;

  @override
  Stream<StudioAudioTrackState> get stateStream => _stateController.stream;

  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) async {
    _loadedFilePath = filePath;
    _loadedBytes = bytes;
    _isLooping = loop;
    _sourceTitle = title;
    _status = StudioTransportStatus.stopped;
    _currentPosition = Duration.zero;

    final p = _player;
    if (p == null) {
      _emitState();
      return;
    }

    try {
      await p.stop();
      await p.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);

      if (filePath != null && filePath.isNotEmpty) {
        await p.setSource(DeviceFileSource(filePath));
      } else if (bytes != null && bytes.isNotEmpty) {
        await p.setSource(
          BytesSource(bytes, mimeType: _detectBytesMimeType(bytes, title)),
        );
      }
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning(
          'StudioAudioChannel',
          '[$channelId] Error cargando fuente: $e',
        );
      }
    }
    _emitState();
  }

  @override
  Future<void> play() async {
    final p = _player;
    final wasPaused = _status == StudioTransportStatus.paused;

    // Actualización síncrona inmediata en el modelo de transporte
    _status = StudioTransportStatus.playing;
    _emitState();

    if (p == null) return;

    _isStartingPlayback = true;
    try {
      await p.setReleaseMode(_isLooping ? ReleaseMode.loop : ReleaseMode.stop);

      if (wasPaused) {
        // Reanudación fiel desde la posición en pausa sin rebobinar al inicio
        await p.resume();
      } else {
        // Iniciar desde fuente cargada
        if (_loadedFilePath != null && _loadedFilePath!.isNotEmpty) {
          await p.play(DeviceFileSource(_loadedFilePath!));
        } else if (_loadedBytes != null && _loadedBytes!.isNotEmpty) {
          await p.play(
            BytesSource(
              _loadedBytes!,
              mimeType: _detectBytesMimeType(_loadedBytes!, _sourceTitle),
            ),
          );
        } else {
          await p.resume();
        }
      }

      // Restaura el volumen efectivo de reproducción
      final effVol = _volume <= 0.001 ? 0.0001 : _volume;
      await p.setVolume(effVol.clamp(0.0, 1.0));
      await p.setPlaybackRate(_playbackRate.clamp(0.5, 2.0));
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning('StudioAudioChannel', '[$channelId] Error en play: $e');
        _status = StudioTransportStatus.error;
        _emitState();
      }
    } finally {
      _isStartingPlayback = false;
    }
  }

  @override
  Future<void> pause() async {
    // REGLA CARDINAL: Marcado síncrono e inmediato como pausado ANTES de cualquier await.
    // Esto garantiza que cualquier llamada concurrente a setVolume o sincronización de UI
    // sepa instantáneamente que el canal está en pausa determinista.
    _status = StudioTransportStatus.paused;
    _emitState();

    final p = _player;
    if (p == null) return;

    try {
      await p.pause();
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning(
          'StudioAudioChannel',
          '[$channelId] Error en pause: $e',
        );
      }
    }
  }

  @override
  Future<void> stop() async {
    _status = StudioTransportStatus.stopped;
    _currentPosition = Duration.zero;
    _emitState();

    final p = _player;
    if (p == null) return;

    try {
      await p.stop();
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning('StudioAudioChannel', '[$channelId] Error en stop: $e');
      }
    }
  }

  @override
  Future<void> seek(Duration position) async {
    _currentPosition = position;
    _emitState();

    final p = _player;
    if (p == null) return;

    try {
      await p.seek(position);
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning('StudioAudioChannel', '[$channelId] Error en seek: $e');
      }
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    _queuedVolume = _volume;

    if (_isProcessingVolume) return;
    _isProcessingVolume = true;

    final p = _player;
    if (p == null) {
      _isProcessingVolume = false;
      return;
    }

    while (_queuedVolume != null) {
      final target = _queuedVolume!;
      _queuedVolume = null;

      try {
        // En Linux GStreamer, si está reproduciendo activamente y target es 0,
        // usamos 0.0001 (-80 dBFS) para que no congele el sink.
        // Pero si el estado del canal está en PAUSA o STOPPED, se aplica target directamente.
        final effectiveVol =
            (_status == StudioTransportStatus.playing && target <= 0.001)
            ? 0.0001
            : target;

        await p.setVolume(effectiveVol.clamp(0.0, 1.0));

        // REGLA CARDINAL: Si el canal está en pausa o detenido, o si play() está arrancando
        // la fuente de audio, NUNCA ejecutar resume() prematuro.
        if (target > 0.005 &&
            _status == StudioTransportStatus.playing &&
            !_isStartingPlayback) {
          final state = p.state;
          if (state != PlayerState.playing) {
            try {
              await p.resume();
            } catch (e, st) {
              _logger.warning(
                'StudioAudioChannel',
                '[$channelId] resume() fallo, recargando fuente de audio: $e',
                error: e,
                stackTrace: st,
              );
              if (_loadedFilePath != null && _loadedFilePath!.isNotEmpty) {
                await p.play(DeviceFileSource(_loadedFilePath!));
              } else if (_loadedBytes != null && _loadedBytes!.isNotEmpty) {
                await p.play(BytesSource(_loadedBytes!, mimeType: 'audio/wav'));
              }
            }
          }
        }
      } catch (e, st) {
        if (_isUnavailablePluginError(e)) {
          _markPluginUnavailable(e, st);
          _queuedVolume = null;
          break;
        }
        _logger.warning(
          'StudioAudioChannel',
          '[$channelId] Error en setVolume: $e',
        );
      }
    }

    _isProcessingVolume = false;
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    _playbackRate = rate.clamp(0.5, 2.0);
    _emitState();

    final p = _player;
    if (p == null) return;

    try {
      await p.setPlaybackRate(_playbackRate);
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning(
          'StudioAudioChannel',
          '[$channelId] Error en setPlaybackRate: $e',
        );
      }
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    try {
      await _positionSub?.cancel();
      _positionSub = null;
      await _durationSub?.cancel();
      _durationSub = null;
      await _completeSub?.cancel();
      _completeSub = null;

      final p = _playerInstance ?? _injectedPlayer;
      if (p != null) {
        try {
          await p.stop();
          await p.dispose();
        } catch (e, st) {
          if (_isUnavailablePluginError(e)) {
            _markPluginUnavailable(e, st);
          } else {
            _logger.warning(
              'StudioAudioChannel',
              '[$channelId] Error al liberar reproductor: $e',
            );
          }
        }
      }
    } catch (e) {
      _logger.warning(
        'StudioAudioChannel',
        '[$channelId] Error al liberar recursos: $e',
      );
    } finally {
      _playerInstance = null;
      _status = StudioTransportStatus.stopped;
      if (!_stateController.isClosed) {
        await _stateController.close();
      }
    }
  }
}
