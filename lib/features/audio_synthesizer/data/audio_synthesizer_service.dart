import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../domain/i_audio_synthesizer_service.dart';
import '../domain/pcm_wav_synthesizer.dart';
import 'native_audio_engine_ffi.dart';
import 'native_sequencer_ffi.dart';
import 'native_studio_audio_engine.dart';
import 'soundfont_synthesizer_service.dart';

/// Implementacion de infraestructura para la reproduccion en tiempo real de notas,
/// clics de metronomo, diapason, dron armonico, SFX y timeline.
///
/// Cuando [useNativeAudioEngine] es `true` (valor por defecto en produccion cuando
/// `libtunner_audio_engine` esta disponible), enruta todas las reproducciones hacia
/// [NativeAudioEngineFfi] y [NativeSequencerFfi] sin usar `audioplayers` ni `BytesSource`
/// ni crear archivos temporales.
class AudioSynthesizerService implements IAudioSynthesizerService {
  final IStudioAudioEngine _audioEngine;
  final ISoundFontSynthesizerService? _soundFontSynthesizer;
  final IAudioTranscoderPort _audioTranscoder;
  final IStudioAudioChannel _clickChannel;
  final IStudioAudioChannel _diapasonChannel;
  final IStudioAudioChannel _noteChannel;
  final IStudioAudioChannel _droneChannel;
  final NativeAudioEngineFfi? _nativeAudioEngine;
  final NativeSequencerFfi? _nativeSequencer;
  final bool _useNativeAudioEngine;
  final bool _isUsingNativeEngine;
  final bool _ownsEngine;
  final bool _ownsNativeEngine;
  final bool _ownsNativeSequencer;
  final bool _ownsClick;
  final bool _ownsDiapason;
  final bool _ownsNote;
  final bool _ownsDrone;

  // Buffers PCM pre-calculados en memoria RAM para el fallback legacy.
  Uint8List? _downbeatBytes;
  Uint8List? _offbeatBytes;

  bool _isDiapasonPlaying = false;
  double _activeDiapasonFrequency = 0.0;
  bool _isDroneLoopPlaying = false;

