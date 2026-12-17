import 'audio_device_entity.dart';
import 'audio_engine_latency_metrics.dart';
import 'i_master_bus_audio_tap.dart';

/// Operaciones nativas que necesita la matriz de dispositivos y masterización.
abstract interface class INativeAudioEnginePort implements IMasterBusAudioTap {
  AudioEngineLatencyMetrics? readLatencyMetrics();
  List<AudioDeviceEntity> listPlaybackDevices();
  List<AudioDeviceEntity> listCaptureDevices();
  int reconfigure({required int sampleRate, required int blockSize});
  int selectOutputDevice(String deviceId);
  int selectInputDevice(String deviceId);
  String getSelectedInputDevice();
  int selectCueOutputDevice(String deviceId);
  int setGainRampMs(int milliseconds);
  int setMasterGainDb(double gainDb, {double rampMs = 0.0});
  int setMasterMute(bool muted);
  int setMasterLimiter({
    required bool enabled,
    double thresholdDb = -0.3,
    double releaseMs = 50.0,
  });
  int setMasterLimiterMultiband(bool enabled);
  int setMasterEqBand(
    int band, {
    required double gainLinear,
    bool kill = false,
    double rampMs = 5.0,
  });
  int setMasterEqBypass(bool bypassed, {double rampMs = 5.0});
  int setMasterCompThreshold(double thresholdDb);
  int setMasterCompRatio(double ratio);
  int setMasterCompBypass(bool bypassed);
  int setMasterMono(bool mono);

  /// Configures a supported logical practice channel without exposing C11 indices.
  int setChannelBinauralPanner(
    String channelId, {
    required bool enabled,
    required double azimuthDegrees,
    double rampMs = 5.0,
  });
}

/// Expone el motor nativo asociado a un adaptador de salida.
abstract interface class INativeAudioEngineProvider {
  INativeAudioEnginePort get nativeEngine;
}
