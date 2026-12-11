import '../domain/audio_device_entity.dart';

/// Pure fallback catalog used when no native playback device enumeration exists.
class AudioMatrixDefaultDevices {
  const AudioMatrixDefaultDevices._();

  static List<AudioDeviceEntity> outputs() => [
    AudioDeviceEntity.defaultOutput(),
    AudioDeviceEntity.cueHeadphones(),
    const AudioDeviceEntity(
      id: 'external_dac_usb',
      label: 'Interfaz USB / DAC Externo',
      direction: AudioDeviceDirection.output,
      channels: 2,
      supportedSampleRates: [44100, 48000, 96000],
    ),
  ];

  static List<AudioDeviceEntity> inputsOrDefault(
    List<AudioDeviceEntity> inputs,
  ) => inputs.isNotEmpty ? inputs : [AudioDeviceEntity.systemDefault()];
}