  factory AudioSynthesizerService({
    IStudioAudioEngine? audioEngine,
    ISoundFontSynthesizerService? soundFontSynthesizer,
    IAudioTranscoderPort? audioTranscoder,
    AudioPlayer? clickPlayer,
    AudioPlayer? diapasonPlayer,
    AudioPlayer? notePlayer,
    AudioPlayer? dronePlayer,
    AudioPlayer Function()? playerFactory,
    bool disablePlatformPlugin = false,
    bool useNativeAudioEngine = true,
    NativeAudioEngineFfi? nativeAudioEngine,
    NativeSequencerFfi? nativeSequencer,
    bool autoStartNativeDuplex = false,
  }) {
    final resolvedTranscoder =
        audioTranscoder ?? const NoOpAudioTranscoderPort();
    final hasLegacyPlayerOverrides =
        clickPlayer != null ||
        diapasonPlayer != null ||
        notePlayer != null ||
        dronePlayer != null;
    final hasNonNativeInjectedEngine =
        audioEngine != null &&
        audioEngine is! NativeStudioAudioEngine &&
        nativeAudioEngine == null;
    final wantsNative =
        useNativeAudioEngine &&
        !disablePlatformPlugin &&
        !hasLegacyPlayerOverrides &&
        !hasNonNativeInjectedEngine;

    NativeAudioEngineFfi? resolvedNativeEngine;
    bool ownsNativeEngine = false;
    NativeSequencerFfi? resolvedSequencer;
    bool ownsNativeSequencer = false;
    bool activeNative = false;

    if (wantsNative) {
      if (nativeAudioEngine != null) {
        resolvedNativeEngine = nativeAudioEngine;
      } else if (audioEngine is NativeStudioAudioEngine) {
        resolvedNativeEngine = audioEngine.nativeEngine;
      } else {
        resolvedNativeEngine = NativeAudioEngineFfi();
        ownsNativeEngine = true;
      }

      if (resolvedNativeEngine.isNativeAvailable) {
        if (nativeSequencer != null) {
          resolvedSequencer = nativeSequencer;
        } else if (audioEngine is NativeStudioAudioEngine &&
            audioEngine.sequencer != null) {
          resolvedSequencer = audioEngine.sequencer;
        } else {
          resolvedSequencer = NativeSequencerFfi.attach(resolvedNativeEngine);
          ownsNativeSequencer = true;
        }
        resolvedNativeEngine.setTrackSourceType(
          NativeAudioEngineFfi.trackSynthPoly,
          TunnerSourceType.synthPoly,
        );
        resolvedNativeEngine.setTrackSourceType(
          NativeAudioEngineFfi.trackPcmClips,
          TunnerSourceType.pcmClips,
        );
        resolvedNativeEngine.setTrackSourceType(
          NativeAudioEngineFfi.trackDrone,
          TunnerSourceType.droneClip,
        );
        resolvedNativeEngine.setTrackSourceType(
          NativeAudioEngineFfi.trackTimeline,
          TunnerSourceType.timelineClip,
        );
        activeNative = true;
      } else {
        if (ownsNativeEngine) {
          resolvedNativeEngine.dispose();
        }
        resolvedNativeEngine = null;
        ownsNativeEngine = false;
      }
    }

    final IStudioAudioEngine resolvedEngine;
    if (audioEngine != null) {
      resolvedEngine = audioEngine;
    } else if (activeNative && resolvedNativeEngine != null) {
      resolvedEngine = NativeStudioAudioEngine(
        nativeEngine: resolvedNativeEngine,
        sequencer: resolvedSequencer,
        autoStartDuplex: autoStartNativeDuplex,
      );
    } else if (disablePlatformPlugin) {
      resolvedEngine = MemoryStudioAudioEngine();
    } else {
      resolvedEngine = StudioAudioEngine();
    }

    final useCustomClick =
        !activeNative &&
        (clickPlayer != null || (audioEngine == null && playerFactory != null));
    final useCustomDiapason =
        !activeNative &&
        (diapasonPlayer != null ||
            (audioEngine == null && playerFactory != null));
    final useCustomNote =
        !activeNative &&
        (notePlayer != null || (audioEngine == null && playerFactory != null));
    final useCustomDrone =
        !activeNative &&
        (dronePlayer != null || (audioEngine == null && playerFactory != null));

    return AudioSynthesizerService._(
      audioEngine: resolvedEngine,
      soundFontSynthesizer: soundFontSynthesizer,
      ownsEngine: audioEngine == null,
      nativeAudioEngine: resolvedNativeEngine,
      ownsNativeEngine: ownsNativeEngine,
      nativeSequencer: resolvedSequencer,
      ownsNativeSequencer: ownsNativeSequencer,
      useNativeAudioEngine: useNativeAudioEngine,
      isUsingNativeEngine: activeNative,
      clickChannel: useCustomClick
          ? StudioAudioChannel(
              channelId: 'metronome_click',
              injectedPlayer: clickPlayer,
              playerFactory: playerFactory,
              disablePlatformPlugin: disablePlatformPlugin,
            )
          : resolvedEngine.getChannel('metronome_click'),
      ownsClick: useCustomClick,
      diapasonChannel: useCustomDiapason
          ? StudioAudioChannel(
              channelId: 'tuning_diapason',
              injectedPlayer: diapasonPlayer,
              playerFactory: playerFactory,
              disablePlatformPlugin: disablePlatformPlugin,
            )
          : resolvedEngine.getChannel('tuning_diapason'),
      ownsDiapason: useCustomDiapason,
      noteChannel: useCustomNote
          ? StudioAudioChannel(
              channelId: 'instrument_note',
              injectedPlayer: notePlayer,
              playerFactory: playerFactory,
              disablePlatformPlugin: disablePlatformPlugin,
            )
          : resolvedEngine.getChannel('instrument_note'),
      ownsNote: useCustomNote,
      droneChannel: useCustomDrone
          ? StudioAudioChannel(
              channelId: 'harmonic_drone',
              injectedPlayer: dronePlayer,
              playerFactory: playerFactory,
              disablePlatformPlugin: disablePlatformPlugin,
            )
          : resolvedEngine.getChannel('harmonic_drone'),
      ownsDrone: useCustomDrone,
      audioTranscoder: resolvedTranscoder,
    );
  }

