import 'dart:math' as math;

/// A single voiced pitch observation for vocal vibrato & glissando tracking.
class VocalPitchSample {
  final int timestampMs;
  final double frequencyHz;

  const VocalPitchSample({
    required this.timestampMs,
    required this.frequencyHz,
  });
}

/// Result of analyzing a voiced contour window for vocal vibrato and glissando.
class VibratoAnalysisResult {
  final double vibratoRateHz;
  final double vibratoExtentCents;
  final bool isVibratoDetected;
  final double glissandoSlopeCentsPerSec;
  final bool isGlissandoDetected;
  final double meanCentsFromA4;

  const VibratoAnalysisResult({
    required this.vibratoRateHz,
    required this.vibratoExtentCents,
    required this.isVibratoDetected,
    required this.glissandoSlopeCentsPerSec,
    required this.isGlissandoDetected,
    required this.meanCentsFromA4,
  });

  static const VibratoAnalysisResult empty = VibratoAnalysisResult(
    vibratoRateHz: 0.0,
    vibratoExtentCents: 0.0,
    isVibratoDetected: false,
    glissandoSlopeCentsPerSec: 0.0,
    isGlissandoDetected: false,
    meanCentsFromA4: 0.0,
  );
}

/// Pure acoustic analyzer for vocal practice: separates linear glissando
/// trajectory from periodic vibrato modulation (rate in Hz, extent in cents).
abstract final class VocalVibratoGlissandoAnalyzer {
  static const double minVibratoRateHz = 3.0;
  static const double maxVibratoRateHz = 10.0;
  static const double minVibratoExtentCents = 12.0;
  static const double glissandoThresholdCentsPerSec = 120.0;

  static VibratoAnalysisResult analyze(List<VocalPitchSample> samples) {
    final valid = samples
        .where((s) => s.frequencyHz.isFinite && s.frequencyHz > 0.0)
        .toList(growable: false);
    if (valid.length < 8) {
      return VibratoAnalysisResult.empty;
    }

    final t0 = valid.first.timestampMs;
    final durationSec = (valid.last.timestampMs - t0) / 1000.0;
    if (durationSec <= 0.15) {
      return VibratoAnalysisResult.empty;
    }

    final times = <double>[];
    final cents = <double>[];
    double sumT = 0.0;
    double sumC = 0.0;

    for (final s in valid) {
      final t = (s.timestampMs - t0) / 1000.0;
      final c = 1200.0 * (math.log(s.frequencyHz / 440.0) / math.ln2);
      times.add(t);
      cents.add(c);
      sumT += t;
      sumC += c;
    }

    final n = valid.length;
    final meanT = sumT / n;
    final meanC = sumC / n;

    // Linear regression slope (cents / second) for glissando detection.
    double num = 0.0;
    double den = 0.0;
    for (int i = 0; i < n; i++) {
      final dt = times[i] - meanT;
      num += dt * (cents[i] - meanC);
      den += dt * dt;
    }
    final slope = den > 1e-9 ? num / den : 0.0;
    final intercept = meanC - (slope * meanT);

    // Detrend contour to isolate periodic vibrato modulation.
    final residuals = List<double>.generate(
      n,
      (i) => cents[i] - (intercept + slope * times[i]),
      growable: false,
    );

    double minRes = 0.0;
    double maxRes = 0.0;
    int zeroCrossings = 0;
    for (int i = 0; i < n; i++) {
      final r = residuals[i];
      if (r < minRes) minRes = r;
      if (r > maxRes) maxRes = r;
      if (i > 0) {
        final prev = residuals[i - 1];
        if ((prev < 0 && r >= 0) || (prev > 0 && r <= 0)) {
          zeroCrossings++;
        }
      }
    }

    final extentCents = (maxRes - minRes) * 0.5;
    final rateHz = (zeroCrossings / 2.0) / durationSec;
    final isVibrato =
        extentCents >= minVibratoExtentCents &&
        rateHz >= minVibratoRateHz &&
        rateHz <= maxVibratoRateHz;
    final isGlissando = slope.abs() >= glissandoThresholdCentsPerSec;

    return VibratoAnalysisResult(
      vibratoRateHz: isVibrato ? rateHz : 0.0,
      vibratoExtentCents: extentCents,
      isVibratoDetected: isVibrato,
      glissandoSlopeCentsPerSec: slope,
      isGlissandoDetected: isGlissando,
      meanCentsFromA4: meanC,
    );
  }
}
