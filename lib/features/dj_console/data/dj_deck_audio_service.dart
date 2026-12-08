import 'dart:io';
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../../audio_synthesizer/data/native_studio_audio_engine.dart';
import '../../audio_synthesizer/domain/pcm_wav_synthesizer.dart';
import '../domain/dj_deck_audio_graph_port.dart';
import '../domain/dj_fader_law.dart';
import '../domain/i_dj_deck_audio_player.dart';

/// Implementacion de infraestructura para la emision de audio real en la Consola DJ.
/// Conecta Deck A y Deck B tanto al motor de canales [IStudioAudioEngine] como al
/// grafo nativo pull-based en C11 [NativeAudioEngineFfi] (EQ Biquad LR4, Filtro Bipolar,
/// Delay, Freeverb 8+4, WSOLA/Sinc, fader en dB y loop: false por defecto).
class DjDeckAudioService implements IDjDeckAudioPlayer, IDjDeckAudioGraphFx {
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

  Uint8List? _demoGrooveABytes;
  Uint8List? _demoGrooveBBytes;
  Future<void>? _pendingLoadA;
  Future<void>? _pendingLoadB;
  bool _loopA = false;
  bool _loopB = false;
  bool _playingA = false;
  bool _playingB = false;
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
  }) {
    final resolvedTranscoder =
        audioTranscoder ?? const NoOpAudioTranscoderPort();
    final NativeAudioEngineFfi? resolvedGraph =
        graphEngine ?? (enableNativeGraph ? _createSafeGraphEngine() : null);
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
    );
  }

  static NativeAudioEngineFfi? _createSafeGraphEngine() {
    try {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
      if (!engine.isNativeAvailable) {
        engine.dispose();
        return null;
      }
      return engine;
    } catch (_) {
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
  }) : _audioEngine = audioEngine,
       _audioTranscoder = audioTranscoder,
       _channelA = channelA,
       _ownsChannelA = ownsChannelA,
       _channelB = channelB,
       _ownsChannelB = ownsChannelB,
       _graphEngine = graphEngine,
       _ownsGraphEngine = ownsGraphEngine,
       _allowDuplexHardware = allowDuplexHardware {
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
              () => _generateAudibleRhythmWav(
                bpm: 124.0,
                bassFreqHz: 55.0,
                durationSeconds: 7.74,
                accentLead: true,
              ),
            )
          : _generateAudibleRhythmWav(
              bpm: 124.0,
              bassFreqHz: 55.0,
              durationSeconds: 7.74,
              accentLead: true,
            );
    } else {
      if (_demoGrooveBBytes != null) return;
      _demoGrooveBBytes ??= runInIsolate
          ? await Isolate.run(
              () => _generateAudibleRhythmWav(
                bpm: 128.0,
                bassFreqHz: 65.4,
                durationSeconds: 7.50,
                accentLead: false,
              ),
            )
          : _generateAudibleRhythmWav(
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
      if (filePath != null && filePath.isNotEmpty) {
        try {
          final file = File(filePath);
          if (await file.exists()) {
            bytesForGraph = await file.readAsBytes();
          }
        } catch (_) {}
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
            final ext = _inferCompressedExtension(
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
        } catch (_) {}
      }
      if (!loadedIntoGraph) {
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
      g.seekTrack(_trackIndexFor(deckId), framePos);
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
      g.setTrackLoop(_trackIndexFor(deckId), loop);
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

  /// Sintetiza proceduralmente un bucle musical ritmico audible completo (Kick, Sub-Bass y Hi-Hats).
  static Uint8List _generateAudibleRhythmWav({
    required double bpm,
    required double bassFreqHz,
    required double durationSeconds,
    required bool accentLead,
  }) {
    const sampleRate = 44100;
    final totalSamples = (sampleRate * durationSeconds).round();
    final pcmBytes = ByteData(totalSamples * 2);

    final beatIntervalSamples = (sampleRate * 60.0 / bpm).round();

    for (int i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final beatPos = i % beatIntervalSamples;
      final beatTime = beatPos / sampleRate;

      // 1. Kick Drum (Golpe de bombo en cada pulso de negra: 150 Hz -> 40 Hz con decaimiento rapido)
      final kickEnv = math.exp(-beatTime / 0.07);
      final kickFreq = 40.0 + 110.0 * math.exp(-beatTime / 0.03);
      final kickSignal =
          math.sin(2.0 * math.pi * kickFreq * beatTime) * kickEnv * 0.7;

      // 2. Linea de bajo tonal sub-bass (pulsante en semicorcheas)
      final subBassEnv = math.exp(
        -(beatPos % (beatIntervalSamples ~/ 2)) / (sampleRate * 0.12),
      );
      final subBassSignal =
          math.sin(2.0 * math.pi * bassFreqHz * t) * subBassEnv * 0.45;

      // 3. Hi-Hat percusivo brillante (a contratiempo)
      double hatSignal = 0.0;
      if (beatPos > beatIntervalSamples ~/ 2) {
        final hatTime = (beatPos - beatIntervalSamples ~/ 2) / sampleRate;
        final hatEnv = math.exp(-hatTime / 0.02);
        final noise = (math.sin(i * 12.9898) * 43758.5453).remainder(1.0);
        hatSignal = noise * hatEnv * (accentLead ? 0.35 : 0.25);
      }

      // 4. Toque de sintetizador analogico en arpegio si es accentLead
      double synthLead = 0.0;
      if (accentLead) {
        final chordNote = (t * (bpm / 60.0) * 2.0).floor() % 4;
        final noteFreq =
            bassFreqHz *
            (chordNote == 0
                ? 2.0
                : chordNote == 1
                ? 2.4
                : chordNote == 2
                ? 3.0
                : 4.0);
        final leadEnv = math.exp(
          -(beatPos % (beatIntervalSamples ~/ 4)) / (sampleRate * 0.08),
        );
        synthLead = math.sin(2.0 * math.pi * noteFreq * t) * leadEnv * 0.25;
      }

      final mixed = (kickSignal + subBassSignal + hatSignal + synthLead).clamp(
        -1.0,
        1.0,
      );
      final sampleInt16 = (mixed * 32767.0).round().clamp(-32768, 32767);
      pcmBytes.setInt16(i * 2, sampleInt16, Endian.little);
    }

    final header = PcmWavSynthesizer.buildWavHeader(
      pcmDataBytes: pcmBytes.lengthInBytes,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );

    final result = Uint8List(header.length + pcmBytes.lengthInBytes);
    result.setRange(0, header.length, header);
    result.setRange(
      header.length,
      result.length,
      pcmBytes.buffer.asUint8List(),
    );
    return result;
  }
}
