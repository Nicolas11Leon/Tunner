import 'native_audio_engine_ffi.dart';
import '../../../core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import '../../../core/channels/domain/i_patchbay_audio_sink.dart';

/// Adapta las implementaciones existentes al contrato del patchbay.
class PatchbayAudioSink implements IPatchbayAudioSink {
  PatchbayAudioSink({this.nativeAudioEngine, this.audioDeviceMatrix});

  final NativeAudioEngineFfi? nativeAudioEngine;
  final StudioAudioDeviceMatrixService? audioDeviceMatrix;

  @override
  bool get isNativeAvailable => nativeAudioEngine?.isNativeAvailable ?? false;
  @override
  void setTrackRouteBus(int track, int bus) =>
      nativeAudioEngine?.setTrackRouteBus(track, bus);
  @override
  void setBusGainDb(int bus, double gainDb) =>
      nativeAudioEngine?.setBusGainDb(bus, gainDb);
  @override
  void setTrackGainDb(int track, double gainDb) =>
      nativeAudioEngine?.setTrackGainDb(track, gainDb);
  @override
  void setBusMute(int bus, bool muted) =>
      nativeAudioEngine?.setBusMute(bus, muted);
  @override
  void setTrackMute(int track, bool muted) =>
      nativeAudioEngine?.setTrackMute(track, muted);
  @override
  void setChannelRouting(String channelId, String target) =>
      audioDeviceMatrix?.setChannelRouting(channelId, target);
}
