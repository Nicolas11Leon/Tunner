import 'dart:io';
import 'dart:isolate';

import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../domain/dj_local_file_analysis.dart';
import '../domain/dj_harmonic_camelot_engine.dart';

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
      detailedWaveform: true,
    );
    if (result == null) return null;
    final libraryPath = graph.customLibraryPath;
    final key = await Isolate.run(() {
      final samples = readNativeFileKeySamples(
        filePath,
        customLibraryPath: libraryPath,
      );
      return samples == null
          ? null
          : DjHarmonicCamelotEngine.estimateCamelotKeyOrNull(
              samples,
              sampleRate: 22050,
            )?.code;
    });
    return DjLocalFileAnalysis(
      bpm: result.bpm,
      camelotCode: key,
      duration: result.duration,
      sampleRate: result.sampleRate,
      waveformBands: result.waveformSummary,
    );
  }
}
