import '../../../core/audio/domain/i_native_audio_engine_port.dart';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/studio_audio_track_state.dart';
import '../../../core/audio/domain/studio_transport_status.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import 'native_audio_engine_ffi.dart';
import 'native_sequencer_ffi.dart';

/// Canal de audio respaldado por el grafo pull nativo [NativeAudioEngineFfi].
///
/// Reemplaza `audioplayers` y `BytesSource` en tiempo real decodificando buffers
/// WAV directamente en memoria RAM mediante [OfflineWavDecoder] sin crear archivos
/// temporales ni depender de canales de plataforma.
class NativeStudioAudioChannel implements IStudioAudioChannel {
  @override
  final String channelId;

  final NativeAudioEngineFfi _nativeEngine;
  final int _trackIndex;
  final int _clipCategory;
  final void Function()? _ensureDuplexStarted;
  final bool Function()? _isHardwareOutputUnavailable;
  final IAudioTranscoderPort? _audioTranscoder;
  final IStudioAudioChannel Function()? _fallbackChannelFactory;
  final IStudioLogger _logger;

  StudioTransportStatus _status = StudioTransportStatus.stopped;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;
  double _volume = 1.0;
  double _playbackRate = 1.0;
  bool _isLooping = false;
  String? _sourceTitle;
  bool _isDisposed = false;
  bool _usingFallback = false;
  IStudioAudioChannel? _fallbackChannel;
  String? _lastFilePath;
  Uint8List? _lastRawBytes;

  Float32List? _decodedLeft;
  Float32List? _decodedRight;
  int _decodedSampleRate = 48000;
  int _decodedFrames = 0;
  int _activeSlotId = -1;
  Timer? _positionPollTimer;

