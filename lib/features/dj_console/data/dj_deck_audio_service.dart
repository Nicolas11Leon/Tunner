import 'dart:io';
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../../audio_synthesizer/data/native_studio_audio_engine.dart';
import '../domain/dj_deck_audio_graph_port.dart';
import '../domain/dj_local_file_analysis.dart';
import '../domain/dj_fader_law.dart';
import '../domain/i_dj_deck_audio_player.dart';
import 'dj_deck_audio_helpers.dart';

/// Implementacion de infraestructura para la emision de audio real en la Consola DJ.
/// Conecta Deck A y Deck B tanto al motor de canales [IStudioAudioEngine] como al
/// grafo nativo pull-based en C11 [NativeAudioEngineFfi] (EQ Biquad LR4, Filtro Bipolar,
/// Delay, Freeverb 8+4, WSOLA/Sinc, fader en dB y loop: false por defecto).
class DjDeckAudioService implements IDjDeckAudioPlayer, IDjDeckAudioGraphFx {
  static const int _maxBufferedFallbackBytes = 50 * 1024 * 1024;
  static const int _trackDeckA = 7;
  static const int _trackDeckB = 8;
  static const int _busMain = 0;
  static const int _busReverb = 1;

  final IStudioAudioEngine _audioEngine;
  final IAudioTranscoderPort _audioTranscoder;
  final IStudioAudioChannel _channelA;
  final IStudioAudioChannel _channelB;
  final bool _ownsChannelA;
  final bool _ownsChannelB;

  final NativeAudioEngineFfi? _graphEngine;
  final bool _ownsGraphEngine;
  final bool _allowDuplexHardware;
  final IStudioLogger _logger;

  Uint8List? _demoGrooveABytes;
  Uint8List? _demoGrooveBBytes;
  Future<void>? _pendingLoadA;
  Future<void>? _pendingLoadB;
  bool _loopA = false;
  bool _loopB = false;
  bool _playingA = false;
  bool _playingB = false;
  bool _streamingA = false;
  bool _streamingB = false;
  int _sampleRateA = 44100;
  int _sampleRateB = 44100;

