import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_file_streaming_audio_channel.dart';
import '../../../core/audio/domain/studio_audio_track_state.dart';
import '../../../core/audio/domain/studio_transport_status.dart';
import 'native_audio_engine_ffi.dart';

/// File stream channel backed by DSP-13A's bounded native ring and decoder worker.
class NativeFileStreamAudioChannel
    implements IStudioAudioChannel, IStudioFileStreamingAudioChannel {
  @override
  final String channelId;
  final NativeAudioEngineFfi _engine;
  final int _trackIndex;
  final void Function()? _ensureDuplexStarted;
  final StreamController<StudioAudioTrackState> _states =
      StreamController<StudioAudioTrackState>.broadcast();
  StudioTransportStatus _status = StudioTransportStatus.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 1;
  double _playbackRate = 1;
  bool _loop = false;
  bool _disposed = false;
  bool _streamStarted = false;
  String? _filePath;
  String? _title;
  Timer? _positionTimer;

  /// 33 ms yields approximately 30 UI position updates per second.
  static const Duration _positionUpdateInterval = Duration(milliseconds: 33);

  /// -120 dB corresponds to a linear amplitude floor of 10^-6.
  static const double _silenceGainDb = -120.0;

  NativeFileStreamAudioChannel({
    required this.channelId,
    required NativeAudioEngineFfi engine,
    required int trackIndex,
    void Function()? ensureDuplexStarted,
  }) : _engine = engine,
       _trackIndex = trackIndex,
       _ensureDuplexStarted = ensureDuplexStarted;

  @override
  StudioTransportStatus get status => _status;
  @override
  bool get isPlaying => _status == StudioTransportStatus.playing;
  @override
  bool get isPaused => _status == StudioTransportStatus.paused;
  @override
  Duration get currentPosition => _position;
  @override
  double get volume => _volume;
  @override
  double get playbackRate => _playbackRate;
  @override
  bool get isDisposed => _disposed;
  @override
  Stream<StudioAudioTrackState> get stateStream => _states.stream;

  @override
  Future<void> loadFileStreamSource({
    required String filePath,
    bool loop = false,
    String? title,
    Duration? duration,
  }) async {
    _ensureActive();
    await _stopStream();
    if (!_engine.isNativeAvailable || !_engine.hasMiniaudio) {
      throw StateError('El decoder nativo DSP-13A no está disponible.');
    }
    if (!await File(filePath).exists()) {
      throw FileSystemException('El archivo de audio no existe.', filePath);
    }
    _filePath = filePath;
    _title = title;
    _loop = loop;
    _position = Duration.zero;
    _duration = duration ?? Duration.zero;
    _status = StudioTransportStatus.stopped;
    _startStream();
    _emit();
  }

  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) => throw UnsupportedError(
    'Este canal solo acepta loadFileStreamSource para evitar cargar audio completo.',
  );

  @override
  Future<void> play() async {
    _ensureActive();
    if (_filePath == null) throw StateError('No hay un archivo cargado.');
    if (!_streamStarted) {
      if (_duration == Duration.zero || _position >= _duration) {
        _position = Duration.zero;
      }
      _startStream();
    }
    _ensureDuplexStarted?.call();
    _engine.setTrackMute(_trackIndex, false);
    _engine.setTrackPaused(_trackIndex, false);
    _status = StudioTransportStatus.playing;
    _positionTimer?.cancel();
    _positionTimer = Timer.periodic(_positionUpdateInterval, (_) {
      final streamState = _engine.fileStreamState(_trackIndex);
      if (streamState == NativeFileStreamState.error) {
        _status = StudioTransportStatus.error;
        _engine.setTrackMute(_trackIndex, true);
        _positionTimer?.cancel();
        unawaited(_stopStream());
      } else if (streamState == NativeFileStreamState.eof &&
          !_loop &&
          (_duration == Duration.zero || _position >= _duration)) {
        _status = StudioTransportStatus.stopped;
        if (_duration > Duration.zero) _position = _duration;
        _positionTimer?.cancel();
        unawaited(_stopStream());
      } else {
        _position += _positionUpdateInterval;
        if (_loop && _duration > Duration.zero && _position >= _duration) {
          _position -= _duration;
        } else if (_duration > Duration.zero && _position > _duration) {
          _position = _duration;
        }
      }
      _emit();
    });
    _emit();
  }

  @override
  Future<void> pause() async {
    _ensureActive();
    if (!_streamStarted) return;
    _engine.setTrackPaused(_trackIndex, true);
    _status = StudioTransportStatus.paused;
    _positionTimer?.cancel();
    _emit();
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    await _stopStream();
    _position = Duration.zero;
    _status = StudioTransportStatus.stopped;
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {
    _ensureActive();
    final target = position < Duration.zero ? Duration.zero : position;
    _position = target;
    if (_streamStarted) {
      final frame =
          ((target.inMicroseconds / Duration.microsecondsPerSecond) *
                  _engine.sampleRate)
              .round();
      final result = _engine.seekFileStream(_trackIndex, frame);
      if (result != 0) throw StateError('DSP-13A rechazó seek (rc=$result).');
    }
    _emit();
  }

  @override
  Future<void> setVolume(double volume) async {
    _ensureActive();
    _volume = volume.clamp(0.0, 1.0);
    final gainDb = _volume <= 0
        ? _silenceGainDb
        : 20.0 * math.log(_volume) / math.ln10;
    _engine.setTrackGainDb(_trackIndex, gainDb);
    _emit();
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    _ensureActive();
    if (rate != 1.0) {
      throw UnsupportedError(
        'El stream DSP-13A aún no admite cambio de velocidad.',
      );
    }
    _playbackRate = rate;
    _emit();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await _stopStream();
    _disposed = true;
    await _states.close();
  }

  void _startStream() {
    final path = _filePath;
    if (path == null) throw StateError('No hay una ruta local cargada.');
    final result = _engine.startFileStream(_trackIndex, path);
    if (result != 0) {
      throw StateError('No se pudo iniciar DSP-13A (rc=$result).');
    }
    _engine.setFileStreamLoop(_trackIndex, _loop);
    _engine.setTrackGainDb(
      _trackIndex,
      _volume <= 0 ? _silenceGainDb : 20.0 * math.log(_volume) / math.ln10,
    );
    _engine.setTrackPaused(_trackIndex, true);
    _engine.setTrackMute(_trackIndex, false);
    _streamStarted = true;
  }

  Future<void> _stopStream() async {
    _positionTimer?.cancel();
    _positionTimer = null;
    if (_streamStarted) {
      _engine.setTrackPaused(_trackIndex, true);
      _engine.setTrackMute(_trackIndex, true);
      _engine.stopFileStream(_trackIndex);
      _streamStarted = false;
    }
  }

  void _ensureActive() {
    if (_disposed) throw StateError('El canal de audio ya fue liberado.');
  }

  void _emit() {
    if (_states.isClosed) return;
    _states.add(
      StudioAudioTrackState(
        channelId: channelId,
        status: _status,
        currentPositionMs: _position.inMilliseconds,
        durationMs: _duration.inMilliseconds,
        volume: _volume,
        playbackRate: _playbackRate,
        isLooping: _loop,
        sourceTitle: _title,
      ),
    );
  }
}
