@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import 'native_audio_engine_ffi.dart';

/// Codigos de resultado sincronizados con `native/engine/tunner_sf2_synth.h`.
abstract final class TinySoundFontErrorCode {
  static const int ok = 0;
  static const int invalidArg = -1;
  static const int presetNotFound = -2;
  static const int voiceAlloc = -3;
  static const int loadFailed = -4;
  static const int queueFull = -5;
}

/// Excepcion base para fallos explicitos del sintetizador TinySoundFont nativo.
class TinySoundFontException implements Exception {
  final int errorCode;
  final String message;

  const TinySoundFontException(this.message, {this.errorCode = -1});

  @override
  String toString() => 'TinySoundFontException($errorCode): $message';
}

/// Excepcion explicita emitida cuando un par (banco, preset) no existe en el SF2.
/// Garantiza ausencia total de fallback silencioso tanto en C como en Dart.
class TinySoundFontPresetNotFoundException extends TinySoundFontException {
  final int bank;
  final int presetNumber;

  TinySoundFontPresetNotFoundException({
    required this.bank,
    required this.presetNumber,
    String? message,
  }) : super(
         message ??
             'Preset SF2 inexistente para bank=$bank, preset=$presetNumber.',
         errorCode: TinySoundFontErrorCode.presetNotFound,
       );
}

/// Metadatos de un preset contenido en un SoundFont (.sf2) cargado.
class TinySoundFontPresetInfo {
  final int index;
  final int bank;
  final int presetNumber;
  final String name;

  const TinySoundFontPresetInfo({
    required this.index,
    required this.bank,
    required this.presetNumber,
    required this.name,
  });

  bool get isPercussionBank => bank == 128;
}

/// Buffer estereo planar en punto flotante renderizado por TinySoundFont.
class TinySoundFontStereoBuffer {
  final Float32List left;
  final Float32List right;
  final int sampleRate;

  const TinySoundFontStereoBuffer({
    required this.left,
    required this.right,
    required this.sampleRate,
  });
}

@Native<Pointer<Void> Function(Pointer<Utf8>, Uint32, Int32)>(
  symbol: 'tunner_sf2_create_from_file',
)
external Pointer<Void> _nativeCreateFromFile(
  Pointer<Utf8> sf2Path,
  int sampleRate,
  int maxVoices,
);

@Native<Pointer<Void> Function(Pointer<Uint8>, Uint32, Uint32, Int32)>(
  symbol: 'tunner_sf2_create_from_memory',
)
external Pointer<Void> _nativeCreateFromMemory(
  Pointer<Uint8> data,
  int sizeBytes,
  int sampleRate,
  int maxVoices,
);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_destroy')
external void _nativeDestroy(Pointer<Void> synth);

@Native<Uint32 Function(Pointer<Void>)>(symbol: 'tunner_sf2_get_sample_rate')
external int _nativeGetSampleRate(Pointer<Void> synth);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_set_sample_rate',
)
external int _nativeSetSampleRate(Pointer<Void> synth, int sampleRate);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sf2_get_preset_count')
external int _nativeGetPresetCount(Pointer<Void> synth);

@Native<Int32 Function(Pointer<Void>, Int32, Int32)>(
  symbol: 'tunner_sf2_get_preset_index',
)
external int _nativeGetPresetIndex(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
);

@Native<
  Int32 Function(
    Pointer<Void>,
    Int32,
    Pointer<Int32>,
    Pointer<Int32>,
    Pointer<Utf8>,
    Uint32,
  )
>(symbol: 'tunner_sf2_get_preset_info')
external int _nativeGetPresetInfo(
  Pointer<Void> synth,
  int presetIndex,
  Pointer<Int32> outBank,
  Pointer<Int32> outPresetNumber,
  Pointer<Utf8> outName,
  int outNameCapacity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Pointer<Utf8>, Uint32)>(
  symbol: 'tunner_sf2_get_preset_name',
)
external int _nativeGetPresetName(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
  Pointer<Utf8> outName,
  int outNameCapacity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32, Float)>(
  symbol: 'tunner_sf2_note_on',
)
external int _nativeNoteOn(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
  int midiKey,
  double velocity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32)>(
  symbol: 'tunner_sf2_note_off',
)
external int _nativeNoteOff(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
  int midiKey,
);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_note_off_all')
external void _nativeNoteOffAll(Pointer<Void> synth);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_reset')
external void _nativeReset(Pointer<Void> synth);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sf2_active_voice_count')
external int _nativeActiveVoiceCount(Pointer<Void> synth);

@Native<Int32 Function(Pointer<Void>, Float)>(
  symbol: 'tunner_sf2_set_global_gain_db',
)
external int _nativeSetGlobalGainDb(Pointer<Void> synth, double gainDb);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Uint32, Int32)>(
  symbol: 'tunner_sf2_render_interleaved',
)
external int _nativeRenderInterleaved(
  Pointer<Void> synth,
  Pointer<Float> stereoOut,
  int frameCount,
  int mixIntoExisting,
);

