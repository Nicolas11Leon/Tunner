import 'dart:io';

import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../domain/dj_local_file_analysis.dart';

abstract final class DjLocalFileAudioSource {
  static Future<bool> supportsPath(
    NativeAudioEngineFfi? graph,
    String filePath,
  ) async {
    if (filePath.isEmpty ||
        graph == null ||
        !graph.isNativeAvailable ||
        !graph.hasMiniaudio) {
      return false;
    }
    return File(filePath).exists();
  }

  static Future<DjLocalFileAnalysis?> analyze(
    NativeAudioEngineFfi? graph,
    String filePath,
  ) async {
    if (graph == null || !graph.isNativeAvailable || !graph.hasMiniaudio) {
      return null;
    }
    final result = await analyzeLocalFileTempoInBackground(
      filePath,
      customLibraryPath: graph.customLibraryPath,
    );
    if (result == null) return null;
    return DjLocalFileAnalysis(
      bpm: result.bpm,
      duration: result.duration,
      sampleRate: result.sampleRate,
      waveformBands: result.waveformSummary,
    );
  }
}
