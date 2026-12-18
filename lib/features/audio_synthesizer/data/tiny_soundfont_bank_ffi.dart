@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../domain/sf2/i_multi_soundfont_bank_service.dart';
import 'native_audio_engine_ffi.dart';
import 'tiny_soundfont_ffi.dart';

@Native<Pointer<Void> Function(Uint32, Int32)>(symbol: 'tunner_sf2_bank_create')
external Pointer<Void> _nativeBankCreate(int sampleRate, int maxVoicesPerSlot);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_bank_destroy')
external void _nativeBankDestroy(Pointer<Void> bank);

@Native<Int32 Function(Pointer<Void>, Int32, Pointer<Utf8>)>(
  symbol: 'tunner_sf2_bank_load_slot_from_file',
)
external int _nativeBankLoadSlotFromFile(
  Pointer<Void> bank,
  int slotIndex,
  Pointer<Utf8> sf2Path,
);

@Native<Int32 Function(Pointer<Void>, Int32, Pointer<Uint8>, Uint32)>(
  symbol: 'tunner_sf2_bank_load_slot_from_memory',
)
external int _nativeBankLoadSlotFromMemory(
  Pointer<Void> bank,
  int slotIndex,
  Pointer<Uint8> data,
  int sizeBytes,
);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_sf2_bank_unload_slot',
)
external int _nativeBankUnloadSlot(Pointer<Void> bank, int slotIndex);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_sf2_bank_is_slot_loaded',
)
external int _nativeBankIsSlotLoaded(Pointer<Void> bank, int slotIndex);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_sf2_bank_get_slot_preset_count',
)
external int _nativeBankGetSlotPresetCount(Pointer<Void> bank, int slotIndex);

@Native<
  Int32 Function(
    Pointer<Void>,
    Int32,
    Int32,
    Pointer<Int32>,
    Pointer<Int32>,
    Pointer<Utf8>,
    Uint32,
  )
>(symbol: 'tunner_sf2_bank_get_slot_preset_info')
external int _nativeBankGetSlotPresetInfo(
  Pointer<Void> bank,
  int slotIndex,
  int presetIndex,
  Pointer<Int32> outBank,
  Pointer<Int32> outPresetNumber,
  Pointer<Utf8> outName,
  int outNameCapacity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32)>(
  symbol: 'tunner_sf2_bank_has_slot_preset',
)
external int _nativeBankHasSlotPreset(
  Pointer<Void> bank,
  int slotIndex,
  int sfBank,
  int presetNumber,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32)>(
  symbol: 'tunner_sf2_bank_set_channel_slot',
)
external int _nativeBankSetChannelSlot(
  Pointer<Void> bank,
  int channel,
  int slotIndex,
);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_sf2_bank_get_channel_slot',
)
external int _nativeBankGetChannelSlot(Pointer<Void> bank, int channel);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_sf2_bank_get_effective_channel_slot',
)
external int _nativeBankGetEffectiveChannelSlot(
  Pointer<Void> bank,
  int channel,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32, Int32, Float)>(
  symbol: 'tunner_sf2_bank_note_on',
)
external int _nativeBankNoteOn(
  Pointer<Void> bank,
  int channel,
  int sfBank,
  int presetNumber,
  int midiKey,
  double velocity,
);

@Native<Int32 Function(Pointer<Void>, Int32, Int32, Int32, Int32)>(
  symbol: 'tunner_sf2_bank_note_off',
)
external int _nativeBankNoteOff(
  Pointer<Void> bank,
  int channel,
  int sfBank,
  int presetNumber,
  int midiKey,
);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_bank_note_off_all')
external void _nativeBankNoteOffAll(Pointer<Void> bank);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sf2_bank_reset')
external void _nativeBankReset(Pointer<Void> bank);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_sf2_bank_active_voice_count',
)
external int _nativeBankActiveVoiceCount(Pointer<Void> bank);

@Native<Uint32 Function(Pointer<Void>)>(
  symbol: 'tunner_sf2_bank_get_sample_rate',
)
external int _nativeBankGetSampleRate(Pointer<Void> bank);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_bank_set_sample_rate',
)
external int _nativeBankSetSampleRate(Pointer<Void> bank, int sampleRate);

@Native<Int32 Function(Pointer<Void>, Float)>(
  symbol: 'tunner_sf2_bank_set_global_gain_db',
)
external int _nativeBankSetGlobalGainDb(
  Pointer<Void> bank,
  double globalGainDb,
);