@Native<
  Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32, Int32)
>(symbol: 'tunner_sf2_render_planar')
external int _nativeRenderPlanar(
  Pointer<Void> synth,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int frameCount,
  int mixIntoExisting,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32, Float)>(
  symbol: 'tunner_sf2_enqueue_note_on',
)
external int _nativeEnqueueNoteOn(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
  int midiKey,
  double velocity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32)>(
  symbol: 'tunner_sf2_enqueue_note_off',
)
external int _nativeEnqueueNoteOff(
  Pointer<Void> synth,
  int bank,
  int presetNumber,
  int midiKey,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_attach_to_engine_track',
)
external int _nativeAttachToEngineTrack(
  Pointer<Void> synth,
  Pointer<Void> engine,
  int trackIndex,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_detach_from_engine_track',
)
external int _nativeDetachFromEngineTrack(Pointer<Void> engine, int trackIndex);

typedef _CreateFromFileC = Pointer<Void> Function(Pointer<Utf8>, Uint32, Int32);
typedef _CreateFromFileDart = Pointer<Void> Function(Pointer<Utf8>, int, int);
typedef _CreateFromMemoryC =
    Pointer<Void> Function(Pointer<Uint8>, Uint32, Uint32, Int32);
typedef _CreateFromMemoryDart =
    Pointer<Void> Function(Pointer<Uint8>, int, int, int);
typedef _DestroyC = Void Function(Pointer<Void>);
typedef _DestroyDart = void Function(Pointer<Void>);
typedef _GetSampleRateC = Uint32 Function(Pointer<Void>);
typedef _GetSampleRateDart = int Function(Pointer<Void>);
typedef _SetSampleRateC = Int32 Function(Pointer<Void>, Uint32);
typedef _SetSampleRateDart = int Function(Pointer<Void>, int);
typedef _GetPresetCountC = Int32 Function(Pointer<Void>);
typedef _GetPresetCountDart = int Function(Pointer<Void>);
typedef _GetPresetIndexC = Int32 Function(Pointer<Void>, Int32, Int32);
typedef _GetPresetIndexDart = int Function(Pointer<Void>, int, int);
typedef _GetPresetInfoC =
    Int32 Function(
      Pointer<Void>,
      Int32,
      Pointer<Int32>,
      Pointer<Int32>,
      Pointer<Utf8>,
      Uint32,
    );
typedef _GetPresetInfoDart =
    int Function(
      Pointer<Void>,
      int,
      Pointer<Int32>,
      Pointer<Int32>,
      Pointer<Utf8>,
      int,
    );
typedef _GetPresetNameC =
    Int32 Function(Pointer<Void>, Int32, Int32, Pointer<Utf8>, Uint32);
typedef _GetPresetNameDart =
    int Function(Pointer<Void>, int, int, Pointer<Utf8>, int);
typedef _NoteOnC = Int32 Function(Pointer<Void>, Int32, Int32, Int32, Float);
typedef _NoteOnDart = int Function(Pointer<Void>, int, int, int, double);
typedef _NoteOffC = Int32 Function(Pointer<Void>, Int32, Int32, Int32);
typedef _NoteOffDart = int Function(Pointer<Void>, int, int, int);
typedef _NoteOffAllC = Void Function(Pointer<Void>);
typedef _NoteOffAllDart = void Function(Pointer<Void>);
typedef _ResetC = Void Function(Pointer<Void>);
typedef _ResetDart = void Function(Pointer<Void>);
typedef _ActiveVoiceCountC = Int32 Function(Pointer<Void>);
typedef _ActiveVoiceCountDart = int Function(Pointer<Void>);
typedef _SetGlobalGainDbC = Int32 Function(Pointer<Void>, Float);
typedef _SetGlobalGainDbDart = int Function(Pointer<Void>, double);
typedef _RenderInterleavedC =
    Int32 Function(Pointer<Void>, Pointer<Float>, Uint32, Int32);
typedef _RenderInterleavedDart =
    int Function(Pointer<Void>, Pointer<Float>, int, int);
typedef _RenderPlanarC =
    Int32 Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Int32,
    );
typedef _RenderPlanarDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int, int);
typedef _AttachToTrackC = Int32 Function(Pointer<Void>, Pointer<Void>, Uint32);
typedef _AttachToTrackDart = int Function(Pointer<Void>, Pointer<Void>, int);
typedef _DetachFromTrackC = Int32 Function(Pointer<Void>, Uint32);
typedef _DetachFromTrackDart = int Function(Pointer<Void>, int);

class _TinySoundFontResources {
  Pointer<Void> synthPtr = nullptr;
  _DestroyDart? destroyFn;
  Pointer<Float>? scratchLeft;
  int scratchLeftCap = 0;
  Pointer<Float>? scratchRight;
  int scratchRightCap = 0;
  Pointer<Float>? scratchInterleaved;
  int scratchInterleavedCap = 0;