  AudioSynthesizerService._({
    required IStudioAudioEngine audioEngine,
    ISoundFontSynthesizerService? soundFontSynthesizer,
    required IAudioTranscoderPort audioTranscoder,
    required bool ownsEngine,
    required NativeAudioEngineFfi? nativeAudioEngine,
    required bool ownsNativeEngine,
    required NativeSequencerFfi? nativeSequencer,
    required bool ownsNativeSequencer,
    required bool useNativeAudioEngine,
    required bool isUsingNativeEngine,
    required IStudioAudioChannel clickChannel,
    required bool ownsClick,
    required IStudioAudioChannel diapasonChannel,
    required bool ownsDiapason,
    required IStudioAudioChannel noteChannel,
    required bool ownsNote,
    required IStudioAudioChannel droneChannel,
    required bool ownsDrone,
  }) : _audioEngine = audioEngine,
       _soundFontSynthesizer = soundFontSynthesizer,
       _audioTranscoder = audioTranscoder,
       _ownsEngine = ownsEngine,
       _nativeAudioEngine = nativeAudioEngine,
       _ownsNativeEngine = ownsNativeEngine,
       _nativeSequencer = nativeSequencer,
       _ownsNativeSequencer = ownsNativeSequencer,
       _useNativeAudioEngine = useNativeAudioEngine,
       _isUsingNativeEngine = isUsingNativeEngine,
       _clickChannel = clickChannel,
       _ownsClick = ownsClick,
       _diapasonChannel = diapasonChannel,
       _ownsDiapason = ownsDiapason,
       _noteChannel = noteChannel,
       _ownsNote = ownsNote,
       _droneChannel = droneChannel,
       _ownsDrone = ownsDrone {
    if (!isUsingNativeEngine) {
      _downbeatBytes = PcmWavSynthesizer.generateMetronomeClickWav(
        isDownbeat: true,
      );
      _offbeatBytes = PcmWavSynthesizer.generateMetronomeClickWav(
        isDownbeat: false,
      );
    }
  }

  /// Indica si el feature flag [useNativeAudioEngine] fue habilitado.
  bool get useNativeAudioEngine => _useNativeAudioEngine;

  /// Indica si el servicio esta enrutando actualmente el audio por el motor nativo C11.
  bool get isUsingNativeEngine =>
      _isUsingNativeEngine && (_nativeAudioEngine?.isNativeAvailable ?? false);

  /// Instancia FFI del motor nativo cuando [isUsingNativeEngine] es `true`.
  NativeAudioEngineFfi? get nativeAudioEngine => _nativeAudioEngine;

  /// Instancia FFI del secuenciador/metronomo nativo cuando esta disponible.
  NativeSequencerFfi? get nativeSequencer => _nativeSequencer;

  /// Retorna la instancia del motor de audio central que orquesta los canales del sintetizador.
  IStudioAudioEngine get audioEngine => _audioEngine;

  @override
  bool get isDiapasonPlaying => _isDiapasonPlaying;

  @override
  double get activeDiapasonFrequency => _activeDiapasonFrequency;

  void _ensureNativeDuplexIfConfigured() {
    final engine = _audioEngine;
    if (engine is NativeStudioAudioEngine) {
      engine.ensureDuplexStarted();
    }
  }