  void _startPositionPollTimer() {
    _positionPollTimer?.cancel();
    if (!_nativeEngine.isNativeAvailable || _usingFallback) return;
    _positionPollTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      _pollNativePlayback();
    });
  }

  void _stopPositionPollTimer() {
    _positionPollTimer?.cancel();
    _positionPollTimer = null;
  }

  void _pollNativePlayback() {
    if (_isDisposed ||
        _status != StudioTransportStatus.playing ||
        _usingFallback ||
        _activeSlotId < 0) {
      _stopPositionPollTimer();
      return;
    }

    final active = _nativeEngine.isClipSlotActive(_activeSlotId);
    final clipState = _nativeEngine.getClipState(_activeSlotId);
    final playheadPos = _nativeEngine.getClipPlayhead(_activeSlotId);

    if (_decodedSampleRate > 0 && _decodedFrames > 0) {
      final frameClamped = playheadPos.clamp(0.0, _decodedFrames.toDouble());
      final micros = ((frameClamped / _decodedSampleRate) * 1000000.0).round();
      _currentPosition = Duration(microseconds: micros);
      if (_totalDuration > Duration.zero && _currentPosition > _totalDuration) {
        _currentPosition = _totalDuration;
      }
    }

    bool finished = !active || clipState == 4; // 4 = TUNNER_CLIP_FINISHED
    if (_totalDuration > Duration.zero &&
        _currentPosition >= _totalDuration &&
        !_isLooping) {
      finished = true;
    }

    if (finished) {
      _stopPositionPollTimer();
      if (!_isLooping) {
        _status = StudioTransportStatus.stopped;
        _currentPosition = Duration.zero;
        _activeSlotId = -1;
      }
      _emitState();
    } else {
      _emitState();
    }
  }

  final StreamController<StudioAudioTrackState> _stateController =
      StreamController<StudioAudioTrackState>.broadcast();

  NativeStudioAudioChannel({
    required this.channelId,
    required NativeAudioEngineFfi nativeEngine,
    required int trackIndex,
    required int clipCategory,
    void Function()? ensureDuplexStarted,
    bool Function()? isHardwareOutputUnavailable,
    IAudioTranscoderPort? audioTranscoder,
    IStudioAudioChannel Function()? fallbackChannelFactory,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _nativeEngine = nativeEngine,
       _trackIndex = trackIndex,
       _clipCategory = clipCategory,
       _ensureDuplexStarted = ensureDuplexStarted,
       _isHardwareOutputUnavailable = isHardwareOutputUnavailable,
       _audioTranscoder = audioTranscoder,
       _fallbackChannelFactory = fallbackChannelFactory,
       _logger = logger;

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

  /// Sincroniza el estado observable del canal cuando un coordinador nativo
  /// externo (como [AudioSynthesizerService]) dispara audio en su misma pista.
  void syncExternalPlayback({
    required bool playing,
    bool loop = false,
    String? title,
    double? volume,
    int? activeSlotId,
  }) {
    if (_isDisposed) return;
    if (volume != null) {
      _volume = volume.clamp(0.0, 1.0);
    }
    _isLooping = loop;
    if (title != null) {
      _sourceTitle = title;
    }
    if (activeSlotId != null) {
      _activeSlotId = activeSlotId;
    }
    _status = playing
        ? StudioTransportStatus.playing
        : StudioTransportStatus.stopped;
    if (!playing) {
      _currentPosition = Duration.zero;
      _activeSlotId = -1;
    }
    _emitState();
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

  /// Bandera estática inyectable para pruebas unitarias y de widgets (FakeAsync),
  /// donde `Isolate.run` no progresa. Evitar variables de entorno de test en lib/.
  static bool runInIsolate = true;

  Future<void> _decodeWavIntoRam(Uint8List wavBytes) async {
    _decodedLeft = null;
    _decodedRight = null;
    _decodedFrames = 0;
    _totalDuration = Duration.zero;
    if (wavBytes.length < 44) return;

    try {
      final DecodedWavAudio decoded;
      if (runInIsolate) {
        decoded = await Isolate.run(() => OfflineWavDecoder.decode(wavBytes));
      } else {
        decoded = OfflineWavDecoder.decode(wavBytes);
      }
      if (decoded.frameCount <= 0) return;
      _decodedSampleRate = decoded.sampleRate;
      _decodedFrames = decoded.frameCount;
      _totalDuration = Duration(
        milliseconds: (decoded.durationSeconds * 1000.0).round(),
      );

      final ch0 = decoded.channelSamples.first;
      final left = Float32List(decoded.frameCount);
      for (int i = 0; i < decoded.frameCount; i++) {
        left[i] = ch0[i];
      }
      _decodedLeft = left;

      if (decoded.channelSamples.length > 1) {
        final ch1 = decoded.channelSamples[1];
        final right = Float32List(decoded.frameCount);
        for (int i = 0; i < decoded.frameCount; i++) {
          right[i] = ch1[i];
        }
        _decodedRight = right;
      } else {
        _decodedRight = left;
      }
    } catch (e, st) {
      _logger.warning(
        'NativeStudioAudioChannel',
        '[$channelId] Buffer no decodificable como WAV PCM: $e',
        error: e,
        stackTrace: st,
      );
    }
  }

  IStudioAudioChannel _ensureFallbackChannel() => _fallbackChannel ??=
      _fallbackChannelFactory?.call() ??
      StudioAudioChannel(channelId: channelId, logger: _logger);

  static String? _inferCompressedExtension(
    String? filePath,
    String? title,
    Uint8List? bytes,
  ) {
    for (final candidate in [filePath, title]) {
      if (candidate != null && candidate.contains('.')) {
        final ext = candidate.split('.').last.trim().toLowerCase();
        if (ext.isNotEmpty && ext != 'wav') return ext;
      }
    }
    if (bytes != null && bytes.length >= 4) {
      if ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
          (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0)) {
        return 'mp3';
      }
      if (bytes[0] == 0x66 &&
          bytes[1] == 0x4C &&
          bytes[2] == 0x61 &&
          bytes[3] == 0x43) {
        return 'flac';
      }
      if (bytes[0] == 0x4F &&
          bytes[1] == 0x67 &&
          bytes[2] == 0x67 &&
          bytes[3] == 0x53) {
        return 'ogg';
      }
    }
    return null;
  }

  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) async {
    if (_isDisposed) return;
    if (_activeSlotId >= 0) {
      _nativeEngine.stopClipSlot(_activeSlotId);
      _activeSlotId = -1;
    }
    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.stop();
    }

    _usingFallback = false;
    _lastFilePath = filePath;
    _lastRawBytes = null;
    _isLooping = loop;
    _sourceTitle = title;
    _status = StudioTransportStatus.stopped;
    _currentPosition = Duration.zero;
    _stopPositionPollTimer();
    _decodedLeft = null;
    _decodedRight = null;
    _decodedFrames = 0;
    _totalDuration = Duration.zero;

    Uint8List? rawBytes = (bytes != null && bytes.isNotEmpty) ? bytes : null;
    if (rawBytes == null && filePath != null && filePath.isNotEmpty) {
      try {
        final file = File(filePath);
        if (await file.exists()) {
          rawBytes = await file.readAsBytes();
        }
      } catch (e, st) {
        _logger.warning(
          'NativeStudioAudioChannel',
          '[$channelId] Error leyendo fuente de archivo "$filePath": $e',
          error: e,
          stackTrace: st,
        );
      }
    }

    if (rawBytes != null && rawBytes.isNotEmpty) {
      _lastRawBytes = rawBytes;
      await _decodeWavIntoRam(rawBytes);
      if (_decodedFrames <= 0 && _audioTranscoder != null) {
        final ext = _inferCompressedExtension(filePath, title, rawBytes);
        if (ext != null &&
            _audioTranscoder.isSupportedCompressedExtension(ext)) {
          final wavBytes = await _audioTranscoder.transcodeToWav16BitPcm(
            rawBytes,
            fileExtension: ext,
            channels: 2,
          );
          if (wavBytes != null && wavBytes.isNotEmpty) {
            await _decodeWavIntoRam(wavBytes);
          }
        }
      }
      if (_decodedFrames > 0) {
        _lastRawBytes = null;
      }
    }

    if (_decodedFrames <= 0 &&
        ((filePath != null && filePath.isNotEmpty) ||
            (rawBytes != null && rawBytes.isNotEmpty))) {
      _usingFallback = true;
      final fb = _ensureFallbackChannel();
      await fb.loadSource(
        filePath: filePath,
        bytes: rawBytes,
        loop: loop,
        title: title,
      );
      await fb.setVolume(_volume);
      await fb.setPlaybackRate(_playbackRate);
    }

    _emitState();
  }

  @override
  Future<void> play() async {
    if (_isDisposed) return;
    final wasPaused = _status == StudioTransportStatus.paused;
    _status = StudioTransportStatus.playing;
    _emitState();

    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.play();
      return;
    }

    _ensureDuplexStarted?.call();
    final hardwareUnavailable = _isHardwareOutputUnavailable?.call() ?? false;
    if (!_nativeEngine.isNativeAvailable || hardwareUnavailable) {
      Uint8List? fallbackBytes = _lastRawBytes;
      if ((_lastFilePath == null || _lastFilePath!.isEmpty) &&
          (fallbackBytes == null || fallbackBytes.isEmpty) &&
          _decodedLeft != null &&
          _decodedFrames > 0) {
        final left = _decodedLeft!;
        final right = _decodedRight;
        final channels = (right == null || identical(left, right))
            ? <Float32List>[left]
            : <Float32List>[left, right];
        fallbackBytes = CanonicalWavCodec.encodeChannels(
          channels: channels,
          sampleRate: _decodedSampleRate,
          enableTpdfDither: false,
        );
      }
      if ((_lastFilePath != null && _lastFilePath!.isNotEmpty) ||
          (fallbackBytes != null && fallbackBytes.isNotEmpty)) {
        _usingFallback = true;
        final fb = _ensureFallbackChannel();
        await fb.loadSource(
          filePath: _lastFilePath,
          bytes: fallbackBytes,
          loop: _isLooping,
          title: _sourceTitle,
        );
        await fb.setVolume(_volume);
        await fb.setPlaybackRate(_playbackRate);
        await fb.play();
      }
      return;
    }

    if (wasPaused &&
        _activeSlotId >= 0 &&
        _nativeEngine.isClipSlotActive(_activeSlotId)) {
      _nativeEngine.setClipGain(_activeSlotId, _volume);
      _nativeEngine.setClipPlaybackRate(_activeSlotId, _playbackRate);
      _nativeEngine.pauseClipSlot(_activeSlotId, false);
      _startPositionPollTimer();
      return;
    }

    final left = _decodedLeft;
    final right = _decodedRight;
    if (left == null || _decodedFrames <= 0) return;

    if (_activeSlotId >= 0) {
      _nativeEngine.stopClipSlot(_activeSlotId);
    }

    final slotId = _nativeEngine.playPcmClip(
      left: left,
      right: right,
      sourceSampleRate: _decodedSampleRate,
      gain: _volume,
      loop: _isLooping,
      category: _clipCategory,
      trackIndex: _trackIndex,
      playbackRate: _playbackRate,
    );
    _activeSlotId = slotId;

    if (slotId >= 0 && _currentPosition > Duration.zero) {
      final framePos =
          ((_currentPosition.inMicroseconds / 1000000.0) * _decodedSampleRate)
              .round()
              .clamp(0, _decodedFrames - 1);
      _nativeEngine.seekClipSlot(slotId, framePos);
    }

    if (slotId >= 0) {
      _startPositionPollTimer();
    }
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) return;
    _status = StudioTransportStatus.paused;
    _stopPositionPollTimer();
    _emitState();

    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.pause();
      return;
    }

    if (_activeSlotId >= 0) {
      _nativeEngine.pauseClipSlot(_activeSlotId, true);
    }
  }

  @override
  Future<void> stop() async {
    if (_isDisposed) return;
    _status = StudioTransportStatus.stopped;
    _currentPosition = Duration.zero;
    _stopPositionPollTimer();
    _emitState();

    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.stop();
      return;
    }

    if (_activeSlotId >= 0) {
      _nativeEngine.stopClipSlot(_activeSlotId);
      _activeSlotId = -1;
    }
    if (channelId == 'tuning_diapason' && _nativeEngine.isNativeAvailable) {
      _nativeEngine.setTrackSineSource(
        NativeAudioEngineFfi.trackDiapason,
        frequencyHz: 0.0,
        amplitude: 0.0,
        active: false,
      );
    }
  }

  @override
  Future<void> seek(Duration position) async {
    if (_isDisposed) return;
    _currentPosition = position < Duration.zero ? Duration.zero : position;
    _emitState();

    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.seek(_currentPosition);
      return;
    }

    if (_activeSlotId >= 0 && _decodedFrames > 0) {
      final framePos =
          ((_currentPosition.inMicroseconds / 1000000.0) * _decodedSampleRate)
              .round()
              .clamp(0, _decodedFrames - 1);
      _nativeEngine.seekClipSlot(_activeSlotId, framePos);
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_isDisposed) return;
    _volume = volume.clamp(0.0, 1.0);
    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.setVolume(_volume);
      _emitState();
      return;
    }
    // Invariante determinista: nunca reanudar reproduccion durante setVolume si esta en pausa.
    if (_activeSlotId >= 0) {
      _nativeEngine.setClipGain(_activeSlotId, _volume);
    }
    _emitState();
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    if (_isDisposed) return;
    _playbackRate = rate.clamp(0.5, 2.0);
    if (_usingFallback && _fallbackChannel != null) {
      await _fallbackChannel!.setPlaybackRate(_playbackRate);
      _emitState();
      return;
    }
    if (_activeSlotId >= 0) {
      _nativeEngine.setClipPlaybackRate(_activeSlotId, _playbackRate);
    }
    _emitState();
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _stopPositionPollTimer();
    await stop();
    _isDisposed = true;
    await _fallbackChannel?.dispose();
    await _stateController.close();
  }
}