  void release() {
    if (synthPtr != nullptr && destroyFn != null) {
      destroyFn!(synthPtr);
      synthPtr = nullptr;
    }
    if (scratchLeft != null) {
      calloc.free(scratchLeft!);
      scratchLeft = null;
      scratchLeftCap = 0;
    }
    if (scratchRight != null) {
      calloc.free(scratchRight!);
      scratchRight = null;
      scratchRightCap = 0;
    }
    if (scratchInterleaved != null) {
      calloc.free(scratchInterleaved!);
      scratchInterleaved = null;
      scratchInterleavedCap = 0;
    }
  }
}

/// Wrapper FFI del sintetizador nativo TinySoundFont (`tsf.h` v0.9) compilado en `tunner_audio_engine`.
///
/// Soporta sintesis SF2 2.04 estereo completa (multiples zonas, capas de velocidad/tecla,
/// filtros resonantes, LFOs, enlaces estereo y bancos GM 0..127 + percusión 128),
/// validacion estricta sin fallback silencioso y conexion como fuente pull en [NativeAudioEngineFfi].
class TinySoundFontFfi {
  static final Finalizer<_TinySoundFontResources> _finalizer =
      Finalizer<_TinySoundFontResources>((res) => res.release());

  static const int _presetNameBufferBytes = 64;

  final _TinySoundFontResources _res = _TinySoundFontResources();
  final String? _sourceFilePath;
  final Uint8List? _sourceBytes;
  final String? _customLibraryPath;
  final int _defaultMaxVoices;
  bool _isDisposed = false;

  late final _GetSampleRateDart _getSampleRateFn;
  late final _SetSampleRateDart _setSampleRateFn;
  late final _GetPresetCountDart _getPresetCountFn;
  late final _GetPresetIndexDart _getPresetIndexFn;
  late final _GetPresetInfoDart _getPresetInfoFn;
  late final _GetPresetNameDart _getPresetNameFn;
  late final _NoteOnDart _noteOnFn;
  late final _NoteOffDart _noteOffFn;
  late final _NoteOffAllDart _noteOffAllFn;
  late final _ResetDart _resetFn;
  late final _ActiveVoiceCountDart _activeVoiceCountFn;
  late final _SetGlobalGainDbDart _setGlobalGainDbFn;
  late final _RenderInterleavedDart _renderInterleavedFn;
  late final _RenderPlanarDart _renderPlanarFn;
  late final _NoteOnDart _enqueueNoteOnFn;
  late final _NoteOffDart _enqueueNoteOffFn;
  late final _AttachToTrackDart _attachToTrackFn;
  late final _DetachFromTrackDart _detachFromTrackFn;

  TinySoundFontFfi._({
    required Pointer<Void> synthPtr,
    required _DestroyDart destroyFn,
    required _GetSampleRateDart getSampleRateFn,
    required _SetSampleRateDart setSampleRateFn,
    required _GetPresetCountDart getPresetCountFn,
    required _GetPresetIndexDart getPresetIndexFn,
    required _GetPresetInfoDart getPresetInfoFn,
    required _GetPresetNameDart getPresetNameFn,
    required _NoteOnDart noteOnFn,
    required _NoteOffDart noteOffFn,
    required _NoteOffAllDart noteOffAllFn,
    required _ResetDart resetFn,
    required _ActiveVoiceCountDart activeVoiceCountFn,
    required _SetGlobalGainDbDart setGlobalGainDbFn,
    required _RenderInterleavedDart renderInterleavedFn,
    required _RenderPlanarDart renderPlanarFn,
    required _NoteOnDart enqueueNoteOnFn,
    required _NoteOffDart enqueueNoteOffFn,
    required _AttachToTrackDart attachToTrackFn,
    required _DetachFromTrackDart detachFromTrackFn,
    String? sourceFilePath,
    Uint8List? sourceBytes,
    String? customLibraryPath,
    int defaultMaxVoices = 64,
  }) : _sourceFilePath = sourceFilePath,
       _sourceBytes = sourceBytes,
       _customLibraryPath = customLibraryPath,
       _defaultMaxVoices = defaultMaxVoices,
       _getSampleRateFn = getSampleRateFn,
       _setSampleRateFn = setSampleRateFn,
       _getPresetCountFn = getPresetCountFn,
       _getPresetIndexFn = getPresetIndexFn,
       _getPresetInfoFn = getPresetInfoFn,
       _getPresetNameFn = getPresetNameFn,
       _noteOnFn = noteOnFn,
       _noteOffFn = noteOffFn,
       _noteOffAllFn = noteOffAllFn,
       _resetFn = resetFn,
       _activeVoiceCountFn = activeVoiceCountFn,
       _setGlobalGainDbFn = setGlobalGainDbFn,
       _renderInterleavedFn = renderInterleavedFn,
       _renderPlanarFn = renderPlanarFn,
       _enqueueNoteOnFn = enqueueNoteOnFn,
       _enqueueNoteOffFn = enqueueNoteOffFn,
       _attachToTrackFn = attachToTrackFn,
       _detachFromTrackFn = detachFromTrackFn {
    _res.synthPtr = synthPtr;
    _res.destroyFn = destroyFn;
    _finalizer.attach(this, _res, detach: this);
  }

