import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../../../core/domain/theory/theory.dart';
import '../domain/offline_score_wav_renderer.dart';
import '../domain/sf2/sf2_models.dart';
import '../domain/sf2/sf2_parser.dart';
import '../domain/sf2/sf2_wavetable_oscillator.dart';
import '../domain/sf2/tunner_acoustic_soundfont_bank.dart';
import 'tiny_soundfont_ffi.dart';

export '../domain/sf2/i_soundfont_synthesizer_service.dart';

/// Sesion offline dedicada respaldada por una instancia aislada de [TinySoundFontFfi].
class _TinySoundFontOfflineSession implements IOfflineSynthPoolSession {
  final TinySoundFontFfi _tiny;
  Float32List _scratchLeft = Float32List(1024);
  Float32List _scratchRight = Float32List(1024);

  _TinySoundFontOfflineSession(this._tiny);

  @override
  int get sampleRate => _tiny.sampleRate;

  @override
  bool hasPreset({required int bank, required int preset}) =>
      _tiny.hasPreset(bank: bank, preset: preset);

  @override
  void noteOn({
    required int bank,
    required int preset,
    required int midiKey,
    required double velocity,
  }) {
    _tiny.noteOn(
      bank: bank,
      preset: preset,
      midiKey: midiKey,
      velocity: velocity,
    );
  }

  @override
  void noteOff({required int bank, required int preset, required int midiKey}) {
    _tiny.noteOff(bank: bank, preset: preset, midiKey: midiKey);
  }

  @override
  void reset() {
    _tiny.reset();
  }

  @override
  void renderStereoBlock({
    required Float64List leftOut,
    required Float64List rightOut,
    required int frameCount,
  }) {
    if (frameCount <= 0) return;
    if (_scratchLeft.length < frameCount) {
      _scratchLeft = Float32List(frameCount);
      _scratchRight = Float32List(frameCount);
    }
    _tiny.renderPlanarInto(
      _scratchLeft,
      _scratchRight,
      frameCount: frameCount,
      mixIntoExisting: false,
    );
    for (int i = 0; i < frameCount; i++) {
      leftOut[i] = _scratchLeft[i];
      rightOut[i] = _scratchRight[i];
    }
  }

  @override
  void dispose() {
    _tiny.dispose();
  }
}

