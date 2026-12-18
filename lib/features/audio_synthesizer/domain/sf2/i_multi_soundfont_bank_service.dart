import 'dart:typed_data';

/// Descripcion de un preset contenido en un slot del banco multi-SoundFont.
class MultiSoundFontPresetInfo {
  final int slotIndex;
  final int index;
  final int bank;
  final int presetNumber;
  final String name;

  const MultiSoundFontPresetInfo({
    required this.slotIndex,
    required this.index,
    required this.bank,
    required this.presetNumber,
    required this.name,
  });

  bool get isPercussionBank => bank == 128;
}

/// Contrato de dominio para gestionar multiples SoundFonts (.sf2) simultaneos
/// y su enrutamiento por canal MIDI (0..15) con fallback automatico al slot 0.
abstract class IMultiSoundFontBankService {
  static const int maxSlots = 16;
  static const int midiChannelCount = 16;
  static const int unassignedSlot = -1;

  int get sampleRate;
  int get activeVoiceCount;
  int get droppedCommandCount;

  Future<void> loadSlotFromFile(int slotIndex, String filePath);
  Future<void> loadSlotFromBytes(int slotIndex, Uint8List sf2Bytes);
  void unloadSlot(int slotIndex);
  bool isSlotLoaded(int slotIndex);

  List<MultiSoundFontPresetInfo> listSlotPresets(int slotIndex);
  bool hasSlotPreset({
    required int slotIndex,
    required int bank,
    required int preset,
  });

  void setChannelSlot(int channel, int slotIndex);
  int getChannelSlot(int channel);
  int getEffectiveChannelSlot(int channel);

  void noteOn({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
    double velocity = 0.8,
  });

  void noteOff({
    required int channel,
    required int bank,
    required int preset,
    required int midiKey,
  });

  void noteOffAll();
  void reset();

  void renderPlanarInto(
    Float32List outLeft,
    Float32List outRight, {
    required int frameCount,
    bool mixIntoExisting = false,
  });

  void dispose();
}