/// Implementacion nativa de [IStudioAudioEngine] respaldada por [NativeAudioEngineFfi]
/// y [NativeSequencerFfi] sin uso de `audioplayers` ni `BytesSource`.
class NativeStudioAudioEngine
    implements IStudioAudioEngine, INativeAudioEngineProvider {
  @override
  final NativeAudioEngineFfi nativeEngine;
  final NativeSequencerFfi? sequencer;
  final bool _ownsNativeEngine;
  final bool _ownsSequencer;
  final bool autoStartDuplex;
  final IAudioTranscoderPort? audioTranscoder;
  final IStudioLogger _logger;

  final Map<String, NativeStudioAudioChannel> _channels = {};
  bool _duplexAttempted = false;
  bool _isDisposed = false;

  NativeStudioAudioEngine({
    NativeAudioEngineFfi? nativeEngine,
    NativeSequencerFfi? sequencer,
    this.autoStartDuplex = true,
    this.audioTranscoder,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : nativeEngine = nativeEngine ?? NativeAudioEngineFfi(),
       _ownsNativeEngine = nativeEngine == null,
       _ownsSequencer = sequencer == null,
       _logger = logger,
       sequencer =
           sequencer ??
           (nativeEngine != null
               ? NativeSequencerFfi.attach(nativeEngine)
               : null) {
    _configureDefaultTracks();
  }

  void _configureDefaultTracks() {
    if (!nativeEngine.isNativeAvailable) return;
    nativeEngine.setTrackSourceType(
      NativeAudioEngineFfi.trackSynthPoly,
      TunnerSourceType.synthPoly,
    );
    nativeEngine.setTrackSourceType(
      NativeAudioEngineFfi.trackPcmClips,
      TunnerSourceType.pcmClips,
    );
    nativeEngine.setTrackSourceType(
      NativeAudioEngineFfi.trackDrone,
      TunnerSourceType.droneClip,
    );
    nativeEngine.setTrackSourceType(
      NativeAudioEngineFfi.trackTimeline,
      TunnerSourceType.timelineClip,
    );
  }

  /// Inicia el dispositivo duplex `miniaudio` una sola vez en produccion si hay hardware.
  void ensureDuplexStarted() {
    if (_isDisposed || !autoStartDuplex || _duplexAttempted) return;
    _duplexAttempted = true;
    if (!nativeEngine.isNativeAvailable || nativeEngine.isDuplexRunning) return;
    final rc = nativeEngine.startDuplex();
    if (rc != 0) {
      _logger.warning(
        'NativeStudioAudioEngine',
        'Dispositivo duplex no disponible en este entorno (rc=$rc); operando en modo grafo headless.',
      );
    }
  }

  int _resolveTrackIndex(String normalizedId) {
    switch (normalizedId) {
      case 'score_sequencer':
        return NativeAudioEngineFfi.trackSequencer;
      case 'metronome_click':
        return NativeAudioEngineFfi.trackMetronome;
      case 'instrument_note':
        return NativeAudioEngineFfi.trackPcmClips;
      case 'tuning_diapason':
        return NativeAudioEngineFfi.trackDiapason;
      case 'harmonic_drone':
        return NativeAudioEngineFfi.trackDrone;
      case 'timeline':
        return NativeAudioEngineFfi.trackTimeline;
      case 'dj_deck_a':
        return 7;
      case 'dj_deck_b':
        return 8;
      case 'practice_take':
        return 9;
      default:
        final hash = normalizedId.codeUnits.fold<int>(
          0,
          (acc, c) => (acc * 31 + c) & 0x7fffffff,
        );
        return 10 + (hash % (nativeEngine.maxTracks - 10));
    }
  }

  int _resolveCategory(String normalizedId) {
    switch (normalizedId) {
      case 'harmonic_drone':
        return TunnerClipCategory.drone;
      case 'timeline':
        return TunnerClipCategory.timeline;
      case 'instrument_note':
        return TunnerClipCategory.sfxNote;
      default:
        return TunnerClipCategory.channel;
    }
  }

  @override
  IStudioAudioChannel getChannel(String channelId) {
    final normalizedId = channelId.trim().toLowerCase();
    final existing = _channels[normalizedId];
    if (existing != null && !existing.isDisposed) {
      return existing;
    }
    final fresh = NativeStudioAudioChannel(
      channelId: normalizedId,
      nativeEngine: nativeEngine,
      trackIndex: _resolveTrackIndex(normalizedId),
      clipCategory: _resolveCategory(normalizedId),
      ensureDuplexStarted: ensureDuplexStarted,
      isHardwareOutputUnavailable: () =>
          autoStartDuplex && !nativeEngine.isDuplexRunning,
      audioTranscoder: audioTranscoder,
      logger: _logger,
    );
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
    if (nativeEngine.isNativeAvailable) {
      nativeEngine.stopAllClips();
      nativeEngine.stopPolyNotes();
      nativeEngine.setTrackSineSource(
        NativeAudioEngineFfi.trackDiapason,
        frequencyHz: 0.0,
        amplitude: 0.0,
        active: false,
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    for (final channel in _channels.values) {
      await channel.dispose();
    }
    _channels.clear();
    if (_ownsSequencer) {
      sequencer?.dispose();
    }
    if (_ownsNativeEngine) {
      nativeEngine.dispose();
    }
  }
}
