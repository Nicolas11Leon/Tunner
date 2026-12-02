import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../../../core/domain/theory/theory.dart';
import '../domain/pcm_wav_synthesizer.dart';
import '../domain/sf2/sf2_models.dart';
import '../domain/sf2/sf2_parser.dart';
import '../domain/sf2/sf2_wavetable_oscillator.dart';
import '../domain/sf2/tunner_acoustic_soundfont_bank.dart';
import '../domain/sf2/i_soundfont_synthesizer_service.dart';

export '../domain/sf2/i_soundfont_synthesizer_service.dart';

/// Servicio de aplicación e infraestructura para la síntesis de audio SoundFont SF2.
/// Maneja la carga de bancos, selección de preset y renderizado de notas a buffers WAV canónicos.
class SoundFontSynthesizerService implements ISoundFontSynthesizerService {
  SoundFontSynthesizerService({Sf2SoundFont? initialBank})
    : _activeSoundFont =
          initialBank ??
          TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();

  Sf2SoundFont _activeSoundFont;
  int _activePatch = 0; // Default: Grand Piano (GM #0)
  final Sf2WavetableOscillator _oscillator = const Sf2WavetableOscillator();
  final Sf2Parser _parser = const Sf2Parser();

  @override
  Sf2SoundFont get activeSoundFont => _activeSoundFont;
  @override
  int get activePatch => _activePatch;
  @override
  List<Sf2Preset> get availablePresets => _activeSoundFont.presets;

  /// Cambia el banco activo parseando un archivo `.sf2` externo.
  @override
  @Deprecated('Bloquea el hilo llamador; usar loadSoundFontFromBytesAsync.')
  void loadSoundFontFromBytes(Uint8List sf2Bytes) {
    try {
      final parsed = _parser.parse(sf2Bytes);
      _activeSoundFont = parsed;
      _activePatch = parsed.presets.isNotEmpty ? parsed.presets.first.patch : 0;
    } catch (e) {
      // Si falla la carga del binario, preservar el banco esencial seguro
      rethrow;
    }
  }

  static Future<Sf2SoundFont> _parseSoundFontInIsolate(Uint8List sf2Bytes) {
    return runInBackground(() => const Sf2Parser().parse(sf2Bytes));
  }