/// Servicio de aplicación e infraestructura para la síntesis de audio SoundFont SF2.
/// Maneja la carga de bancos, selección de preset y renderizado de notas a buffers WAV canónicos.
///
/// Cuando se solicita un archivo `.sf2` real mediante [fromSoundFontFile], [loadSoundFontFileAsync]
/// o `preferNativeTinySoundFont: true`, delega la sintesis estereo SF2 2.04 a [TinySoundFontFfi]
/// sin fallback silencioso ante presets inexistentes.
class SoundFontSynthesizerService
    implements IOfflineRenderCapableSoundFontService {
  SoundFontSynthesizerService({
    Sf2SoundFont? initialBank,
    this.preferNativeTinySoundFont = false,
  }) : _activeSoundFont =
           initialBank ??
           TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();

  /// Crea un servicio respaldado por TinySoundFont nativo cargando un archivo `.sf2` real.
  factory SoundFontSynthesizerService.fromSoundFontFile(
    String filePath, {
    int sampleRate = 44100,
    int maxVoices = 64,
    String? customLibraryPath,
  }) {
    final tiny = TinySoundFontFfi.fromFile(
      filePath,
      sampleRate: sampleRate,
      maxVoices: maxVoices,
      customLibraryPath: customLibraryPath,
    );
    final service = SoundFontSynthesizerService(
      initialBank: _buildMetadataSoundFont(
        name: filePath.split(Platform.pathSeparator).last,
        presets: tiny.listPresets(),
      ),
      preferNativeTinySoundFont: true,
    );
    service._sourceFilePath = filePath;
    service._sourceBytes = null;
    service._customLibraryPath = customLibraryPath;
    service._attachNativeSynth(tiny);
    return service;
  }

  /// Crea un servicio respaldado por TinySoundFont nativo cargando un buffer `.sf2` en memoria.
  factory SoundFontSynthesizerService.fromSoundFontBytes(
    Uint8List sf2Bytes, {
    int sampleRate = 44100,
    int maxVoices = 64,
    String? customLibraryPath,
  }) {
    final tiny = TinySoundFontFfi.fromBytes(
      sf2Bytes,
      sampleRate: sampleRate,
      maxVoices: maxVoices,
      customLibraryPath: customLibraryPath,
    );
    final service = SoundFontSynthesizerService(
      initialBank: _buildMetadataSoundFont(
        name: 'SoundFont Memory Bank',
        presets: tiny.listPresets(),
      ),
      preferNativeTinySoundFont: true,
    );
    service._sourceFilePath = null;
    service._sourceBytes = Uint8List.fromList(sf2Bytes);
    service._customLibraryPath = customLibraryPath;
    service._attachNativeSynth(tiny);
    return service;
  }

  final bool preferNativeTinySoundFont;
  Sf2SoundFont _activeSoundFont;
  int _activeBank = 0;
  int _activePatch = 0; // Default: Grand Piano (GM #0)
  TinySoundFontFfi? _tinySoundFont;
  String? _sourceFilePath;
  Uint8List? _sourceBytes;
  String? _customLibraryPath;
  final Sf2WavetableOscillator _oscillator = const Sf2WavetableOscillator();
  final Sf2Parser _parser = const Sf2Parser();

  @override
  Sf2SoundFont get activeSoundFont => _activeSoundFont;
  int get activeBank => _activeBank;
  @override
  int get activePatch => _activePatch;
  @override
  List<Sf2Preset> get availablePresets => _activeSoundFont.presets;
  bool get isUsingNativeTinySoundFont =>
      _tinySoundFont != null && _tinySoundFont!.isLoaded;
  @override
  bool get hasNativeSoundFontBackend => isUsingNativeTinySoundFont;
  TinySoundFontFfi? get nativeTinySoundFont => _tinySoundFont;
  String? get nativeSourceFilePath => _sourceFilePath;
  Uint8List? get nativeSourceBytes => _sourceBytes;
  String? get nativeCustomLibraryPath => _customLibraryPath;

  @override
  IOfflineSynthPoolSession? createDedicatedOfflineSession({
    required int sampleRate,
    int maxVoices = 64,
  }) {
    final tiny = _tinySoundFont;
    if (tiny == null || !tiny.isLoaded) return null;
    final cloned = tiny.cloneForOfflineRender(
      sampleRate: sampleRate,
      maxVoices: maxVoices,
    );
    return _TinySoundFontOfflineSession(cloned);
  }

  static Sf2SoundFont _buildMetadataSoundFont({
    required String name,
    required List<TinySoundFontPresetInfo> presets,
  }) {
    return Sf2SoundFont(
      soundFontName: name,
      presets: presets
          .map(
            (p) => Sf2Preset(
              name: p.name,
              patch: p.presetNumber,
              bank: p.bank,
              zones: const [],
            ),
          )
          .toList(growable: false),
      instruments: const [],
      sampleHeaders: const [],
      sampleData: Int16List(0),
    );
  }

  void _attachNativeSynth(TinySoundFontFfi tiny) {
    _tinySoundFont?.dispose();
    _tinySoundFont = tiny;
    if (tiny.hasPreset(bank: 0, preset: 0)) {
      _activeBank = 0;
      _activePatch = 0;
    } else if (_activeSoundFont.presets.isNotEmpty) {
      _activeBank = _activeSoundFont.presets.first.bank;
      _activePatch = _activeSoundFont.presets.first.patch;
    } else {
      _activeBank = 0;
      _activePatch = 0;
    }
  }

  /// Cambia el banco activo parseando un archivo `.sf2` externo.
  @override
  @Deprecated('Bloquea el hilo llamador; usar loadSoundFontFromBytesAsync.')
  void loadSoundFontFromBytes(Uint8List sf2Bytes) {
    try {
      final parsed = _parser.parse(sf2Bytes);
      _tinySoundFont?.dispose();
      _tinySoundFont = null;
      _activeSoundFont = parsed;
      _activeBank = parsed.presets.isNotEmpty ? parsed.presets.first.bank : 0;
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
  /// Si [preferNativeTinySoundFont] es true, decodifica ademas el banco con
  /// [TinySoundFontFfi] para sintesis estereo SF2 2.04 completa. Si el parseo
  /// falla, el banco activo previo se conserva intacto.
  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) async {
    if (preferNativeTinySoundFont) {
      final tiny = TinySoundFontFfi.fromBytes(sf2Bytes);
      _sourceFilePath = null;
      _sourceBytes = Uint8List.fromList(sf2Bytes);
      _customLibraryPath = null;
      _activeSoundFont = _buildMetadataSoundFont(
        name: 'SoundFont Memory Bank',
        presets: tiny.listPresets(),
      );
      _attachNativeSynth(tiny);
      return;
    }

    final parsed = await _parseSoundFontInIsolate(sf2Bytes);
    _tinySoundFont?.dispose();
    _tinySoundFont = null;
    _sourceFilePath = null;
    _sourceBytes = null;
    _customLibraryPath = null;
    _activeSoundFont = parsed;
    _activeBank = parsed.presets.isNotEmpty ? parsed.presets.first.bank : 0;
    _activePatch = parsed.presets.isNotEmpty ? parsed.presets.first.patch : 0;
  }

  /// Carga un archivo `.sf2` real desde disco mediante TinySoundFont nativo.
  Future<void> loadSoundFontFileAsync(
    String filePath, {
    int sampleRate = 44100,
    int maxVoices = 64,
    String? customLibraryPath,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw TinySoundFontException(
        'No existe el archivo SoundFont: $filePath',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    final bytes = await file.readAsBytes();
    final tiny = TinySoundFontFfi.fromBytes(
      bytes,
      sampleRate: sampleRate,
      maxVoices: maxVoices,
      customLibraryPath: customLibraryPath,
    );
    _sourceFilePath = filePath;
    _sourceBytes = bytes;
    _customLibraryPath = customLibraryPath;
    _activeSoundFont = _buildMetadataSoundFont(
      name: filePath.split(Platform.pathSeparator).last,
      presets: tiny.listPresets(),
    );
    _attachNativeSynth(tiny);
  }

  /// Restablece el banco SoundFont al esencial de Tunner.
  @override
  void resetToEssentialsBank() {
    _tinySoundFont?.dispose();
    _tinySoundFont = null;
    _sourceFilePath = null;
    _sourceBytes = null;
    _customLibraryPath = null;
    _activeSoundFont =
        TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();
    _activeBank = 0;
    _activePatch = 0;
  }

  /// Selecciona preset por numero de patch y banco.
  /// En modo TinySoundFont nativo valida existencia y falla explicitamente si no existe.
  void selectPreset({required int patch, int bank = 0}) {
    if (isUsingNativeTinySoundFont) {
      if (!_tinySoundFont!.hasPreset(bank: bank, preset: patch)) {
        throw TinySoundFontPresetNotFoundException(
          bank: bank,
          presetNumber: patch,
        );
      }
    }
    _activeBank = bank;
    _activePatch = patch;
  }

  /// Selecciona el instrumento activo por su número de patch.
  @override
  void selectPatch(int patch) {
    selectPreset(patch: patch, bank: _activeBank);
  }

  void dispose() {
    _tinySoundFont?.dispose();
    _tinySoundFont = null;
  }

  /// Sintetiza una nota instrumental a un arreglo canónico de bytes WAV PCM de 16 bits.
  @override
  Uint8List synthesizeNoteWav({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
    int sampleRate = 44100,
  }) {
    if (isUsingNativeTinySoundFont) {
      final tiny = _tinySoundFont!;
      if (tiny.sampleRate != sampleRate && sampleRate > 0) {
        tiny.sampleRate = sampleRate;
      }
      return tiny.renderNoteStereoWav(
        bank: _activeBank,
        preset: _activePatch,
        midiKey: midiPitch,
        velocity: velocity,
        durationSeconds: durationSeconds,
      );
    }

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
    return CanonicalWavCodec.encodeMono(
      samples,
      sampleRate: sampleRate,
      format: WavSampleFormat.pcm16,
      inputScale: 32768.0,
    );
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
