import 'dart:math' as math;

import 'polyphonic_multitone_detector.dart';
import 'polyphonic_pitch_entity.dart';

typedef PolyphonicAnalysis = ({
  PolyphonicMultiToneAnalysisResult result,
  double rms,
});

typedef PolyphonicResultCallback =
    void Function(PolyphonicMultiToneAnalysisResult result, double rms);

/// Accepts PCM windows and delivers chord analysis results.
abstract interface class IPolyphonicAnalysisWorker {
  void submit({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
    required PolyphonicResultCallback onResult,
  });
  Future<PolyphonicAnalysis> analyzeFile({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
  });
  void dispose();
}

/// Synchronous adapter for deterministic consumers and tests.
class InlinePolyphonicAnalysisWorker implements IPolyphonicAnalysisWorker {
  final PolyphonicMultiToneDetector detector;
  InlinePolyphonicAnalysisWorker(this.detector);

  @override
  void submit({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
    required PolyphonicResultCallback onResult,
  }) {
    var sum = 0.0;
    for (final sample in samples) {
      sum += sample * sample;
    }
    final rms = samples.isEmpty ? 0.0 : math.sqrt(sum / samples.length);
    onResult(
      detector.detectFromSamples(
        samples: samples,
        sampleRate: sampleRate,
        a4Ref: a4Ref,
      ),
      rms,
    );
  }

  @override
  Future<PolyphonicAnalysis> analyzeFile({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
  }) async {
    late PolyphonicAnalysis analysis;
    for (var frame = 0; frame < 2; frame++) {
      submit(
        samples: samples,
        sampleRate: sampleRate,
        a4Ref: a4Ref,
        onResult: (result, rms) => analysis = (result: result, rms: rms),
      );
    }
    return analysis;
  }

  @override
  void dispose() {}
}
