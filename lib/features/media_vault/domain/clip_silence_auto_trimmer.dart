import 'dart:math' as math;
import 'dart:typed_data';

class AutoTrimRange {
  const AutoTrimRange({required this.startSample, required this.endSample});

  final int startSample;
  final int endSample;

  int get trimmedLength => math.max(0, endSample - startSample);
}

/// Detects leading and trailing silence below `thresholdDb` and computes a
/// non-destructive smart trim range with optional pre/post pad.
class ClipSilenceAutoTrimmer {
  const ClipSilenceAutoTrimmer._();

  static AutoTrimRange detectTrimRange(
    Float64List samples, {
    double thresholdDb = -48.0,
    int padSamples = 64,
  }) {
    if (samples.isEmpty) {
      return const AutoTrimRange(startSample: 0, endSample: 0);
    }
    final thresholdLinear = math.pow(10.0, thresholdDb / 20.0).toDouble();

    var firstActive = -1;
    var lastActive = -1;
    for (var i = 0; i < samples.length; i++) {
      if (samples[i].abs() >= thresholdLinear) {
        firstActive = i;
        break;
      }
    }
    if (firstActive == -1) {
      return const AutoTrimRange(startSample: 0, endSample: 0);
    }
    for (var i = samples.length - 1; i >= firstActive; i--) {
      if (samples[i].abs() >= thresholdLinear) {
        lastActive = i + 1;
        break;
      }
    }

    final start = math.max(0, firstActive - padSamples);
    final end = math.min(samples.length, lastActive + padSamples);
    return AutoTrimRange(startSample: start, endSample: end);
  }
}
