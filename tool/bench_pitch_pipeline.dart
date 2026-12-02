// ignore_for_file: avoid_print
// Benchmark de coste por hop de PitchAnalysisPipeline (spike 005).
//
// Uso:
//   dart compile exe tool/bench_pitch_pipeline.dart -o bench
//   ./bench
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

const int _measuredHops = 300;
const int _warmupHops = 40;

Uint8List _tone(int samples, int fs, double hz, int offset) {
  final bytes = Uint8List(samples * 2);
  final bd = ByteData.sublistView(bytes);
  for (int i = 0; i < samples; i++) {
    final v = 0.5 * math.sin(2 * math.pi * hz * (offset + i) / fs);
    bd.setInt16(i * 2, (v * 32767).round(), Endian.little);
  }
  return bytes;
}

void main() {
  print(
    'fs_Hz,f0_Hz,N,hop,presupuesto_ms,mediana_ms,p95_ms,max_ms,'
    'carga_mediana_pct,carga_p95_pct',
  );
  for (final fs in <int>[44100, 48000, 96000]) {
    for (final f0 in <double>[27.5, 110.0, 440.0]) {
      final pipeline = PitchAnalysisPipeline()..setSampleRate(fs);
      final hop = pipeline.hopSize;
      final budgetMs = hop * 1000.0 / fs;
      final times = <double>[];
      final sw = Stopwatch();
      for (int k = 0; k < _warmupHops + _measuredHops; k++) {
        final chunk = _tone(hop, fs, f0, k * hop);
        sw
          ..reset()
          ..start();
        pipeline.processPcm16(chunk);
        sw.stop();
        if (k >= _warmupHops) times.add(sw.elapsedMicroseconds / 1000.0);
      }
      times.sort();
      final med = times[times.length ~/ 2];
      final p95 = times[(times.length * 0.95).floor()];
      print(
        '$fs,$f0,${pipeline.windowSize},$hop,'
        '${budgetMs.toStringAsFixed(2)},${med.toStringAsFixed(3)},'
        '${p95.toStringAsFixed(3)},${times.last.toStringAsFixed(3)},'
        '${(100 * med / budgetMs).toStringAsFixed(1)},'
        '${(100 * p95 / budgetMs).toStringAsFixed(1)}',
      );
    }
  }
}
