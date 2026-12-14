import 'dart:typed_data';

/// Bounded metadata extracted from a local audio file without retaining PCM.
class DjLocalFileAnalysis {
  final double? bpm;
  final Duration duration;
  final int sampleRate;
  final Float32List waveformBands;

  const DjLocalFileAnalysis({
    required this.bpm,
    required this.duration,
    required this.sampleRate,
    required this.waveformBands,
  });
}
