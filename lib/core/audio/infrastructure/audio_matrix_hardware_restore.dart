import '../domain/audio_device_entity.dart';
import '../domain/gain_ramp_preferences.dart';
import '../domain/audio_device_matrix_entity.dart';
import '../domain/i_native_audio_engine_port.dart';
import 'audio_matrix_default_devices.dart';

/// Proyecta los campos persistidos y reconcilia las selecciones con el hardware presente.
abstract final class AudioMatrixHardwareRestore {
  static AudioDeviceEntity requireDevice(
    List<AudioDeviceEntity> devices,
    String id,
    String kind,
  ) => devices.firstWhere(
    (device) => device.id == id,
    orElse: () => throw ArgumentError.value(
      id,
      'deviceId',
      'Audio $kind device "$id" does not exist in available devices.',
    ),
  );

  static AudioDeviceMatrixEntity preferences(
    AudioDeviceMatrixEntity current,
    AudioDeviceMatrixEntity saved,
    GainRampPreferences gainRamp,
  ) {
    return current.copyWith(
      gainRamp: gainRamp,
      bufferSize: saved.bufferSize,
      sampleRate: saved.sampleRate,
      masterGain: saved.masterGain,
      isMuted: saved.isMuted,
      isDimmed: saved.isDimmed,
      isMono: saved.isMono,
      channelRoutings: saved.channelRoutings,
      activeInputDevice: saved.activeInputDevice,
      activeOutputDevice: saved.activeOutputDevice,
      cueOutputDevice: saved.cueOutputDevice,
      eqLowDb: saved.eqLowDb,
      eqMidDb: saved.eqMidDb,
      eqHighDb: saved.eqHighDb,
      isEqBypassed: saved.isEqBypassed,
      compThresholdDb: saved.compThresholdDb,
      compRatio: saved.compRatio,
      isCompBypassed: saved.isCompBypassed,
      binauralPannerEnabled: saved.binauralPannerEnabled,
      binauralPannerAzimuthDegrees: saved.binauralPannerAzimuthDegrees,
    );
  }

  static AudioDeviceMatrixEntity devices(
    AudioDeviceMatrixEntity current,
    List<AudioDeviceEntity> inputDevices,
    List<AudioDeviceEntity> outputDevices,
  ) {
    AudioDeviceEntity activeIn = current.activeInputDevice;
    if (inputDevices.isNotEmpty) {
      activeIn = inputDevices.firstWhere(
        (d) => d.id == current.activeInputDevice.id,
        orElse: () => inputDevices.first,
      );
    }

    AudioDeviceEntity activeOut = current.activeOutputDevice;
    if (outputDevices.isNotEmpty) {
      activeOut = outputDevices.firstWhere(
        (d) => d.id == current.activeOutputDevice.id,
        orElse: () => outputDevices.first,
      );
    }

    return current.copyWith(
      availableInputs: AudioMatrixDefaultDevices.inputsOrDefault(inputDevices),
      availableOutputs: outputDevices,
      activeInputDevice: activeIn,
      activeOutputDevice: activeOut,
    );
  }

  static List<AudioDeviceEntity> resolveInputDevices(
    List<AudioDeviceEntity> inputDevices,
    INativeAudioEnginePort? nativeEngine,
  ) {
    if (nativeEngine != null &&
        nativeEngine.isNativeAvailable &&
        inputDevices.length <= 1 &&
        inputDevices.every((d) => d.id == 'default')) {
      final nativeInputs = nativeEngine.listCaptureDevices();
      if (nativeInputs.isNotEmpty) {
        return nativeInputs;
      }
    }
    return inputDevices;
  }
}
