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
        continue;
      }
      nativeLatencies.add(watch.elapsedMicroseconds.toDouble());
      nativeProcessing.add(worker.processingNanoseconds / 1000.0);
    }
    final cpuAfter = worker.processCpuNanoseconds;
    final rssAfter = ProcessInfo.currentRss;
    final mode = Platform.environment['TUNNER_BENCHMARK_MODE'] ?? 'jit';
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
      'process_cpu_delta_ns=${cpuAfter - cpuBefore} '
      'process_cpu_per_completed_window_ns=${nativeLatencies.isEmpty ? 0 : (cpuAfter - cpuBefore) ~/ nativeLatencies.length}',
    );
    stdout.writeln('native_allocated_bytes=${worker.nativeAllocatedBytes}');
    stdout.writeln(
      'rss_before_bytes=$rssBefore rss_after_bytes=$rssAfter rss_delta_bytes=${rssAfter - rssBefore}',
    );
    stdout.writeln(
      'native_dropped=${worker.droppedWindows} completed=${nativeLatencies.length}',
    );
  } finally {
    worker.dispose();
  }
}