  factory DjDeckAudioService({
    IStudioAudioEngine? audioEngine,
    IAudioTranscoderPort? audioTranscoder,
    AudioPlayer? playerA,
    AudioPlayer? playerB,
    NativeAudioEngineFfi? graphEngine,
    bool enableNativeGraph = true,
    bool allowDuplexHardware = false,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) {
    final resolvedTranscoder =
        audioTranscoder ?? const NoOpAudioTranscoderPort();
    final NativeAudioEngineFfi? resolvedGraph =
        graphEngine ??
        (enableNativeGraph ? _createSafeGraphEngine(logger) : null);
    if (resolvedGraph != null && (playerA != null || playerB != null)) {
      throw StateError(
        'DjDeckAudioService: audioplayers (playerA/playerB) cannot be instantiated or bound while native graph engine is active.',
      );
    }
    final resolvedEngine =
        audioEngine ??
        (resolvedGraph != null
            ? NativeStudioAudioEngine(nativeEngine: resolvedGraph)
            : StudioAudioEngine());
    return DjDeckAudioService._(
      audioEngine: resolvedEngine,
      audioTranscoder: resolvedTranscoder,
      channelA: playerA != null
          ? StudioAudioChannel(channelId: 'dj_deck_a', injectedPlayer: playerA)
          : resolvedEngine.getChannel('dj_deck_a'),
      ownsChannelA: playerA != null || audioEngine == null,
      channelB: playerB != null
          ? StudioAudioChannel(channelId: 'dj_deck_b', injectedPlayer: playerB)
          : resolvedEngine.getChannel('dj_deck_b'),
      ownsChannelB: playerB != null || audioEngine == null,
      graphEngine: resolvedGraph,
      ownsGraphEngine: graphEngine == null && resolvedGraph != null,
      allowDuplexHardware: allowDuplexHardware,
      logger: logger,
    );
  }

  static NativeAudioEngineFfi? _createSafeGraphEngine(IStudioLogger logger) {
    try {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
      if (!engine.isNativeAvailable) {
        logger.warning(
          'DjDeckAudioService',
          'Grafo de audio nativo no disponible; se usará el motor de canal.',
        );
        engine.dispose();
        return null;
      }
      return engine;
    } catch (error, stackTrace) {
      logger.warning(
        'DjDeckAudioService',
        'Falló la inicialización del grafo de audio nativo.',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  DjDeckAudioService._({
    required IStudioAudioEngine audioEngine,
    required IAudioTranscoderPort audioTranscoder,
    required IStudioAudioChannel channelA,
    required bool ownsChannelA,
    required IStudioAudioChannel channelB,
    required bool ownsChannelB,
    required NativeAudioEngineFfi? graphEngine,
    required bool ownsGraphEngine,
    required bool allowDuplexHardware,
    required IStudioLogger logger,
  }) : _audioEngine = audioEngine,
       _audioTranscoder = audioTranscoder,
       _channelA = channelA,
       _ownsChannelA = ownsChannelA,
       _channelB = channelB,
       _ownsChannelB = ownsChannelB,
       _graphEngine = graphEngine,
       _ownsGraphEngine = ownsGraphEngine,
       _allowDuplexHardware = allowDuplexHardware,
       _logger = logger {
    _configureGraphDefaults();
  }

  void _configureGraphDefaults() {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    g.setTrackRouteBus(_trackDeckA, _busMain);
    g.setTrackRouteBus(_trackDeckB, _busMain);
    g.setTrackLoop(_trackDeckA, false);
    g.setTrackLoop(_trackDeckB, false);
    g.setTrackMute(_trackDeckA, true);
    g.setTrackMute(_trackDeckB, true);
    g.setBusReverb(_busReverb, active: false, roomSize: 0.65, damping: 0.35);
    g.setBusReverbMix(_busReverb, wet: 1.0, width: 1.0, bypassed: true);
  }

  /// Retorna la instancia del motor de audio central asignado a la consola DJ.
  IStudioAudioEngine get audioEngine => _audioEngine;

  /// Retorna el motor nativo de grafo pull C11 asociado a los decks (si esta disponible).
  NativeAudioEngineFfi? get graphEngine => _graphEngine;

  @override
  Future<bool> supportsLocalFilePath(String filePath) async {
    final graph = _graphEngine;
    if (filePath.isEmpty ||
        graph == null ||
        !graph.isNativeAvailable ||
        !graph.hasMiniaudio) {
      return false;
    }
    return File(filePath).exists();
  }

  @override
  Future<DjLocalFileAnalysis?> analyzeLocalFile(String filePath) async {
    final graph = _graphEngine;
    if (graph == null || !graph.isNativeAvailable || !graph.hasMiniaudio) {
      return null;
    }
    final result = await analyzeLocalFileTempoInBackground(
      filePath,
      customLibraryPath: graph.customLibraryPath,
    );
    if (result == null) return null;
    return DjLocalFileAnalysis(
      bpm: result.bpm,
      duration: result.duration,
      sampleRate: result.sampleRate,
      waveformBands: result.waveformSummary,
    );
  }

  int _trackIndexFor(String deckId) =>
      deckId.toUpperCase() == 'B' ? _trackDeckB : _trackDeckA;

  /// Bandera estática inyectable para pruebas unitarias y de widgets (FakeAsync),
  /// donde `Isolate.run` no progresa. Evitar variables de entorno de test en lib/.
  static bool runInIsolate = true;

  Future<void> _ensureDemoGrooveLoaded(bool isDeckA) async {
    if (isDeckA) {
      if (_demoGrooveABytes != null) return;
      _demoGrooveABytes ??= runInIsolate
          ? await Isolate.run(
              () => generateDjAudibleRhythmWav(
                bpm: 124.0,
                bassFreqHz: 55.0,
                durationSeconds: 7.74,
                accentLead: true,
              ),
            )
          : generateDjAudibleRhythmWav(
              bpm: 124.0,
              bassFreqHz: 55.0,
              durationSeconds: 7.74,
              accentLead: true,
            );
    } else {
      if (_demoGrooveBBytes != null) return;
      _demoGrooveBBytes ??= runInIsolate
          ? await Isolate.run(
              () => generateDjAudibleRhythmWav(
                bpm: 128.0,
                bassFreqHz: 65.4,
                durationSeconds: 7.50,
                accentLead: false,
              ),
            )
          : generateDjAudibleRhythmWav(
              bpm: 128.0,
              bassFreqHz: 65.4,
              durationSeconds: 7.50,
              accentLead: false,
            );
    }
  }

  @override
  bool isDeckPlaying(String deckId) {
    final isDeckA = deckId.toUpperCase() == 'A';
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      return isDeckA ? _playingA : _playingB;
    }
    return isDeckA ? _channelA.isPlaying : _channelB.isPlaying;
  }

  @override
  bool isDeckLooping(String deckId) {
    return deckId.toUpperCase() == 'A' ? _loopA : _loopB;
  }

  @override
  Future<void> loadDeckTrack(
    String deckId, {
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    double? bpm,
    bool loop = false,
  }) {
    final isDeckA = deckId.toUpperCase() == 'A';
    final future = _loadDeckTrackInternal(
      deckId,
      filePath: filePath,
      wavBytes: wavBytes,
      title: title,
      bpm: bpm,
      loop: loop,
    );
    if (isDeckA) {
      _pendingLoadA = future;
    } else {
      _pendingLoadB = future;
    }
    return future.whenComplete(() {
      if (isDeckA && identical(_pendingLoadA, future)) {
        _pendingLoadA = null;
      } else if (!isDeckA && identical(_pendingLoadB, future)) {
        _pendingLoadB = null;
      }
    });
  }

  Future<void> _loadDeckTrackInternal(
    String deckId, {
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    double? bpm,
    bool loop = false,
  }) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final trackIdx = _trackIndexFor(deckId);
    if (isDeckA) {
      _loopA = loop;
    } else {
      _loopB = loop;
    }

    final g = _graphEngine;
    final bool useGraph = g != null && g.isNativeAvailable;
    Uint8List? bytesForGraph = wavBytes;

    if (useGraph) {
      final wasStreaming = isDeckA ? _streamingA : _streamingB;
      if (wasStreaming) {
        g.stopFileStream(trackIdx);
        if (isDeckA) {
          _streamingA = false;
        } else {
          _streamingB = false;
        }
      }
      if (filePath != null &&
          filePath.isNotEmpty &&
          await File(filePath).exists()) {
        final file = File(filePath);
        final streamResult = g.startFileStream(trackIdx, file.path);
        if (streamResult == 0) {
          if (isDeckA) {
            _streamingA = true;
            _sampleRateA = g.sampleRate;
          } else {
            _streamingB = true;
            _sampleRateB = g.sampleRate;
          }
          g.setTrackLoop(trackIdx, loop);
          g.setTrackMute(trackIdx, !isDeckPlaying(deckId));
          return;
        }
        final fileBytes = await file.length();
        if (fileBytes > _maxBufferedFallbackBytes) {
          throw StateError(
            'No se pudo iniciar el stream nativo de la pista local '
            '($streamResult); se evita cargar el archivo completo en memoria.',
          );
        }
        bytesForGraph = await file.readAsBytes();
      }
      if (filePath != null && filePath.isNotEmpty) {
        if (bytesForGraph == null) {
          try {
            final file = File(filePath);
            if (await file.exists()) {
              bytesForGraph = await file.readAsBytes();
            } else {
              _logger.warning(
                'DjDeckAudioService',
                'No existe la ruta de audio para el grafo ($deckId): $filePath',
              );
            }
          } catch (error, stackTrace) {
            _logger.warning(
              'DjDeckAudioService',
              'No se pudo leer la ruta de audio para el grafo ($deckId): $filePath',
              error: error,
              stackTrace: stackTrace,
            );
          }
        }
      } else if (wavBytes != null && wavBytes.isNotEmpty) {
        bytesForGraph = wavBytes;
      } else {
        await _ensureDemoGrooveLoaded(isDeckA);
        bytesForGraph = isDeckA ? _demoGrooveABytes : _demoGrooveBBytes;
      }

      var loadedIntoGraph = false;
      if (bytesForGraph != null) {
        try {
          var decoded = OfflineWavDecoder.decode(bytesForGraph);
          if (decoded.samples.isEmpty) {
            final ext = inferDjCompressedExtension(
              filePath,
              title,
              bytesForGraph,
            );
            if (ext != null &&
                _audioTranscoder.isSupportedCompressedExtension(ext)) {
              final targetSr = g.sampleRate;
              final transcoded = await _audioTranscoder.transcodeToWav16BitPcm(
                bytesForGraph,
                fileExtension: ext,
                targetSampleRate: targetSr,
                channels: 2,
              );
              if (transcoded != null && transcoded.isNotEmpty) {
                bytesForGraph = transcoded;
                decoded = OfflineWavDecoder.decode(bytesForGraph);
              }
            }
          }
          if (decoded.samples.isNotEmpty) {
            final left = Float32List(decoded.frameCount);
            final right = Float32List(decoded.frameCount);
            final ch0 = decoded.channelSamples.first;
            for (int i = 0; i < decoded.frameCount; i++) {
              left[i] = ch0[i];
            }
            if (decoded.channelSamples.length > 1) {
              final ch1 = decoded.channelSamples[1];
              for (int i = 0; i < decoded.frameCount; i++) {
                right[i] = ch1[i];
              }
            } else {
              for (int i = 0; i < decoded.frameCount; i++) {
                right[i] = ch0[i];
              }
            }
            if (isDeckA) {
              _sampleRateA = decoded.sampleRate;
            } else {
              _sampleRateB = decoded.sampleRate;
            }
            g.loadTrackBuffer(trackIdx, left, right: right, loop: loop);
            g.setTrackLoop(trackIdx, loop);
            g.setTrackMute(trackIdx, !isDeckPlaying(deckId));
            loadedIntoGraph = true;
          }
        } catch (error, stackTrace) {
          _logger.warning(
            'DjDeckAudioService',
            'Falló la decodificación/carga de audio en el grafo ($deckId).',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
      if (!loadedIntoGraph) {
        _logger.warning(
          'DjDeckAudioService',
          'El deck $deckId quedará silenciado porque el grafo no recibió audio válido.',
        );
        g.setTrackMute(trackIdx, true);
        g.loadTrackBuffer(trackIdx, Float32List(0), right: Float32List(0));
      }
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      if (filePath != null && filePath.isNotEmpty) {
        await channel.loadSource(filePath: filePath, loop: loop, title: title);
      } else if (wavBytes != null && wavBytes.isNotEmpty) {
        await channel.loadSource(bytes: wavBytes, loop: loop, title: title);
      } else {
        await _ensureDemoGrooveLoaded(isDeckA);
        final defaultBytes = isDeckA ? _demoGrooveABytes : _demoGrooveBBytes;
        if (defaultBytes != null) {
          await channel.loadSource(
            bytes: defaultBytes,
            loop: loop,
            title: 'Studio Groove',
          );
        }
      }
    }
  }

  @override
  Future<void> playDeck(String deckId) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final pendingLoad = isDeckA ? _pendingLoadA : _pendingLoadB;
    if (pendingLoad != null) {
      await pendingLoad;
    }
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      if (isDeckA) {
        _playingA = true;
      } else {
        _playingB = true;
      }
      g.setTrackMute(_trackIndexFor(deckId), false);
      if (_allowDuplexHardware && !g.isDuplexRunning) {
        g.startDuplex();
      }
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      await channel.play();
    }
  }

  @override
  Future<void> pauseDeck(String deckId) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      if (isDeckA) {
        _playingA = false;
      } else {
        _playingB = false;
      }
      g.setTrackMute(_trackIndexFor(deckId), true);
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      await channel.pause();
    }
  }

  @override
  Future<void> seekDeck(String deckId, Duration position) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      final sr = isDeckA ? _sampleRateA : _sampleRateB;
      final framePos = ((position.inMilliseconds / 1000.0) * sr).round();
      final streaming = isDeckA ? _streamingA : _streamingB;
      if (streaming) {
        g.seekFileStream(_trackIndexFor(deckId), framePos);
      } else {
        g.seekTrack(_trackIndexFor(deckId), framePos);
      }
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      await channel.seek(position);
    }
  }

  @override
  Future<void> setDeckVolume(String deckId, double volume) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final clamped = volume.clamp(0.0, 1.0);
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      g.setTrackGainDb(
        _trackIndexFor(deckId),
        DjFaderLaw.linearToDb(clamped),
        rampMs: 5.0,
      );
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      await channel.setVolume(clamped);
    }
  }

  @override
  Future<void> setDeckGainDb(String deckId, double gainDb) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      g.setTrackGainDb(_trackIndexFor(deckId), gainDb, rampMs: 5.0);
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      final linear = DjFaderLaw.dbToLinear(gainDb).clamp(0.0, 1.0);
      await channel.setVolume(linear);
    }
  }

  @override
  Future<void> setDeckPlaybackRate(String deckId, double rate) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      g.setTrackTimePitch(
        _trackIndexFor(deckId),
        keyLock: true,
        tempoRatio: rate,
        pitchSemitones: 0.0,
      );
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      await channel.setPlaybackRate(rate);
    }
  }

  @override
  Future<void> setDeckEq(
    String deckId, {
    required double low,
    required double mid,
    required double high,
    bool killLow = false,
    bool killMid = false,
    bool killHigh = false,
    bool bypassed = false,
  }) async {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    final track = _trackIndexFor(deckId);
    g.setTrackEqBand(track, 0, gainLinear: low, kill: killLow, rampMs: 5.0);
    g.setTrackEqBand(track, 1, gainLinear: mid, kill: killMid, rampMs: 5.0);
    g.setTrackEqBand(track, 2, gainLinear: high, kill: killHigh, rampMs: 5.0);
    g.setTrackEqBypass(track, bypassed, rampMs: 5.0);
  }

  @override
  Future<void> setDeckFilter(
    String deckId,
    double position, {
    bool bypassed = false,
  }) async {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    g.setTrackFilter(
      _trackIndexFor(deckId),
      position,
      bypassed: bypassed,
      rampMs: 5.0,
    );
  }

  @override
  Future<void> setDeckDelay(
    String deckId, {
    required bool active,
    required int delaySamples,
    double feedback = 0.40,
    double dryWet = 0.35,
  }) async {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    g.setTrackDelay(
      _trackIndexFor(deckId),
      active: active,
      delaySamples: delaySamples,
      feedback: feedback,
      dryWet: dryWet,
    );
  }

  @override
  Future<void> setDeckReverbSend(
    String deckId, {
    required double sendLevel,
    double roomSize = 0.65,
    double damping = 0.35,
  }) async {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    final track = _trackIndexFor(deckId);
    final bool active = sendLevel > 0.001;
    g.setBusReverb(
      _busReverb,
      active: active,
      roomSize: roomSize,
      damping: damping,
    );
    g.setBusReverbMix(_busReverb, wet: 1.0, width: 1.0, bypassed: !active);
    g.setTrackSendDb(
      track,
      _busReverb,
      DjFaderLaw.linearToDb(sendLevel),
      rampMs: 5.0,
    );
  }

  @override
  Future<void> setDeckTimePitch(
    String deckId, {
    required bool keyLock,
    required double tempoRatio,
    int pitchSemitones = 0,
  }) async {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return;
    g.setTrackTimePitch(
      _trackIndexFor(deckId),
      keyLock: keyLock,
      tempoRatio: tempoRatio,
      pitchSemitones: pitchSemitones.toDouble(),
    );
  }

  @override
  Future<void> setDeckLoop(String deckId, bool loop) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    if (isDeckA) {
      _loopA = loop;
    } else {
      _loopB = loop;
    }
    final g = _graphEngine;
    if (g != null && g.isNativeAvailable) {
      final streaming = isDeckA ? _streamingA : _streamingB;
      if (streaming) {
        g.setFileStreamLoop(_trackIndexFor(deckId), loop);
      } else {
        g.setTrackLoop(_trackIndexFor(deckId), loop);
      }
    }
  }

  /// Renderiza un bloque determinista desde el grafo nativo (util para telemetria y pruebas).
  int renderGraphBlock(Float32List leftOut, Float32List rightOut) {
    final g = _graphEngine;
    if (g == null || !g.isNativeAvailable) return -1;
    return g.renderBlock(leftOut: leftOut, rightOut: rightOut);
  }

  @override
  void dispose() {
    if (_streamingA) _graphEngine?.stopFileStream(_trackDeckA);
    if (_streamingB) _graphEngine?.stopFileStream(_trackDeckB);
    if (_ownsGraphEngine) {
      _graphEngine?.dispose();
    }
    if (_ownsChannelA) {
      unawaited(_channelA.dispose());
    } else {
      unawaited(_channelA.stop());
    }
    if (_ownsChannelB) {
      unawaited(_channelB.dispose());
    } else {
      unawaited(_channelB.stop());
    }
  }
}
