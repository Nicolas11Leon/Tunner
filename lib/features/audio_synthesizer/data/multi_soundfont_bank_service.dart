import 'dart:io';
import 'dart:typed_data';

import '../domain/sf2/i_multi_soundfont_bank_service.dart';
import 'native_audio_engine_ffi.dart';
import 'tiny_soundfont_bank_ffi.dart';
import 'tiny_soundfont_ffi.dart';

/// Servicio de aplicacion/infraestructura para carga dinamica de multiples
/// SoundFonts (.sf2) simultaneos y enrutamiento por canal MIDI.
class MultiSoundFontBankService implements IMultiSoundFontBankService {
  final TinySoundFontBankFfi _bank;

  MultiSoundFontBankService({int sampleRate = 44100, int maxVoicesPerSlot = 64})
    : _bank = TinySoundFontBankFfi(
        sampleRate: sampleRate,
        maxVoicesPerSlot: maxVoicesPerSlot,
      );

  TinySoundFontBankFfi get nativeBank => _bank;

  @override
  int get sampleRate => _bank.sampleRate;

  set sampleRate(int value) => _bank.sampleRate = value;

  @override
  int get activeVoiceCount => _bank.activeVoiceCount;

  @override
  int get droppedCommandCount => _bank.droppedCommandCount;

  void setGlobalGainDb(double gainDb) => _bank.setGlobalGainDb(gainDb);

  @override
  Future<void> loadSlotFromFile(int slotIndex, String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw TinySoundFontException(
        'No existe el archivo SoundFont: $filePath',
        errorCode: TinySoundFontErrorCode.loadFailed,
      );
    }
    final bytes = await file.readAsBytes();
    _bank.loadSlotFromBytes(slotIndex, bytes);
  }

  @override
  Future<void> loadSlotFromBytes(int slotIndex, Uint8List sf2Bytes) async {
    _bank.loadSlotFromBytes(slotIndex, sf2Bytes);
  }

  @override
  void unloadSlot(int slotIndex) => _bank.unloadSlot(slotIndex);

  @override
  bool isSlotLoaded(int slotIndex) => _bank.isSlotLoaded(slotIndex);

  @override
  List<MultiSoundFontPresetInfo> listSlotPresets(int slotIndex) =>
      _bank.listSlotPresets(slotIndex);

  @override
  bool hasSlotPreset({
    required int slotIndex,
    required int bank,
    required int preset,
  }) => _bank.hasSlotPreset(slotIndex: slotIndex, bank: bank, preset: preset);

  @override
  void setChannelSlot(int channel, int slotIndex) =>
      _bank.setChannelSlot(channel, slotIndex);

  @override
  int getChannelSlot(int channel) => _bank.getChannelSlot(channel);

  @override
  int getEffectiveChannelSlot(int channel) =>
      _bank.getEffectiveChannelSlot(channel);

  @override
  void noteOn({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  }) {
    _bank.noteOn(
      channel: channel,
      bank: bank,
      preset: preset,
      midiKey: midiKey,
      velocity: velocity,
    );
  }

  @override
  void noteOff({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
  }) {
    _bank.noteOff(
      channel: channel,
      bank: bank,
      preset: preset,
      midiKey: midiKey,
    );
  }

  @override
  void noteOffAll() => _bank.noteOffAll();

  @override
  void reset() => _bank.reset();

  @override
  void renderPlanarInto(
    Float32List outLeft,
    Float32List outRight, {
    required int frameCount,
    bool mixIntoExisting = false,
  }) {
    _bank.renderPlanarInto(
      outLeft,
      outRight,
      frameCount: frameCount,
      mixIntoExisting: mixIntoExisting,
    );
  }

  int attachToEngineTrack(NativeAudioEngineFfi engine, int trackIndex) =>
      _bank.attachToEngineTrack(engine, trackIndex);

  int detachFromEngineTrack(NativeAudioEngineFfi engine, int trackIndex) =>
      TinySoundFontBankFfi.detachFromEngineTrack(engine, trackIndex);

  @override
  void dispose() => _bank.dispose();
}
