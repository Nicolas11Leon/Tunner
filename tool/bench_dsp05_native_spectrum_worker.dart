import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/core/audio/domain/radix2_fft_engine.dart';
import 'package:tunner/features/tuner/data/native_spectrum_worker_ffi.dart';

double percentile(List<double> sorted, double q) {
  final index = ((sorted.length - 1) * q).round();
  return sorted[index];
}

String summarize(List<double> micros) {
  if (micros.isEmpty) return 'no samples';
  final sorted = List<double>.of(micros)..sort();
  return 'p50=${percentile(sorted, 0.50).toStringAsFixed(1)}us '
      'p95=${percentile(sorted, 0.95).toStringAsFixed(1)}us '
      'p99=${percentile(sorted, 0.99).toStringAsFixed(1)}us '
      'max=${sorted.last.toStringAsFixed(1)}us';
}

Future<void> main() async {
  const fftSize = 4096;
  const sampleRate = 44100;
  const iterations = 300;
  final samples = Float64List.fromList(
    List<double>.generate(
      fftSize,
      (i) =>
          0.7 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate) +
          0.13 * math.sin(2.0 * math.pi * 1320.0 * i / sampleRate),
    ),
  );
  final dartFft = Radix2FftEngine(fftSize);
  for (var i = 0; i < 50; i++) {
    dartFft.computeMagnitudeSpectrum(samples, length: fftSize);
  }
  final dartTimes = <double>[];
  for (var i = 0; i < iterations; i++) {
    final watch = Stopwatch()..start();
    dartFft.computeMagnitudeSpectrum(samples, length: fftSize);
    dartTimes.add(watch.elapsedMicroseconds.toDouble());
  }

  final libraryName = Platform.isMacOS
      ? 'libtunner_dsp.dylib'
      : 'libtunner_dsp.so';
  final library = File('build/native/$libraryName');
  if ((!Platform.isLinux && !Platform.isMacOS) || !library.existsSync()) {
    stderr.writeln(
      'Native benchmark requires build/native/$libraryName on Linux or macOS.',
    );
    exitCode = 2;
    return;
  }
  final worker = NativeSpectrumWorkerFfi(libraryPath: library.absolute.path);
  try {
    worker.configure(fftSize: fftSize, sampleRate: sampleRate);
    if (!worker.isAvailable || worker.fftSize != fftSize) {
      stderr.writeln('Native worker unavailable for this platform/build.');
      exitCode = 2;
      return;
    }
    final nativeLatencies = <double>[];
    final nativeProcessing = <double>[];
    var dropped = 0;
    final rssBefore = ProcessInfo.currentRss;
    final cpuBefore = worker.processCpuNanoseconds;
    for (var i = 0; i < iterations; i++) {
      final watch = Stopwatch()..start();
      if (!worker.submit(samples, start: 0, length: fftSize)) {
        stderr.writeln('Native worker queue dropped at iteration $i.');
        continue;
      }
      var count = 0;
      for (var attempt = 0; attempt < 100 && count == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        count = worker.readLatest();
      }
      if (count == 0) {
        stderr.writeln('Native snapshot timeout at iteration $i.');
        dropped++;
        continue;
      }
      nativeLatencies.add(watch.elapsedMicroseconds.toDouble());
      nativeProcessing.add(worker.processingNanoseconds / 1000.0);
    }
    final cpuAfter = worker.processCpuNanoseconds;
    final rssAfter = ProcessInfo.currentRss;
    final mode = Platform.environment['TUNNER_BENCHMARK_MODE'] ?? 'jit';
    Map<String, double> stats(List<double> values) {
      final sorted = List<double>.of(values)..sort();
      if (sorted.isEmpty) return <String, double>{};
      return <String, double>{
        'p50': percentile(sorted, 0.50),
        'p95': percentile(sorted, 0.95),
        'p99': percentile(sorted, 0.99),
        'max': sorted.last,
      };
    }

    final droppedTotal = dropped + worker.droppedWindows;
    final completed = nativeLatencies.length;
    final cpuDelta = cpuAfter - cpuBefore;
    final result = <String, Object>{
      'schema_version': 1,
      'host': Platform.operatingSystem,
      'mode': mode,
      'sample_rate_hz': sampleRate,
      'fft_size': fftSize,
      'windows_requested': iterations,
      'windows_completed': completed,
      'windows_dropped': droppedTotal,
      'dart_sync_us': stats(dartTimes),
      'native_submit_to_snapshot_us': stats(nativeLatencies),
      'native_window_processing_us': stats(nativeProcessing),
      'process_cpu_delta_ns': cpuDelta,
      'process_cpu_per_completed_window_ns': completed == 0
          ? 0
          : cpuDelta / completed,
      'native_allocated_bytes': worker.nativeAllocatedBytes,
      'rss_before_bytes': rssBefore,
      'rss_after_bytes': rssAfter,
      'rss_delta_bytes': rssAfter - rssBefore,
    };
    stdout.writeln(
      'host=${Platform.operatingSystem} mode=$mode sampleRate=$sampleRate fft=$fftSize windows=$iterations',
    );
    stdout.writeln('dart_sync ${summarize(dartTimes)}');
    stdout.writeln(
      'native_worker_submit_to_snapshot ${summarize(nativeLatencies)}',
    );
    stdout.writeln(
      'native_worker_window_processing ${summarize(nativeProcessing)}',
    );
    stdout.writeln(
      'process_cpu_delta_ns=$cpuDelta process_cpu_per_completed_window_ns=${result['process_cpu_per_completed_window_ns']}',
    );
    stdout.writeln('native_allocated_bytes=${worker.nativeAllocatedBytes}');
    stdout.writeln(
      'rss_before_bytes=$rssBefore rss_after_bytes=$rssAfter rss_delta_bytes=${rssAfter - rssBefore}',
    );
    stdout.writeln('native_dropped=$droppedTotal completed=$completed');
    final jsonPath = Platform.environment['TUNNER_BENCHMARK_JSON'];
    if (jsonPath != null && jsonPath.isNotEmpty) {
      final output = File(jsonPath);
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(result)}\n',
      );
    }
    if (completed != iterations || droppedTotal != 0) {
      stderr.writeln(
        'Benchmark invalid: expected $iterations snapshots, completed $completed, dropped $droppedTotal.',
      );
      exitCode = 3;
    }
  } finally {
    worker.dispose();
  }
}