  static String? _inferCompressedExtension(Uint8List? bytes) {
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

  Future<Uint8List> _ensureWavBytes(Uint8List bytes) async {
    if (bytes.length >= 44 && OfflineWavDecoder.decode(bytes).frameCount > 0) {
      return bytes;
    }
    final ext = _inferCompressedExtension(bytes);
    if (ext != null && _audioTranscoder.isSupportedCompressedExtension(ext)) {
      final targetSr = _nativeAudioEngine?.sampleRate ?? 44100;
      final transcoded = await _audioTranscoder.transcodeToWav16BitPcm(
        bytes,
        fileExtension: ext,
        targetSampleRate: targetSr,
        channels: 2,
      );
      if (transcoded != null && transcoded.isNotEmpty) {
        return transcoded;
      }
    }
    return bytes;
  }

  Future<({Float32List left, Float32List right, int sampleRate})?>
  _decodeWavBuffers(Uint8List wavBytes) async {
    final effectiveBytes = await _ensureWavBytes(wavBytes);
    if (effectiveBytes.length < 44) return null;
    final decoded = OfflineWavDecoder.decode(effectiveBytes);
    if (decoded.frameCount <= 0) return null;
    final ch0 = decoded.channelSamples.first;
    final left = Float32List(decoded.frameCount);
    for (int i = 0; i < decoded.frameCount; i++) {
      left[i] = ch0[i];
    }
    final Float32List right;
    if (decoded.channelSamples.length > 1) {
      final ch1 = decoded.channelSamples[1];
      right = Float32List(decoded.frameCount);
      for (int i = 0; i < decoded.frameCount; i++) {
        right[i] = ch1[i];
      }
    } else {
      right = left;
    }
    return (left: left, right: right, sampleRate: decoded.sampleRate);
  }

  @override
  Future<void> playMetronomeClick({
    required bool isDownbeat,
    double volume = 1.0,
  }) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    if (clampedVolume <= 0.001) return;

    if (isUsingNativeEngine && _nativeSequencer != null) {
      _ensureNativeDuplexIfConfigured();
      _nativeSequencer.triggerClick(
        isDownbeat: isDownbeat,
        gain: clampedVolume,
      );
      return;
    }

    final bytes = isDownbeat
        ? (_downbeatBytes ??= PcmWavSynthesizer.generateMetronomeClickWav(
            isDownbeat: true,
          ))
        : (_offbeatBytes ??= PcmWavSynthesizer.generateMetronomeClickWav(
            isDownbeat: false,
          ));
    try {
      await _clickChannel.setVolume(clampedVolume);
      await _clickChannel.loadSource(bytes: bytes, loop: false, title: 'Click');
      await _clickChannel.play();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error emitiendo clic de metronomo',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> startDiapasonTone(
    double frequency, {
    double volume = 0.8,
  }) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    _activeDiapasonFrequency = frequency;
    _isDiapasonPlaying = true;

    if (isUsingNativeEngine) {
      _ensureNativeDuplexIfConfigured();
      _nativeAudioEngine!.setTrackSineSource(
        NativeAudioEngineFfi.trackDiapason,
        frequencyHz: frequency,
        amplitude: clampedVolume,
        active: true,
      );
      final diapasonCh = _diapasonChannel;
      if (diapasonCh is NativeStudioAudioChannel) {
        diapasonCh.syncExternalPlayback(
          playing: true,
          loop: true,
          title: 'Diapason',
          volume: clampedVolume,
        );
      }
      return;
    }

    try {
      final toneBytes = PcmWavSynthesizer.generateSineToneWav(
        frequency: frequency,
        durationSeconds: 2.0,
      );
      await _diapasonChannel.setVolume(clampedVolume);
      await _diapasonChannel.loadSource(
        bytes: toneBytes,
        loop: true,
        title: 'Diapason',
      );
      await _diapasonChannel.play();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error iniciando tono de diapason',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> stopDiapasonTone() async {
    _isDiapasonPlaying = false;
    _activeDiapasonFrequency = 0.0;

    if (isUsingNativeEngine) {
      _nativeAudioEngine!.setTrackSineSource(
        NativeAudioEngineFfi.trackDiapason,
        frequencyHz: 0.0,
        amplitude: 0.0,
        active: false,
      );
      final diapasonCh = _diapasonChannel;
      if (diapasonCh is NativeStudioAudioChannel) {
        diapasonCh.syncExternalPlayback(playing: false);
      }
      return;
    }

    try {
      await _diapasonChannel.stop();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error deteniendo diapason',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> playNoteTone({
    required double frequency,
    required Duration duration,
    double volume = 0.8,
  }) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    if (clampedVolume <= 0.001 || frequency <= 20.0) return;

    if (isUsingNativeEngine) {
      _ensureNativeDuplexIfConfigured();
      _nativeAudioEngine!.triggerNoteTone(
        frequencyHz: frequency,
        durationMs: duration.inMilliseconds,
        gain: clampedVolume,
      );
      return;
    }

    final sf2 = _soundFontSynthesizer;
    if (sf2 != null) {
      final midiPitch = (69.0 + 12.0 * (math.log(frequency / 440.0) / math.ln2))
          .round()
          .clamp(0, 127);
      final durationSec = math.max(0.05, duration.inMilliseconds / 1000.0);
      final wavBytes = sf2.synthesizeNoteWav(
        midiPitch: midiPitch,
        durationSeconds: durationSec,
      );
      await playPcmWav(wavBytes, volume: clampedVolume);
      return;
    }

    try {
      final wavBytes = PcmWavSynthesizer.generateMusicalNoteWav(
        frequency: frequency,
        durationMs: duration.inMilliseconds,
      );
      await _noteChannel.setVolume(clampedVolume);
      await _noteChannel.loadSource(
        bytes: wavBytes,
        loop: false,
        title: 'Note',
      );
      await _noteChannel.play();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error reproduciendo nota musical',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Sintetiza y reproduce una nota MIDI usando el servicio SoundFont inyectado.
  Future<void> playSoundFontNote({
    required int midiPitch,
    int? patch,
    int bank = 0,
    Duration duration = const Duration(milliseconds: 800),
    int velocity = 100,
    double volume = 0.8,
  }) async {
    final sf2 = _soundFontSynthesizer;
    if (sf2 == null) {
      throw StateError(
        'No se inyecto ISoundFontSynthesizerService en AudioSynthesizerService.',
      );
    }
    if (patch != null) {
      if (sf2 is SoundFontSynthesizerService) {
        sf2.selectPreset(patch: patch, bank: bank);
      } else {
        sf2.selectPatch(patch);
      }
    }
    final wavBytes = sf2.synthesizeNoteWav(
      midiPitch: midiPitch,
      durationSeconds: math.max(0.05, duration.inMilliseconds / 1000.0),
      velocity: velocity,
    );
    await playPcmWav(wavBytes, volume: volume);
  }

  @override
  Future<void> playPcmWav(Uint8List wavBytes, {double volume = 0.8}) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    if (clampedVolume <= 0.001 || wavBytes.isEmpty) return;

    if (isUsingNativeEngine) {
      _ensureNativeDuplexIfConfigured();
      try {
        final decoded = await _decodeWavBuffers(wavBytes);
        if (decoded == null) return;
        _nativeAudioEngine!.playPcmClip(
          left: decoded.left,
          right: decoded.right,
          sourceSampleRate: decoded.sampleRate,
          gain: clampedVolume,
          loop: false,
          category: TunnerClipCategory.sfxNote,
          trackIndex: NativeAudioEngineFfi.trackPcmClips,
        );
      } catch (e, st) {
        StudioDebugLogger.instance.warning(
          'AudioSynthesizerService',
          'Error decodificando PCM WAV para motor nativo',
          error: e,
          stackTrace: st,
        );
      }
      return;
    }

    try {
      final effectiveBytes = await _ensureWavBytes(wavBytes);
      await _noteChannel.setVolume(clampedVolume);
      await _noteChannel.loadSource(
        bytes: effectiveBytes,
        loop: false,
        title: 'PCM WAV',
      );
      await _noteChannel.play();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error emitiendo audio PCM WAV',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  bool get isDroneLoopPlaying => _isDroneLoopPlaying;

  @override
  Future<void> startDroneLoop(Uint8List wavBytes, {double volume = 0.7}) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    _isDroneLoopPlaying = true;

    if (isUsingNativeEngine) {
      _ensureNativeDuplexIfConfigured();
      try {
        final decoded = await _decodeWavBuffers(wavBytes);
        if (decoded == null) return;
        final slotId = _nativeAudioEngine!.playPcmClip(
          left: decoded.left,
          right: decoded.right,
          sourceSampleRate: decoded.sampleRate,
          gain: clampedVolume,
          loop: true,
          category: TunnerClipCategory.drone,
          trackIndex: NativeAudioEngineFfi.trackDrone,
        );
        final droneCh = _droneChannel;
        if (droneCh is NativeStudioAudioChannel) {
          droneCh.syncExternalPlayback(
            playing: true,
            loop: true,
            title: 'Drone Loop',
            volume: clampedVolume,
            activeSlotId: slotId,
          );
        }
      } catch (e, st) {
        StudioDebugLogger.instance.warning(
          'AudioSynthesizerService',
          'Error iniciando bucle de dron en motor nativo',
          error: e,
          stackTrace: st,
        );
      }
      return;
    }

    try {
      final effectiveBytes = await _ensureWavBytes(wavBytes);
      await _droneChannel.setVolume(clampedVolume);
      await _droneChannel.loadSource(
        bytes: effectiveBytes,
        loop: true,
        title: 'Drone Loop',
      );
      await _droneChannel.play();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error iniciando bucle de dron',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> stopDroneLoop() async {
    _isDroneLoopPlaying = false;

    if (isUsingNativeEngine) {
      _nativeAudioEngine!.stopClipsByCategory(TunnerClipCategory.drone);
      final droneCh = _droneChannel;
      if (droneCh is NativeStudioAudioChannel) {
        droneCh.syncExternalPlayback(playing: false);
      }
      return;
    }

    try {
      await _droneChannel.stop();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'AudioSynthesizerService',
        'Error deteniendo dron',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Indica si el servicio creo su propio motor de audio (no inyectado).
  bool get ownsEngine => _ownsEngine;

  @override
  void dispose() {
    _isDroneLoopPlaying = false;
    _isDiapasonPlaying = false;

    if (_isUsingNativeEngine &&
        _nativeAudioEngine != null &&
        _nativeAudioEngine.isNativeAvailable) {
      _nativeAudioEngine.stopClipsByCategory(TunnerClipCategory.drone);
      _nativeAudioEngine.stopPolyNotes();
      _nativeAudioEngine.setTrackSineSource(
        NativeAudioEngineFfi.trackDiapason,
        frequencyHz: 0.0,
        amplitude: 0.0,
        active: false,
      );
    }

    if (_ownsClick || _ownsEngine) {
      unawaited(_clickChannel.dispose());
    } else {
      unawaited(_clickChannel.stop());
    }
    if (_ownsDiapason || _ownsEngine) {
      unawaited(_diapasonChannel.dispose());
    } else {
      unawaited(_diapasonChannel.stop());
    }
    if (_ownsNote || _ownsEngine) {
      unawaited(_noteChannel.dispose());
    } else {
      unawaited(_noteChannel.stop());
    }
    if (_ownsDrone || _ownsEngine) {
      unawaited(_droneChannel.dispose());
    } else {
      unawaited(_droneChannel.stop());
    }

    if (_ownsEngine && _audioEngine is NativeStudioAudioEngine) {
      unawaited(_audioEngine.dispose());
    }
    if (_ownsNativeSequencer) {
      _nativeSequencer?.dispose();
    }
    if (_ownsNativeEngine) {
      _nativeAudioEngine?.dispose();
    }
  }
}
