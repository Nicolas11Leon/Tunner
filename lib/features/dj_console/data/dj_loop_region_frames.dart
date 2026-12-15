import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';

abstract final class DjLoopRegionFrames {
  static bool apply(
    NativeAudioEngineFfi graph,
    int track,
    int rate,
    int? startMs,
    double? endMs,
  ) {
    final enabled = startMs != null && endMs != null && endMs > startMs;
    final start = enabled ? (startMs * rate / 1000).round() : 0;
    final end = enabled ? (endMs * rate / 1000).round() : 0;
    return graph.setTrackLoopRegion(track, start, end, enabled) == 0;
  }
}