  /// Carga un banco SoundFont (`.sf2`) desde disco usando TinySoundFont nativo.
  factory TinySoundFontFfi.fromFile(
    String filePath, {
    int sampleRate = 44100,
    int maxVoices = 64,
    String? customLibraryPath,
  }) {
    if (filePath.trim().isEmpty) {
      throw ArgumentError.value(
        filePath,
        'filePath',
        'La ruta del SoundFont (.sf2) no puede estar vacia.',
      );
    }
    final sf2File = File(filePath);
    if (!sf2File.existsSync()) {
      throw TinySoundFontException(
        'No existe el archivo SoundFont: $filePath',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    _validateConfig(sampleRate: sampleRate, maxVoices: maxVoices);

    final dylib = _openCustomDylibIfProvided(customLibraryPath);
    final createFromFile = dylib == null
        ? _nativeCreateFromFile
        : dylib.lookupFunction<_CreateFromFileC, _CreateFromFileDart>(
            'tunner_sf2_create_from_file',
          );

    final pathPtr = sf2File.path.toNativeUtf8();
    final Pointer<Void> synthPtr;
    try {
      synthPtr = createFromFile(pathPtr, sampleRate, maxVoices);
    } finally {
      calloc.free(pathPtr);
    }

    if (synthPtr == nullptr) {
      throw TinySoundFontException(
        'TinySoundFont no pudo decodificar el archivo SF2: $filePath',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }

    return _bindInstance(
      synthPtr,
      dylib,
      sourceFilePath: sf2File.path,
      customLibraryPath: customLibraryPath,
      defaultMaxVoices: maxVoices,
    );
  }

  /// Carga un banco SoundFont (`.sf2`) desde memoria usando TinySoundFont nativo.
  factory TinySoundFontFfi.fromBytes(
    Uint8List sf2Bytes, {
    int sampleRate = 44100,
    int maxVoices = 64,
    String? customLibraryPath,
  }) {
    if (sf2Bytes.isEmpty) {
      throw TinySoundFontException(
        'El buffer SoundFont (.sf2) esta vacio.',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    _validateConfig(sampleRate: sampleRate, maxVoices: maxVoices);

    final dylib = _openCustomDylibIfProvided(customLibraryPath);
    final createFromMemory = dylib == null
        ? _nativeCreateFromMemory
        : dylib.lookupFunction<_CreateFromMemoryC, _CreateFromMemoryDart>(
            'tunner_sf2_create_from_memory',
          );

    final dataPtr = calloc<Uint8>(sf2Bytes.length);
    final Pointer<Void> synthPtr;
    try {
      dataPtr.asTypedList(sf2Bytes.length).setAll(0, sf2Bytes);
      synthPtr = createFromMemory(
        dataPtr,
        sf2Bytes.length,
        sampleRate,
        maxVoices,
      );
    } finally {
      calloc.free(dataPtr);
    }

    if (synthPtr == nullptr) {
      throw TinySoundFontException(
        'TinySoundFont no pudo decodificar el buffer SF2 en memoria.',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }

    return _bindInstance(
      synthPtr,
      dylib,
      sourceBytes: Uint8List.fromList(sf2Bytes),
      customLibraryPath: customLibraryPath,
      defaultMaxVoices: maxVoices,
    );
  }

  /// Crea una nueva instancia nativa completamente aislada usando el mismo banco SF2
  /// para renderizado offline dedicado sin alterar las voces ni frecuencia de esta instancia.
  TinySoundFontFfi cloneForOfflineRender({int? sampleRate, int? maxVoices}) {
    _ensureLoaded();
    final targetSr = sampleRate ?? this.sampleRate;
    final targetVoices = maxVoices ?? _defaultMaxVoices;
    final bytes = _sourceBytes;
    if (bytes != null && bytes.isNotEmpty) {
      return TinySoundFontFfi.fromBytes(
        bytes,
        sampleRate: targetSr,
        maxVoices: targetVoices,
        customLibraryPath: _customLibraryPath,
      );
    }
    final path = _sourceFilePath;
    if (path != null && path.isNotEmpty) {
      return TinySoundFontFfi.fromFile(
        path,
        sampleRate: targetSr,
        maxVoices: targetVoices,
        customLibraryPath: _customLibraryPath,
      );
    }
    throw StateError(
      'Esta instancia TinySoundFontFfi no conserva origen SF2 para clonar offline.',
    );
  }

  static void _validateConfig({
    required int sampleRate,
    required int maxVoices,
  }) {
    if (sampleRate <= 0) {
      throw RangeError.value(sampleRate, 'sampleRate', 'Debe ser > 0.');
    }
    if (maxVoices <= 0) {
      throw RangeError.value(maxVoices, 'maxVoices', 'Debe ser > 0.');
    }
  }

  static DynamicLibrary? _openCustomDylibIfProvided(String? customLibraryPath) {
    if (customLibraryPath == null) return null;
    final file = File(customLibraryPath);
    if (customLibraryPath.isEmpty || !file.isAbsolute || !file.existsSync()) {
      throw ArgumentError.value(
        customLibraryPath,
        'customLibraryPath',
        'Debe ser una ruta absoluta existente hacia la biblioteca nativa.',
      );
    }
    return DynamicLibrary.open(file.path);
  }

  static TinySoundFontFfi _bindInstance(
    Pointer<Void> synthPtr,
    DynamicLibrary? dylib, {
    String? sourceFilePath,
    Uint8List? sourceBytes,
    String? customLibraryPath,
    int defaultMaxVoices = 64,
  }) {
    if (dylib == null) {
      return TinySoundFontFfi._(
        synthPtr: synthPtr,
        destroyFn: _nativeDestroy,
        getSampleRateFn: _nativeGetSampleRate,
        setSampleRateFn: _nativeSetSampleRate,
        getPresetCountFn: _nativeGetPresetCount,
        getPresetIndexFn: _nativeGetPresetIndex,
        getPresetInfoFn: _nativeGetPresetInfo,
        getPresetNameFn: _nativeGetPresetName,
        noteOnFn: _nativeNoteOn,
        noteOffFn: _nativeNoteOff,
        noteOffAllFn: _nativeNoteOffAll,
        resetFn: _nativeReset,
        activeVoiceCountFn: _nativeActiveVoiceCount,
        setGlobalGainDbFn: _nativeSetGlobalGainDb,
        renderInterleavedFn: _nativeRenderInterleaved,
        renderPlanarFn: _nativeRenderPlanar,
        enqueueNoteOnFn: _nativeEnqueueNoteOn,
        enqueueNoteOffFn: _nativeEnqueueNoteOff,
        attachToTrackFn: _nativeAttachToEngineTrack,
        detachFromTrackFn: _nativeDetachFromEngineTrack,
        sourceFilePath: sourceFilePath,
        sourceBytes: sourceBytes,
        customLibraryPath: customLibraryPath,
        defaultMaxVoices: defaultMaxVoices,
      );
    }
    return TinySoundFontFfi._(
      synthPtr: synthPtr,
      destroyFn: dylib.lookupFunction<_DestroyC, _DestroyDart>(
        'tunner_sf2_destroy',
      ),
      getSampleRateFn: dylib
          .lookupFunction<_GetSampleRateC, _GetSampleRateDart>(
            'tunner_sf2_get_sample_rate',
          ),
      setSampleRateFn: dylib
          .lookupFunction<_SetSampleRateC, _SetSampleRateDart>(
            'tunner_sf2_set_sample_rate',
          ),
      getPresetCountFn: dylib
          .lookupFunction<_GetPresetCountC, _GetPresetCountDart>(
            'tunner_sf2_get_preset_count',
          ),
      getPresetIndexFn: dylib
          .lookupFunction<_GetPresetIndexC, _GetPresetIndexDart>(
            'tunner_sf2_get_preset_index',
          ),
      getPresetInfoFn: dylib
          .lookupFunction<_GetPresetInfoC, _GetPresetInfoDart>(
            'tunner_sf2_get_preset_info',
          ),
      getPresetNameFn: dylib
          .lookupFunction<_GetPresetNameC, _GetPresetNameDart>(
            'tunner_sf2_get_preset_name',
          ),
      noteOnFn: dylib.lookupFunction<_NoteOnC, _NoteOnDart>(
        'tunner_sf2_note_on',
      ),
      noteOffFn: dylib.lookupFunction<_NoteOffC, _NoteOffDart>(
        'tunner_sf2_note_off',
      ),
      noteOffAllFn: dylib.lookupFunction<_NoteOffAllC, _NoteOffAllDart>(
        'tunner_sf2_note_off_all',
      ),
      resetFn: dylib.lookupFunction<_ResetC, _ResetDart>('tunner_sf2_reset'),
      activeVoiceCountFn: dylib
          .lookupFunction<_ActiveVoiceCountC, _ActiveVoiceCountDart>(
            'tunner_sf2_active_voice_count',
          ),
      setGlobalGainDbFn: dylib
          .lookupFunction<_SetGlobalGainDbC, _SetGlobalGainDbDart>(
            'tunner_sf2_set_global_gain_db',
          ),
      renderInterleavedFn: dylib
          .lookupFunction<_RenderInterleavedC, _RenderInterleavedDart>(
            'tunner_sf2_render_interleaved',
          ),
      renderPlanarFn: dylib.lookupFunction<_RenderPlanarC, _RenderPlanarDart>(
        'tunner_sf2_render_planar',
      ),
      enqueueNoteOnFn: dylib.lookupFunction<_NoteOnC, _NoteOnDart>(
        'tunner_sf2_enqueue_note_on',
      ),
      enqueueNoteOffFn: dylib.lookupFunction<_NoteOffC, _NoteOffDart>(
        'tunner_sf2_enqueue_note_off',
      ),
      attachToTrackFn: dylib
          .lookupFunction<_AttachToTrackC, _AttachToTrackDart>(
            'tunner_sf2_attach_to_engine_track',
          ),
      detachFromTrackFn: dylib
          .lookupFunction<_DetachFromTrackC, _DetachFromTrackDart>(
            'tunner_sf2_detach_from_engine_track',
          ),
      sourceFilePath: sourceFilePath,
      sourceBytes: sourceBytes,
      customLibraryPath: customLibraryPath,
      defaultMaxVoices: defaultMaxVoices,
    );
  }

  bool get isDisposed => _isDisposed;
  bool get isLoaded => !_isDisposed && _res.synthPtr != nullptr;

  int get sampleRate {
    _ensureLoaded();
    return _getSampleRateFn(_res.synthPtr);
  }

  set sampleRate(int value) {
    _ensureLoaded();
    if (value <= 0) {
      throw RangeError.value(value, 'sampleRate', 'Debe ser > 0.');
    }
    final rc = _setSampleRateFn(_res.synthPtr, value);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'No se pudo actualizar sampleRate=$value.',
        errorCode: rc,
      );
    }
  }

  int get presetCount {
    _ensureLoaded();
    final count = _getPresetCountFn(_res.synthPtr);
    if (count < 0) {
      throw TinySoundFontException(
        'Fallo consultando conteo de presets SF2.',
        errorCode: count,
      );
    }
    return count;
  }

  int get activeVoiceCount {
    _ensureLoaded();
    return _activeVoiceCountFn(_res.synthPtr);
  }

  bool hasPreset({required int bank, required int preset}) {
    _ensureLoaded();
    if (bank < 0 || preset < 0) return false;
    return _getPresetIndexFn(_res.synthPtr, bank, preset) >= 0;
  }

  int getPresetIndex({required int bank, required int preset}) {
    _ensureLoaded();
    if (bank < 0 || preset < 0) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    final idx = _getPresetIndexFn(_res.synthPtr, bank, preset);
    if (idx == TinySoundFontErrorCode.presetNotFound || idx < 0) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    return idx;
  }

  String getPresetName({required int bank, required int preset}) {
    _ensureLoaded();
    if (bank < 0 || preset < 0) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    final namePtr = calloc<Uint8>(_presetNameBufferBytes).cast<Utf8>();
    try {
      final rc = _getPresetNameFn(
        _res.synthPtr,
        bank,
        preset,
        namePtr,
        _presetNameBufferBytes,
      );
      if (rc == TinySoundFontErrorCode.presetNotFound) {
        throw TinySoundFontPresetNotFoundException(
          bank: bank,
          presetNumber: preset,
        );
      }
      if (rc != TinySoundFontErrorCode.ok) {
        throw TinySoundFontException(
          'Error leyendo nombre de preset bank=$bank, preset=$preset.',
          errorCode: rc,
        );
      }
      return namePtr.toDartString();
    } finally {
      calloc.free(namePtr);
    }
  }

  List<TinySoundFontPresetInfo> listPresets() {
    _ensureLoaded();
    final count = presetCount;
    final out = <TinySoundFontPresetInfo>[];
    final bankPtr = calloc<Int32>();
    final presetPtr = calloc<Int32>();
    final namePtr = calloc<Uint8>(_presetNameBufferBytes).cast<Utf8>();
    try {
      for (int i = 0; i < count; i++) {
        final rc = _getPresetInfoFn(
          _res.synthPtr,
          i,
          bankPtr,
          presetPtr,
          namePtr,
          _presetNameBufferBytes,
        );
        if (rc != TinySoundFontErrorCode.ok) {
          throw TinySoundFontException(
            'Error leyendo metadata de preset en indice $i.',
            errorCode: rc,
          );
        }
        out.add(
          TinySoundFontPresetInfo(
            index: i,
            bank: bankPtr.value,
            presetNumber: presetPtr.value,
            name: namePtr.toDartString(),
          ),
        );
      }
    } finally {
      calloc.free(bankPtr);
      calloc.free(presetPtr);
      calloc.free(namePtr);
    }
    return List<TinySoundFontPresetInfo>.unmodifiable(out);
  }

  void noteOn({
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _ensureLoaded();
    _validateMidiKeyAndVelocity(midiKey: midiKey, velocity: velocity);
    final rc = _noteOnFn(_res.synthPtr, bank, preset, midiKey, velocity);
    _throwIfError(rc, bank: bank, preset: preset, op: 'noteOn');
  }

  /// Invocacion directa al simbolo C `tunner_sf2_note_on` devolviendo el codigo nativo
  /// sin traducir a excepcion, util para verificar el contrato C en pruebas.
  int rawNoteOnForTesting({
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _ensureLoaded();
    return _noteOnFn(_res.synthPtr, bank, preset, midiKey, velocity);
  }

  void noteOff({required int bank, required int preset, required int midiKey}) {
    _ensureLoaded();
    if (midiKey < 0 || midiKey > 127) {
      throw RangeError.range(midiKey, 0, 127, 'midiKey');
    }
    final rc = _noteOffFn(_res.synthPtr, bank, preset, midiKey);
    _throwIfError(rc, bank: bank, preset: preset, op: 'noteOff');
  }

  void noteOffAll() {
    _ensureLoaded();
    _noteOffAllFn(_res.synthPtr);
  }

  void reset() {
    _ensureLoaded();
    _resetFn(_res.synthPtr);
  }

  void setGlobalGainDb(double gainDb) {
    _ensureLoaded();
    if (!gainDb.isFinite) {
      throw ArgumentError.value(gainDb, 'gainDb', 'Debe ser finito.');
    }
    final rc = _setGlobalGainDbFn(_res.synthPtr, gainDb);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Error aplicando ganancia global $gainDb dB.',
        errorCode: rc,
      );
    }
  }

  TinySoundFontStereoBuffer renderPlanar(
    int frameCount, {
    bool mixIntoExisting = false,
  }) {
    _ensureLoaded();
    if (frameCount < 0) {
      throw RangeError.value(frameCount, 'frameCount', 'Debe ser >= 0.');
    }
    final outLeft = Float32List(frameCount);
    final outRight = Float32List(frameCount);
    if (frameCount > 0) {
      renderPlanarInto(
        outLeft,
        outRight,
        frameCount: frameCount,
        mixIntoExisting: mixIntoExisting,
      );
    }
    return TinySoundFontStereoBuffer(
      left: outLeft,
      right: outRight,
      sampleRate: sampleRate,
    );
  }

  void renderPlanarInto(
    Float32List outLeft,
    Float32List outRight, {
    int? frameCount,
    bool mixIntoExisting = false,
  }) {
    _ensureLoaded();
    final frames =
        frameCount ??
        (outLeft.length < outRight.length ? outLeft.length : outRight.length);
    if (frames < 0 || outLeft.length < frames || outRight.length < frames) {
      throw RangeError.value(frames, 'frameCount');
    }
    if (frames == 0) return;

    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    if (mixIntoExisting) {
      ptrL.asTypedList(frames).setRange(0, frames, outLeft);
      ptrR.asTypedList(frames).setRange(0, frames, outRight);
    }
    final rc = _renderPlanarFn(
      _res.synthPtr,
      ptrL,
      ptrR,
      frames,
      mixIntoExisting ? 1 : 0,
    );
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Fallo en renderPlanarInto (frames=$frames).',
        errorCode: rc,
      );
    }
    outLeft.setRange(0, frames, ptrL.asTypedList(frames));
    outRight.setRange(0, frames, ptrR.asTypedList(frames));
  }

  Float32List renderInterleaved(
    int frameCount, {
    bool mixIntoExisting = false,
  }) {
    _ensureLoaded();
    if (frameCount < 0) {
      throw RangeError.value(frameCount, 'frameCount', 'Debe ser >= 0.');
    }
    final output = Float32List(frameCount * 2);
    if (frameCount == 0) return output;

    final ptr = _ensureScratchInterleaved(frameCount * 2);
    final rc = _renderInterleavedFn(
      _res.synthPtr,
      ptr,
      frameCount,
      mixIntoExisting ? 1 : 0,
    );
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Fallo en renderInterleaved (frames=$frameCount).',
        errorCode: rc,
      );
    }
    output.setRange(0, frameCount * 2, ptr.asTypedList(frameCount * 2));
    return output;
  }

