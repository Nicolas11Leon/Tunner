import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../domain/multitrack_session_entity.dart';

/// Cola latest-wins acotada para el análisis tímbrico del Practice Recorder.
class PracticeRecorderSpectralQueue {
  PracticeRecorderSpectralQueue({
    required IHeavyComputeRunner runner,
    required IStudioLogger logger,
    required bool Function(int generation) isGenerationCurrent,
    required void Function(TimedSpectralSample sample) onResult,
  }) : _runner = runner,
       _logger = logger,
       _isGenerationCurrent = isGenerationCurrent,
       _onResult = onResult;

  static const HarmonicSeriesAnalyzer _analyzer = HarmonicSeriesAnalyzer(
    maxHarmonics: 8,
  );

  final IHeavyComputeRunner _runner;
  final IStudioLogger _logger;
  final bool Function(int generation) _isGenerationCurrent;
  final void Function(TimedSpectralSample sample) _onResult;
  _PendingSpectralAnalysis? _pending;
  Future<void>? _drain;
  int replacedJobs = 0;
  bool _disposed = false;

  int get queuedJobs => (_drain == null ? 0 : 1) + (_pending == null ? 0 : 1);

  void enqueue({
    required int timeMs,
    required double fundamentalHz,
    required double sampleRate,
    required List<double> samples,
    required int generation,
  }) {
    if (_disposed || samples.isEmpty) return;
    final packed = Float64List.fromList(samples);
    final job = _PendingSpectralAnalysis(
      timeMs: timeMs,
      fundamentalHz: fundamentalHz,
      sampleRate: sampleRate,
      generation: generation,
      samples: TransferableTypedData.fromList([packed.buffer.asUint8List()]),
    );
    if (_drain != null) {
      if (_pending != null) replacedJobs++;
      _pending = job;
    } else {
      _pending = job;
      _drain = _run();
    }
  }

  Future<void> flush() async {
    while (_drain != null) {
      await _drain;
    }
  }

  void clearPending() => _pending = null;

  void dispose() {
    _disposed = true;
    _pending = null;
  }

  Future<void> _run() async {
    try {
      while (!_disposed) {
        final job = _pending;
        if (job == null) break;
        _pending = null;
        try {
          final result = await _runner.run(() {
            final samples = job.samples.materialize().asFloat64List();
            final timbre = _analyzer.analyze(
              fundamentalHz: job.fundamentalHz,
              samples: samples,
              sampleRate: job.sampleRate,
            );
            double sumSquares = 0.0;
            for (final value in samples) {
              sumSquares += value * value;
            }
            final rms = samples.isEmpty
                ? 0.0
                : math.sqrt(sumSquares / samples.length).clamp(0.0, 1.0);
            return (
              timbre.spectralCentroidHz,
              timbre.totalHarmonicDistortionPercent,
              rms,
              timbre.harmonics.isNotEmpty,
            );
          });
          if (result.$4 && !_disposed && _isGenerationCurrent(job.generation)) {
            _onResult(
              TimedSpectralSample(
                timeMs: job.timeMs,
                spectralCentroidHz: result.$1,
                thdPercent: result.$2,
                rmsEnergy: result.$3,
              ),
            );
          }
        } catch (error, stackTrace) {
          _logger.warning(
            'PracticeRecorderController',
            'Falló el análisis tímbrico de una ventana PCM: $error',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    } finally {
      _drain = null;
      if (_pending != null && !_disposed) _drain = _run();
    }
  }
}

class _PendingSpectralAnalysis {
  const _PendingSpectralAnalysis({
    required this.timeMs,
    required this.fundamentalHz,
    required this.sampleRate,
    required this.generation,
    required this.samples,
  });

  final int timeMs;
  final double fundamentalHz;
  final double sampleRate;
  final int generation;
  final TransferableTypedData samples;
}
