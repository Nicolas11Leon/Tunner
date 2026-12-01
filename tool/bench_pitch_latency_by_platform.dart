// ignore_for_file: avoid_print
// Benchmark reproducible de latencia NSDF y PitchAnalysisPipeline (Spike 002).
//
// Uso:
//   ./scripts/build_native_dsp.sh
//   dart compile exe tool/bench_pitch_latency_by_platform.dart -o build/bench_spike002
//   ./build/bench_spike002
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/domain/tuner_dsp_constants.dart';

const int _warmupIterations = 40;
const int _measuredIterations = 300;

Float64List _floatTone(int samples, int fs, double hz) {
  final out = Float64List(samples);
  for (int i = 0; i < samples; i++) {
    out[i] = 0.5 * math.sin(2.0 * math.pi * hz * i / fs);
  }
  return out;
}

Uint8List _pcmTone(int samples, int fs, double hz, int offset) {
  final bytes = Uint8List(samples * 2);
  final bd = ByteData.sublistView(bytes);
  for (int i = 0; i < samples; i++) {
    final v = 0.5 * math.sin(2.0 * math.pi * hz * (offset + i) / fs);
    bd.setInt16(i * 2, (v * 32767.0).round(), Endian.little);
  }
  return bytes;
}

({double p50, double p95, double max}) _statsMs(List<double> timesMs) {
  final sorted = List<double>.from(timesMs)..sort();
  final p50 = sorted[sorted.length ~/ 2];
  final p95 = sorted[(sorted.length * 0.95).floor()];
  return (p50: p50, p95: p95, max: sorted.last);
}

String _resolveNativeLibraryPath() {
  final root = Directory.current.path;
  final sep = Platform.pathSeparator;
  if (Platform.isLinux) {
    return '$root${sep}build${sep}native${sep}libtunner_dsp.so';
  }
  if (Platform.isMacOS) {
    return '$root${sep}build${sep}native${sep}libtunner_dsp.dylib';
  }
  if (Platform.isWindows) {
    final releasePath =
        '$root${sep}build${sep}native${sep}Release${sep}tunner_dsp.dll';
    if (File(releasePath).existsSync()) {
      return releasePath;
    }
    return '$root${sep}build${sep}native${sep}tunner_dsp.dll';
  }
  return '';
}

void _benchNsdfModes(NativeDspFfiBridge? nativeBridge) {
  print('=== NSDF_ONLY_BENCHMARK ===');
  print('mode,N,fs_Hz,f0_Hz,maxLag,p50_ms,p95_ms,max_ms');

  final scratch = McleodScratch();
  final sw = Stopwatch();

  for (final fs in const <int>[44100, 48000, 96000]) {
    final configs = <({int n, double f0})>[
      (
        n: TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 82.41),
        f0: 440.0,
      ),
      (
        n: TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 27.5),
        f0: 27.5,
      ),
    ];

    for (final cfg in configs) {
      final n = cfg.n;
      final f0 = cfg.f0;
      final samples = _floatTone(n, fs, f0);
      final maxLag = math.min((fs / 25.0).ceil(), n - 2);
      scratch.ensureCapacity(n);

      final modes = <({String name, void Function() run})>[
        (
          name: 'dart_direct_OnL',
          run: () => McleodPitchMethod.computeNsdfDirect(
            samples,
            maxLag,
            scratch: scratch,
          ),
        ),
        (
          name: 'dart_fft_wk',
          run: () =>
              McleodPitchMethod.computeNsdf(samples, maxLag, scratch: scratch),
        ),
        if (nativeBridge != null && nativeBridge.isNativeAvailable)
          (
            name: 'c_ffi_fft_wk',
            run: () => McleodPitchMethod.computeNsdf(
              samples,
              maxLag,
              bridge: nativeBridge,
              scratch: scratch,
            ),
          ),
      ];

      for (final mode in modes) {
        final times = <double>[];
        for (int k = 0; k < _warmupIterations + _measuredIterations; k++) {
          sw
            ..reset()
            ..start();
          mode.run();
          sw.stop();
          if (k >= _warmupIterations) {
            times.add(sw.elapsedMicroseconds / 1000.0);
          }
        }
        final s = _statsMs(times);
        print(
          '${mode.name},$n,$fs,$f0,$maxLag,'
          '${s.p50.toStringAsFixed(4)},${s.p95.toStringAsFixed(4)},${s.max.toStringAsFixed(4)}',
        );
      }
    }
  }
}

void _benchPipelinePerHop(NativeDspFfiBridge? nativeBridge) {
  print('=== PIPELINE_PER_HOP_BENCHMARK ===');
  print(
    'engine,instrument_profile,fs_Hz,f0_Hz,N,hop,budget_ms,p50_ms,p95_ms,max_ms,load_p50_pct,load_p95_pct',
  );

  final sw = Stopwatch();
  final profiles =
      <({String label, InstrumentAcousticFilterConfig config, double f0})>[
        (
          label: 'guitar_adaptive_2048',
          config: InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 82.41,
            maxFrequencyHz: 1174.66,
          ),
          f0: 110.0,
        ),
        (
          label: 'voice_adaptive_2048',
          config: InstrumentAcousticFilterConfig.universal(
            enabled: true,
            adaptiveWindowMinFrequencyHz: 65.0,
          ),
          f0: 440.0,
        ),
        (
          label: 'bass_a0_4096',
          config: InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 27.5,
            maxFrequencyHz: 4186.01,
          ),
          f0: 27.5,
        ),
      ];

  final engines = <({String label, NativeDspFfiBridge? bridge})>[
    (label: 'dart_fft_fallback', bridge: null),
    if (nativeBridge != null && nativeBridge.isNativeAvailable)
      (label: 'c_ffi_fft', bridge: nativeBridge),
  ];

  for (final eng in engines) {
    for (final fs in const <int>[44100, 48000, 96000]) {
      for (final p in profiles) {
        final pipeline = PitchAnalysisPipeline(
          sampleRate: fs,
          bridge: eng.bridge,
        )..applyInstrumentFilter(p.config);

        final n = pipeline.windowSize;
        final hop = pipeline.hopSize;
        final budgetMs = hop * 1000.0 / fs;
        final times = <double>[];

        for (int k = 0; k < _warmupIterations + _measuredIterations; k++) {
          final chunk = _pcmTone(hop, fs, p.f0, k * hop);
          sw
            ..reset()
            ..start();
          pipeline.processPcm16(chunk);
          sw.stop();
          if (k >= _warmupIterations) {
            times.add(sw.elapsedMicroseconds / 1000.0);
          }
        }

        final s = _statsMs(times);
        print(
          '${eng.label},${p.label},$fs,${p.f0},$n,$hop,'
          '${budgetMs.toStringAsFixed(2)},${s.p50.toStringAsFixed(4)},'
          '${s.p95.toStringAsFixed(4)},${s.max.toStringAsFixed(4)},'
          '${(100.0 * s.p50 / budgetMs).toStringAsFixed(2)},'
          '${(100.0 * s.p95 / budgetMs).toStringAsFixed(2)}',
        );
      }
    }
  }
}

void main() {
  final libPath = _resolveNativeLibraryPath();
  final bridge = libPath.isNotEmpty && File(libPath).existsSync()
      ? NativeDspFfiBridge(customLibraryPath: libPath)
      : null;

  print('native_available=${bridge?.isNativeAvailable ?? false}');
  print('native_engine=${bridge?.engineName ?? "none"}');

  try {
    _benchNsdfModes(bridge);
    _benchPipelinePerHop(bridge);
  } finally {
    bridge?.dispose();
  }
}