  /// Sintetiza una nota aislada en estereo planar con fase sostenida y cola de liberacion.
  TinySoundFontStereoBuffer renderNoteStereo({
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
    double durationSeconds = 0.5,
    double releaseTailSeconds = 0.15,
  }) {
    _ensureLoaded();
    if (durationSeconds < 0.0 || !durationSeconds.isFinite) {
      throw ArgumentError.value(durationSeconds, 'durationSeconds');
    }
    if (releaseTailSeconds < 0.0 || !releaseTailSeconds.isFinite) {
      throw ArgumentError.value(releaseTailSeconds, 'releaseTailSeconds');
    }

    final sr = sampleRate;
    final sustainFrames = (durationSeconds * sr).round();
    final releaseFrames = (releaseTailSeconds * sr).round();
    final totalFrames = sustainFrames + releaseFrames;
    final left = Float32List(totalFrames);
    final right = Float32List(totalFrames);

    noteOn(bank: bank, preset: preset, midiKey: midiKey, velocity: velocity);
    if (sustainFrames > 0) {
      final sus = renderPlanar(sustainFrames);
      left.setRange(0, sustainFrames, sus.left);
      right.setRange(0, sustainFrames, sus.right);
    }
    noteOff(bank: bank, preset: preset, midiKey: midiKey);
    if (releaseFrames > 0) {
      final rel = renderPlanar(releaseFrames);
      left.setRange(sustainFrames, totalFrames, rel.left);
      right.setRange(sustainFrames, totalFrames, rel.right);
    }

    return TinySoundFontStereoBuffer(left: left, right: right, sampleRate: sr);
  }

