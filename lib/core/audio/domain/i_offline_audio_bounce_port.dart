import 'dart:typed_data';

import 'canonical_wav_codec.dart';

/// Resultado de una operacion de exportacion offline (bounce) desde el grafo C11.
class OfflineBounceResult {
  final bool success;
  final String outputPath;
  final int sampleRate;
  final int totalFrames;
  final int trackMask;
  final WavSampleFormat format;
  final Duration elapsed;
  final int errorCode;

  const OfflineBounceResult({
    required this.success,
    required this.outputPath,
    required this.sampleRate,
    required this.totalFrames,
    required this.trackMask,
    required this.format,
    required this.elapsed,
    this.errorCode = 0,
  });

  double get audioDurationSeconds =>
      sampleRate > 0 ? totalFrames / sampleRate : 0.0;

  double get realtimeSpeedup {
    final secs = elapsed.inMicroseconds / 1000000.0;
    if (secs <= 0.0 || audioDurationSeconds <= 0.0) return 0.0;
    return audioDurationSeconds / secs;
  }
}

/// Puerto de dominio para renderizado y bounce offline determinista sin latencia RT.
abstract interface class IOfflineAudioBouncePort {
  bool get isNativeAvailable;
  bool get isDuplexRunning;
  int get sampleRate;
  int get blockSize;

  /// Renderiza [frameCount] tramas estereo offline desde el grafo de audio.
  /// Si [trackMask] es 0 renderiza la mezcla maestra; si es distinto de 0 aisla
  /// las pistas seleccionadas por mascara de bits (`1 << trackIndex`).
  int renderOfflineBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    int? frameCount,
    int trackMask = 0,
  });

  /// Exporta [totalFrames] directamente desde el grafo a un archivo RIFF/WAVE
  /// mas rapido que tiempo real.
  int bounceToWav({
    required String wavPath,
    required int totalFrames,
    int blockFrames = 0,
    int trackMask = 0,
    WavSampleFormat format = WavSampleFormat.ieeeFloat32,
  });
}