  /// Cambia el banco activo parseando un archivo `.sf2` externo fuera del hilo UI.
  ///
  /// El parseo corre en un Isolate secundario (`runInBackground`; en
  /// Flutter web se ejecuta en el mismo hilo). Los bytes de entrada se copian
  /// al Isolate: el pico transitorio es 2x el tamano del `.sf2` (ver
  /// `DOC-PERF-2026-107`, seccion 4.4). Si el parseo falla, el banco activo se
  /// conserva intacto.
  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) async {
    final parsed = await _parseSoundFontInIsolate(sf2Bytes);
    _activeSoundFont = parsed;
    _activePatch = parsed.presets.isNotEmpty ? parsed.presets.first.patch : 0;
  }

  /// Restablece el banco SoundFont al esencial de Tunner.
  @override
  void resetToEssentialsBank() {
    _activeSoundFont =
        TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();
    _activePatch = 0;
  }

  /// Selecciona el instrumento activo por su número de patch.
  @override
  void selectPatch(int patch) {
    _activePatch = patch;
  }

  /// Sintetiza una nota instrumental a un arreglo canónico de bytes WAV PCM de 16 bits.
  @override
  Uint8List synthesizeNoteWav({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
    int sampleRate = 44100,
  }) {
    final preset = _activeSoundFont.findPreset(_activePatch);
    if (preset == null || _activeSoundFont.sampleHeaders.isEmpty) {
      // Fallback a tono senoidal en PCM
      return _generateFallbackWav(
        midiPitch: midiPitch,
        durationSeconds: durationSeconds,
        sampleRate: sampleRate,
      );
    }

    // Buscar zona del preset correspondiente a la nota
    Sf2Zone? matchingPresetZone;
    for (final zone in preset.zones) {
      if (zone.keyRange.contains(midiPitch) &&
          zone.velRange.contains(velocity)) {
        matchingPresetZone = zone;
        break;
      }
    }

    final instrumentId =
        matchingPresetZone?.instrumentId ??
        (preset.zones.isNotEmpty ? preset.zones.first.instrumentId : 0);

    Sf2Instrument? inst;
    if (instrumentId != null &&
        instrumentId < _activeSoundFont.instruments.length) {
      inst = _activeSoundFont.instruments[instrumentId];
    } else if (_activeSoundFont.instruments.isNotEmpty) {
      inst = _activeSoundFont.instruments.first;
    }

    Sf2Zone? matchingInstZone;
    if (inst != null) {
      for (final zone in inst.zones) {
        if (zone.keyRange.contains(midiPitch) &&
            zone.velRange.contains(velocity)) {
          matchingInstZone = zone;
          break;
        }
      }
      matchingInstZone ??= inst.zones.isNotEmpty ? inst.zones.first : null;
    }

    final sampleId = matchingInstZone?.sampleId ?? 0;
    if (sampleId >= _activeSoundFont.sampleHeaders.length) {
      return _generateFallbackWav(
        midiPitch: midiPitch,
        durationSeconds: durationSeconds,
        sampleRate: sampleRate,
      );
    }

    final sampleHeader = _activeSoundFont.sampleHeaders[sampleId];

    final combinedGens = <int, int>{};
    if (matchingPresetZone != null) {
      combinedGens.addAll(matchingPresetZone.generators);
    }
    if (matchingInstZone != null) {
      combinedGens.addAll(matchingInstZone.generators);
    }

    double delaySec = 0.001;
    double attackSec = 0.015;
    double holdSec = 0.010;
    double decaySec = 0.400;
    double sustainLev = 0.40;
    double releaseSec = 0.080;

    if (combinedGens.containsKey(Sf2GeneratorType.delayVolEnv)) {
      delaySec = Sf2EnvelopeParams.timecentsToSeconds(
        combinedGens[Sf2GeneratorType.delayVolEnv]!,
      );
    }
    if (combinedGens.containsKey(Sf2GeneratorType.attackVolEnv)) {
      attackSec = Sf2EnvelopeParams.timecentsToSeconds(
        combinedGens[Sf2GeneratorType.attackVolEnv]!,
      );
    }
    if (combinedGens.containsKey(Sf2GeneratorType.holdVolEnv)) {
      holdSec = Sf2EnvelopeParams.timecentsToSeconds(
        combinedGens[Sf2GeneratorType.holdVolEnv]!,
      );
    }
    if (combinedGens.containsKey(Sf2GeneratorType.decayVolEnv)) {
      decaySec = Sf2EnvelopeParams.timecentsToSeconds(
        combinedGens[Sf2GeneratorType.decayVolEnv]!,
      );
    }
    if (combinedGens.containsKey(Sf2GeneratorType.sustainVolEnv)) {
      sustainLev = Sf2EnvelopeParams.centibelsToGain(
        combinedGens[Sf2GeneratorType.sustainVolEnv]!,
      );
    }
    if (combinedGens.containsKey(Sf2GeneratorType.releaseVolEnv)) {
      releaseSec = Sf2EnvelopeParams.timecentsToSeconds(
        combinedGens[Sf2GeneratorType.releaseVolEnv]!,
      );
    }

    final envelope = Sf2EnvelopeParams(
      delaySeconds: delaySec,
      attackSeconds: attackSec,
      holdSeconds: holdSec,
      decaySeconds: decaySec,
      sustainLevel: sustainLev,
      releaseSeconds: releaseSec,
    );

    final samples = _oscillator.renderNoteSamples(
      sampleData: _activeSoundFont.sampleData,
      header: sampleHeader,
      targetMidiPitch: midiPitch,
      durationSeconds: durationSeconds,
      outputSampleRate: sampleRate,
      velocity: velocity,
      envelope: envelope,
    );

    return _floatSamplesToWavBytes(samples, sampleRate: sampleRate);
  }

  static Uint8List _floatSamplesToWavBytes(
    Float64List samples, {
    int sampleRate = 44100,
  }) {
    final pcmBytes = Int16List(samples.length);
    for (int i = 0; i < samples.length; i++) {
      final s = samples[i].clamp(-32767.0, 32767.0).round();
      pcmBytes[i] = s;
    }

    final pcmByteData = pcmBytes.buffer.asUint8List();
    final header = PcmWavSynthesizer.buildWavHeader(
      pcmDataBytes: pcmByteData.length,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );

    final outBuilder = BytesBuilder(copy: false);
    outBuilder.add(header);
    outBuilder.add(pcmByteData);
    return outBuilder.takeBytes();
  }

  static Uint8List _generateFallbackWav({
    required int midiPitch,
    required double durationSeconds,
    required int sampleRate,
  }) {
    final freq = PitchConverter.midiToFrequency(midiPitch);
    final totalSamples = (durationSeconds * sampleRate).round();
    final samples = Float64List(totalSamples);

    for (int i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final env = (1.0 - (i / totalSamples)).clamp(0.0, 1.0);
      samples[i] = math.sin(2.0 * math.pi * freq * t) * env * 24000.0;
    }

    return _floatSamplesToWavBytes(samples, sampleRate: sampleRate);
  }
}