@Native<
  Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32, Int32)
>(symbol: 'tunner_sf2_bank_render_planar')
external int _nativeBankRenderPlanar(
  Pointer<Void> bank,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int frameCount,
  int mixIntoExisting,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_bank_attach_to_engine_track',
)
external int _nativeBankAttachToEngineTrack(
  Pointer<Void> bank,
  Pointer<Void> engine,
  int trackIndex,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sf2_bank_detach_from_engine_track',
)
external int _nativeBankDetachFromEngineTrack(
  Pointer<Void> engine,
  int trackIndex,
);

@Native<Uint64 Function(Pointer<Void>)>(
  symbol: 'tunner_sf2_bank_get_dropped_commands',
)
external int _nativeBankGetDroppedCommands(Pointer<Void> bank);

class _BankNativeResource implements Finalizable {
  Pointer<Void> bankPtr = nullptr;

  void release() {
    final ptr = bankPtr;
    if (ptr != nullptr) {
      bankPtr = nullptr;
      _nativeBankDestroy(ptr);
    }
  }
}

/// Puente FFI hacia el banco multi-SoundFont nativo (`tunner_sf2_bank_*`).
class TinySoundFontBankFfi implements Finalizable {
  static const int maxSlots = IMultiSoundFontBankService.maxSlots;
  static const int midiChannelCount =
      IMultiSoundFontBankService.midiChannelCount;
  static const int unassignedSlot = IMultiSoundFontBankService.unassignedSlot;

  static final Finalizer<_BankNativeResource> _finalizer = Finalizer(
    (resource) => resource.release(),
  );

  final _BankNativeResource _res = _BankNativeResource();
  bool _disposed = false;

  TinySoundFontBankFfi({int sampleRate = 44100, int maxVoicesPerSlot = 64}) {
    if (sampleRate <= 0) {
      throw RangeError.value(sampleRate, 'sampleRate', 'Debe ser > 0.');
    }
    if (maxVoicesPerSlot <= 0) {
      throw RangeError.value(
        maxVoicesPerSlot,
        'maxVoicesPerSlot',
        'Debe ser > 0.',
      );
    }
    final ptr = _nativeBankCreate(sampleRate, maxVoicesPerSlot);
    if (ptr == nullptr) {
      throw const TinySoundFontException(
        'No se pudo inicializar TunnerSf2Bank nativo.',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    _res.bankPtr = ptr;
    _finalizer.attach(this, _res, detach: this);
  }

  bool get isDisposed => _disposed || _res.bankPtr == nullptr;

  Pointer<Void> get nativeHandle {
    _ensureAlive();
    return _res.bankPtr;
  }

  void _ensureAlive() {
    if (isDisposed) {
      throw StateError('TinySoundFontBankFfi ya fue liberado.');
    }
  }

  static void _validateSlot(int slotIndex) {
    if (slotIndex < 0 || slotIndex >= maxSlots) {
      throw RangeError.range(slotIndex, 0, maxSlots - 1, 'slotIndex');
    }
  }

  static void _validateChannel(int channel) {
    if (channel < 0 || channel >= midiChannelCount) {
      throw RangeError.range(channel, 0, midiChannelCount - 1, 'channel');
    }
  }

  int get sampleRate {
    _ensureAlive();
    return _nativeBankGetSampleRate(_res.bankPtr);
  }

  set sampleRate(int value) {
    _ensureAlive();
    if (value <= 0) {
      throw RangeError.value(value, 'sampleRate', 'Debe ser > 0.');
    }
    final rc = _nativeBankSetSampleRate(_res.bankPtr, value);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'No se pudo actualizar sampleRate=$value en TunnerSf2Bank.',
        errorCode: rc,
      );
    }
  }

  int get activeVoiceCount {
    _ensureAlive();
    return _nativeBankActiveVoiceCount(_res.bankPtr);
  }

  int get droppedCommandCount {
    _ensureAlive();
    return _nativeBankGetDroppedCommands(_res.bankPtr);
  }