  /// Sintetiza una nota estereo y la empaqueta como archivo RIFF/WAVE estereo (2 canales).
  Uint8List renderNoteStereoWav({
    required int bank,
    required int preset,
    required int midiKey,
    int velocity = 100,
    double durationSeconds = 0.5,
    double releaseTailSeconds = 0.15,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    _ensureLoaded();
    final normalizedVel = (velocity.clamp(1, 127)) / 127.0;
    final stereo = renderNoteStereo(
      bank: bank,
      preset: preset,
      midiKey: midiKey,
      velocity: normalizedVel,
      durationSeconds: durationSeconds,
      releaseTailSeconds: releaseTailSeconds,
    );

    final frames = stereo.left.length;
    final left64 = Float64List(frames);
    final right64 = Float64List(frames);
    for (int i = 0; i < frames; i++) {
      left64[i] = stereo.left[i];
      right64[i] = stereo.right[i];
    }

    return CanonicalWavCodec.encodeStereo(
      left: left64,
      right: right64,
      sampleRate: stereo.sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
    );
  }

  /// Encola un NoteOn en la cola SPSC lock-free para reproduccion en tiempo real.
  int enqueueNoteOn({
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _ensureLoaded();
    _validateMidiKeyAndVelocity(midiKey: midiKey, velocity: velocity);
    final rc = _enqueueNoteOnFn(_res.synthPtr, bank, preset, midiKey, velocity);
    if (rc == TinySoundFontErrorCode.presetNotFound) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    return rc;
  }

  /// Encola un NoteOff en la cola SPSC lock-free para reproduccion en tiempo real.
  int enqueueNoteOff({
    required int bank,
    required int preset,
    required int midiKey,
  }) {
    _ensureLoaded();
    if (midiKey < 0 || midiKey > 127) {
      throw RangeError.range(midiKey, 0, 127, 'midiKey');
    }
    final rc = _enqueueNoteOffFn(_res.synthPtr, bank, preset, midiKey);
    if (rc == TinySoundFontErrorCode.presetNotFound) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    return rc;
  }

  /// Conecta este sintetizador TinySoundFont como fuente pull de una pista del motor de audio nativo.
  int attachToEngineTrack(NativeAudioEngineFfi engine, int trackIndex) {
    _ensureLoaded();
    if (!engine.isNativeAvailable) {
      return TinySoundFontErrorCode.invalidArg;
    }
    return _attachToTrackFn(
      _res.synthPtr,
      engine.nativeEnginePointer,
      trackIndex,
    );
  }

  /// Desconecta la fuente pull de una pista del motor de audio nativo.
  int detachFromEngineTrack(NativeAudioEngineFfi engine, int trackIndex) {
    if (!engine.isNativeAvailable) {
      return TinySoundFontErrorCode.invalidArg;
    }
    return _detachFromTrackFn(engine.nativeEnginePointer, trackIndex);
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _finalizer.detach(this);
    _res.release();
  }

  void _ensureLoaded() {
    if (_isDisposed || _res.synthPtr == nullptr) {
      throw StateError('TinySoundFontFfi ya fue liberado o no esta cargado.');
    }
  }

  static void _validateMidiKeyAndVelocity({
    required int midiKey,
    required double velocity,
  }) {
    if (midiKey < 0 || midiKey > 127) {
      throw RangeError.range(midiKey, 0, 127, 'midiKey');
    }
    if (!velocity.isFinite || velocity < 0.0 || velocity > 1.0) {
      throw RangeError.range(velocity, 0, 1, 'velocity');
    }
  }

  static void _throwIfError(
    int rc, {
    required int bank,
    required int preset,
    required String op,
  }) {
    if (rc == TinySoundFontErrorCode.ok) return;
    if (rc == TinySoundFontErrorCode.presetNotFound) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    throw TinySoundFontException(
      'Fallo $op en TinySoundFont para bank=$bank, preset=$preset.',
      errorCode: rc,
    );
  }

  Pointer<Float> _ensureScratchLeft(int frames) {
    if (_res.scratchLeft == null || _res.scratchLeftCap < frames) {
      if (_res.scratchLeft != null) calloc.free(_res.scratchLeft!);
      _res.scratchLeft = calloc<Float>(frames);
      _res.scratchLeftCap = frames;
    }
    return _res.scratchLeft!;
  }

  Pointer<Float> _ensureScratchRight(int frames) {
    if (_res.scratchRight == null || _res.scratchRightCap < frames) {
      if (_res.scratchRight != null) calloc.free(_res.scratchRight!);
      _res.scratchRight = calloc<Float>(frames);
      _res.scratchRightCap = frames;
    }
    return _res.scratchRight!;
  }

  Pointer<Float> _ensureScratchInterleaved(int samples) {
    if (_res.scratchInterleaved == null ||
        _res.scratchInterleavedCap < samples) {
      if (_res.scratchInterleaved != null) {
        calloc.free(_res.scratchInterleaved!);
      }
      _res.scratchInterleaved = calloc<Float>(samples);
      _res.scratchInterleavedCap = samples;
    }
    return _res.scratchInterleaved!;
  }
}
