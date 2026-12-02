import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_channel.dart';
import '../../../core/audio/infrastructure/studio_audio_engine.dart';
import '../domain/i_audio_synthesizer_service.dart';
import '../domain/pcm_wav_synthesizer.dart';
import 'soundfont_synthesizer_service.dart';

/// Implementación de infraestructura para la reproducción de clics de metrónomo, diapasón
/// y notas tonales mediante el motor canónico central [IStudioAudioEngine].
class AudioSynthesizerService implements IAudioSynthesizerService {
  final IStudioAudioEngine _audioEngine;
  final ISoundFontSynthesizerService? _soundFontSynthesizer;
  final IStudioAudioChannel _clickChannel;
  final IStudioAudioChannel _diapasonChannel;
  final IStudioAudioChannel _noteChannel;
  final IStudioAudioChannel _droneChannel;
  final bool _ownsEngine;
  final bool _ownsClick;
  final bool _ownsDiapason;
  final bool _ownsNote;
  final bool _ownsDrone;

  // Buffers PCM pre-calculados en memoria RAM para rendimiento instantáneo
  late final Uint8List _downbeatBytes;
  late final Uint8List _offbeatBytes;

  bool _isDiapasonPlaying = false;
  double _activeDiapasonFrequency = 0.0;
  bool _isDroneLoopPlaying = false;

  factory AudioSynthesizerService({
    IStudioAudioEngine? audioEngine,
    ISoundFontSynthesizerService? soundFontSynthesizer,
    AudioPlayer? clickPlayer,
    AudioPlayer? diapasonPlayer,
    AudioPlayer? notePlayer,
    AudioPlayer? dronePlayer,
    AudioPlayer Function()? playerFactory,
    bool disablePlatformPlugin = false,
  }) {
    final resolvedEngine =
        audioEngine ??
        (disablePlatformPlugin
            ? MemoryStudioAudioEngine()
            : StudioAudioEngine());
    final useCustomClick =
        clickPlayer != null || (audioEngine == null && playerFactory != null);
    final useCustomDiapason =
        diapasonPlayer != null ||
        (audioEngine == null && playerFactory != null);
    final useCustomNote =
        notePlayer != null || (audioEngine == null && playerFactory != null);
    final useCustomDrone =
        dronePlayer != null || (audioEngine == null && playerFactory != null);
    return AudioSynthesizerService._(
      audioEngine: resolvedEngine,
      soundFontSynthesizer: soundFontSynthesizer,
      ownsEngine: audioEngine == null,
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
    );
  }

  AudioSynthesizerService._({
    required IStudioAudioEngine audioEngine,
    ISoundFontSynthesizerService? soundFontSynthesizer,
    required bool ownsEngine,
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
       _ownsEngine = ownsEngine,
       _clickChannel = clickChannel,
       _ownsClick = ownsClick,
       _diapasonChannel = diapasonChannel,
       _ownsDiapason = ownsDiapason,
       _noteChannel = noteChannel,
       _ownsNote = ownsNote,
       _droneChannel = droneChannel,
       _ownsDrone = ownsDrone {
    _downbeatBytes = PcmWavSynthesizer.generateMetronomeClickWav(
      isDownbeat: true,
    );
    _offbeatBytes = PcmWavSynthesizer.generateMetronomeClickWav(
      isDownbeat: false,
    );
  }

  /// Retorna la instancia del motor de audio central que orquesta los canales del sintetizador.
  IStudioAudioEngine get audioEngine => _audioEngine;

  @override
  bool get isDiapasonPlaying => _isDiapasonPlaying;

  @override
  double get activeDiapasonFrequency => _activeDiapasonFrequency;

  @override
  Future<void> playMetronomeClick({
    required bool isDownbeat,
    double volume = 1.0,
  }) async {
    final clampedVolume = volume.clamp(0.0, 1.0);
    if (clampedVolume <= 0.001) return;

    final bytes = isDownbeat ? _downbeatBytes : _offbeatBytes;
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

    try {
      await _noteChannel.setVolume(clampedVolume);
      await _noteChannel.loadSource(
        bytes: wavBytes,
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

    try {
      await _droneChannel.setVolume(clampedVolume);
      await _droneChannel.loadSource(
        bytes: wavBytes,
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

  /// Indica si el servicio creó su propio motor de audio (no inyectado).
  bool get ownsEngine => _ownsEngine;

  @override
  void dispose() {
    // Los canales quedan detenidos o liberados: el estado reportado debe
    // reflejarlo para no anunciar un dron o diapasón inexistente.
    _isDroneLoopPlaying = false;
    _isDiapasonPlaying = false;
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
  }
}