  void setGlobalGainDb(double gainDb) {
    _ensureAlive();
    if (!gainDb.isFinite) {
      throw ArgumentError.value(gainDb, 'gainDb', 'Debe ser finito.');
    }
    final rc = _nativeBankSetGlobalGainDb(_res.bankPtr, gainDb);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'No se pudo ajustar ganancia global ($gainDb dB).',
        errorCode: rc,
      );
    }
  }

  void loadSlotFromFile(int slotIndex, String filePath) {
    _ensureAlive();
    _validateSlot(slotIndex);
    if (filePath.trim().isEmpty) {
      throw ArgumentError.value(filePath, 'filePath', 'Ruta SF2 vacia.');
    }
    final file = File(filePath);
    if (!file.existsSync()) {
      throw TinySoundFontException(
        'No existe el archivo SoundFont: $filePath',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    final pathPtr = file.path.toNativeUtf8();
    final int rc;
    try {
      rc = _nativeBankLoadSlotFromFile(_res.bankPtr, slotIndex, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Fallo al cargar SoundFont en slot $slotIndex desde $filePath.',
        errorCode: rc,
      );
    }
  }

  void loadSlotFromBytes(int slotIndex, Uint8List sf2Bytes) {
    _ensureAlive();
    _validateSlot(slotIndex);
    if (sf2Bytes.isEmpty) {
      throw const TinySoundFontException(
        'El buffer SoundFont (.sf2) esta vacio.',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    final dataPtr = calloc<Uint8>(sf2Bytes.length);
    final int rc;
    try {
      dataPtr.asTypedList(sf2Bytes.length).setAll(0, sf2Bytes);
      rc = _nativeBankLoadSlotFromMemory(
        _res.bankPtr,
        slotIndex,
        dataPtr,
        sf2Bytes.length,
      );
    } finally {
      calloc.free(dataPtr);
    }
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Fallo al cargar SoundFont en slot $slotIndex desde memoria.',
        errorCode: rc,
      );
    }
  }

  void unloadSlot(int slotIndex) {
    _ensureAlive();
    _validateSlot(slotIndex);
    final rc = _nativeBankUnloadSlot(_res.bankPtr, slotIndex);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'No se pudo descargar el slot $slotIndex.',
        errorCode: rc,
      );
    }
  }

  bool isSlotLoaded(int slotIndex) {
    _ensureAlive();
    _validateSlot(slotIndex);
    return _nativeBankIsSlotLoaded(_res.bankPtr, slotIndex) == 1;
  }

  int getSlotPresetCount(int slotIndex) {
    _ensureAlive();
    _validateSlot(slotIndex);
    final count = _nativeBankGetSlotPresetCount(_res.bankPtr, slotIndex);
    if (count < 0) {
      throw TinySoundFontException(
        'El slot $slotIndex no tiene un SoundFont cargado.',
        errorCode: count,
      );
    }
    return count;
  }

  List<MultiSoundFontPresetInfo> listSlotPresets(int slotIndex) {
    _ensureAlive();
    _validateSlot(slotIndex);
    if (!isSlotLoaded(slotIndex)) {
      return const [];
    }
    final count = _nativeBankGetSlotPresetCount(_res.bankPtr, slotIndex);
    if (count <= 0) {
      return const [];
    }
    final bankOut = calloc<Int32>();
    final presetOut = calloc<Int32>();
    final nameOut = calloc<Uint8>(64);
    try {
      final result = <MultiSoundFontPresetInfo>[];
      for (int i = 0; i < count; i++) {
        final rc = _nativeBankGetSlotPresetInfo(
          _res.bankPtr,
          slotIndex,
          i,
          bankOut,
          presetOut,
          nameOut.cast<Utf8>(),
          64,
        );
        if (rc == TinySoundFontErrorCode.ok) {
          result.add(
            MultiSoundFontPresetInfo(
              slotIndex: slotIndex,
              index: i,
              bank: bankOut.value,
              presetNumber: presetOut.value,
              name: nameOut.cast<Utf8>().toDartString(),
            ),
          );
        }
      }
      return List.unmodifiable(result);
    } finally {
      calloc.free(bankOut);
      calloc.free(presetOut);
      calloc.free(nameOut);
    }
  }

  bool hasSlotPreset({
    required int slotIndex,
    required int bank,
    required int preset,
  }) {
    _ensureAlive();
    _validateSlot(slotIndex);
    if (bank < 0 || preset < 0) return false;
    return _nativeBankHasSlotPreset(_res.bankPtr, slotIndex, bank, preset) == 1;
  }

  void setChannelSlot(int channel, int slotIndex) {
    _ensureAlive();
    _validateChannel(channel);
    if (slotIndex != unassignedSlot) {
      _validateSlot(slotIndex);
    }
    final rc = _nativeBankSetChannelSlot(_res.bankPtr, channel, slotIndex);
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'No se pudo asignar canal $channel al slot $slotIndex.',
        errorCode: rc,
      );
    }
  }

  int getChannelSlot(int channel) {
    _ensureAlive();
    _validateChannel(channel);
    return _nativeBankGetChannelSlot(_res.bankPtr, channel);
  }

  int getEffectiveChannelSlot(int channel) {
    _ensureAlive();
    _validateChannel(channel);
    return _nativeBankGetEffectiveChannelSlot(_res.bankPtr, channel);
  }

  void noteOn({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _ensureAlive();
    _validateChannel(channel);
    if (midiKey < 0 || midiKey > 127) {
      throw RangeError.range(midiKey, 0, 127, 'midiKey');
    }
    final rc = _nativeBankNoteOn(
      _res.bankPtr,
      channel,
      bank,
      preset,
      midiKey,
      velocity.clamp(0.0, 1.0),
    );
    if (rc == TinySoundFontErrorCode.presetNotFound) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Error en noteOn canal=$channel bank=$bank preset=$preset.',
        errorCode: rc,
      );
    }
  }

  void noteOff({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
  }) {
    _ensureAlive();
    _validateChannel(channel);
    if (midiKey < 0 || midiKey > 127) {
      throw RangeError.range(midiKey, 0, 127, 'midiKey');
    }
    final rc = _nativeBankNoteOff(_res.bankPtr, channel, bank, preset, midiKey);
    if (rc == TinySoundFontErrorCode.presetNotFound) {
      throw TinySoundFontPresetNotFoundException(
        bank: bank,
        presetNumber: preset,
      );
    }
    if (rc != TinySoundFontErrorCode.ok) {
      throw TinySoundFontException(
        'Error en noteOff canal=$channel bank=$bank preset=$preset.',
        errorCode: rc,
      );
    }
  }

  void noteOffAll() {
    _ensureAlive();
    _nativeBankNoteOffAll(_res.bankPtr);
  }

  void reset() {
    _ensureAlive();
    _nativeBankReset(_res.bankPtr);
  }

  void renderPlanarInto(
    Float32List outLeft,
    Float32List outRight, {
    required int frameCount,
    bool mixIntoExisting = false,
  }) {
    _ensureAlive();
    if (frameCount <= 0) return;
    if (outLeft.length < frameCount || outRight.length < frameCount) {
      throw RangeError(
        'Buffers de salida insuficientes para $frameCount frames.',
      );
    }
    final leftPtr = calloc<Float>(frameCount);
    final rightPtr = calloc<Float>(frameCount);
    try {
      if (mixIntoExisting) {
        leftPtr.asTypedList(frameCount).setRange(0, frameCount, outLeft);
        rightPtr.asTypedList(frameCount).setRange(0, frameCount, outRight);
      }
      final rc = _nativeBankRenderPlanar(
        _res.bankPtr,
        leftPtr,
        rightPtr,
        frameCount,
        mixIntoExisting ? 1 : 0,
      );
      if (rc != TinySoundFontErrorCode.ok) {
        throw TinySoundFontException(
          'Fallo al renderizar bloque planar en TunnerSf2Bank.',
          errorCode: rc,
        );
      }
      outLeft.setRange(0, frameCount, leftPtr.asTypedList(frameCount));
      outRight.setRange(0, frameCount, rightPtr.asTypedList(frameCount));
    } finally {
      calloc.free(leftPtr);
      calloc.free(rightPtr);
    }
  }

  int attachToEngineTrack(NativeAudioEngineFfi engine, int trackIndex) {
    _ensureAlive();
    if (!engine.isNativeAvailable) {
      return TinySoundFontErrorCode.invalidArg;
    }
    return _nativeBankAttachToEngineTrack(
      _res.bankPtr,
      engine.nativeEnginePointer,
      trackIndex,
    );
  }

  static int detachFromEngineTrack(
    NativeAudioEngineFfi engine,
    int trackIndex,
  ) {
    if (!engine.isNativeAvailable) {
      return TinySoundFontErrorCode.invalidArg;
    }
    return _nativeBankDetachFromEngineTrack(
      engine.nativeEnginePointer,
      trackIndex,
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _finalizer.detach(this);
    _res.release();
  }
}
