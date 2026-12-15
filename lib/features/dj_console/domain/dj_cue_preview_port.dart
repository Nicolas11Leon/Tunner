import 'dart:typed_data';

/// Port for auditioning a short sample through the selected physical Cue output.
abstract interface class IDjCuePreviewPlayer {
  Future<bool> previewCueTrack(Float32List samples, {required int sampleRate});

  void stopCuePreview();
}

/// Narrow native engine surface used by [IDjCuePreviewPlayer] implementations.
abstract interface class IDjCuePreviewEngine {
  bool get isAvailable;
  bool get hasMiniaudio;
  Set<String> get playbackDeviceIds;

  int selectOutputDevice(String deviceId);
  int playSample(Float32List samples, {required int sampleRate});
  int startPlayback();
  void stopPlayback();
  void dispose();
}
