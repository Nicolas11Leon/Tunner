@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Snapshot atomico lock-free del estado del pool de voces SF2 nativo.
final class NativeSf2VoicePoolStats extends Struct {
  @Int32()
  external int maxVoices;

  @Int32()
  external int activeVoices;

  @Int32()
  external int releasingVoices;

  @Int32()
  external int peakActiveVoices;

  @Uint64()
  external int totalNotesTriggered;

  @Uint64()
  external int stolenVoices;

  @Uint64()
  external int stolenReleasedVoices;

  @Uint64()
  external int stolenActiveVoices;

  @Uint64()
  external int droppedNoteEvents;
}

/// Estadisticas inmutables de telemetria del pool de voces polifonicas C11.
class TinySoundFontVoicePoolStats {
  final int maxVoices;
  final int activeVoices;
  final int releasingVoices;
  final int peakActiveVoices;
  final int totalNotesTriggered;
  final int stolenVoices;
  final int stolenReleasedVoices;
  final int stolenActiveVoices;
  final int droppedNoteEvents;

  const TinySoundFontVoicePoolStats({
    required this.maxVoices,
    required this.activeVoices,
    required this.releasingVoices,
    required this.peakActiveVoices,
    required this.totalNotesTriggered,
    required this.stolenVoices,
    required this.stolenReleasedVoices,
    required this.stolenActiveVoices,
    required this.droppedNoteEvents,
  });
}

@Native<Int32 Function(Pointer<Void>, Pointer<NativeSf2VoicePoolStats>)>(
  symbol: 'tunner_sf2_get_voice_pool_stats',
)
external int _nativeGetVoicePoolStats(
  Pointer<Void> synth,
  Pointer<NativeSf2VoicePoolStats> outStats,
);

@Native<Uint64 Function(Pointer<Void>)>(
  symbol: 'tunner_sf2_get_stolen_voice_count',
)
external int _nativeGetStolenVoiceCount(Pointer<Void> synth);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sf2_get_max_voices')
external int _nativeGetMaxVoices(Pointer<Void> synth);

@Native<Void Function(Pointer<Void>)>(
  symbol: 'tunner_sf2_reset_voice_pool_stats',
)
external void _nativeResetVoicePoolStats(Pointer<Void> synth);

@Native<Pointer<Void> Function(Pointer<Utf8>, Uint32, Int32)>(
  symbol: 'tunner_sf2_create_from_file',
)
external Pointer<Void> _nativeCreateFromFile(
  Pointer<Utf8> sf2Path,
  int sampleRate,
  int maxVoices,
);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_destroy')
external void _nativeDestroy(Pointer<Void> synth);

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

/// Wrapper FFI ligero para inspeccionar y validar el pool de voces lock-free C11.
class TinySoundFontVoicePoolFfi {
  Pointer<Void> _synth;
  bool _disposed = false;

  TinySoundFontVoicePoolFfi._(this._synth);

  factory TinySoundFontVoicePoolFfi.fromFile(
    String filePath, {
    int sampleRate = 48000,
    int maxVoices = 64,
  }) {
    final pathPtr = filePath.toNativeUtf8();
    try {
      final ptr = _nativeCreateFromFile(pathPtr, sampleRate, maxVoices);
      if (ptr == nullptr) {
        throw StateError('No se pudo cargar SF2 en $filePath');
      }
      return TinySoundFontVoicePoolFfi._(ptr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  int get maxVoices {
    _ensureOpen();
    return _nativeGetMaxVoices(_synth);
  }

  int get stolenVoiceCount {
    _ensureOpen();
    return _nativeGetStolenVoiceCount(_synth);
  }

  int noteOn({
    int bank = 0,
    int preset = 0,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _ensureOpen();
    return _nativeNoteOn(_synth, bank, preset, midiKey, velocity);
  }

  int noteOff({int bank = 0, int preset = 0, required int midiKey}) {
    _ensureOpen();
    return _nativeNoteOff(_synth, bank, preset, midiKey);
  }

  void renderPlanar(int frameCount) {
    _ensureOpen();
    final left = calloc<Float>(frameCount);
    final right = calloc<Float>(frameCount);
    try {
      _nativeRenderPlanar(_synth, left, right, frameCount, 0);
    } finally {
      calloc.free(left);
      calloc.free(right);
    }
  }

  TinySoundFontVoicePoolStats readStats() {
    _ensureOpen();
    final out = calloc<NativeSf2VoicePoolStats>();
    try {
      final rc = _nativeGetVoicePoolStats(_synth, out);
      if (rc != 0) {
        throw StateError('tunner_sf2_get_voice_pool_stats fallo: $rc');
      }
      final ref = out.ref;
      return TinySoundFontVoicePoolStats(
        maxVoices: ref.maxVoices,
        activeVoices: ref.activeVoices,
        releasingVoices: ref.releasingVoices,
        peakActiveVoices: ref.peakActiveVoices,
        totalNotesTriggered: ref.totalNotesTriggered,
        stolenVoices: ref.stolenVoices,
        stolenReleasedVoices: ref.stolenReleasedVoices,
        stolenActiveVoices: ref.stolenActiveVoices,
        droppedNoteEvents: ref.droppedNoteEvents,
      );
    } finally {
      calloc.free(out);
    }
  }

  void resetStats() {
    _ensureOpen();
    _nativeResetVoicePoolStats(_synth);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_synth != nullptr) {
      _nativeDestroy(_synth);
      _synth = nullptr;
    }
  }

  void _ensureOpen() {
    if (_disposed || _synth == nullptr) {
      throw StateError('TinySoundFontVoicePoolFfi ya fue liberado.');
    }
  }
}
