import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/core/audio/domain/offline_wav_decoder.dart';

/// Quantitative signal-quality report produced by [WavSignalInspector].
class WavInspectionResult {
  final int sampleCount;
  final int sampleRate;
  final double peakAmplitude;
  final double rms;
  final double dcOffset;
  final double diffSigma;
  final List<int> clickIndices;
  final double? nonHarmonicEnergyRatio;
  final bool hasClicks;
  final bool hasExcessiveDcOffset;
  final bool hasExcessiveNonHarmonicEnergy;

  const WavInspectionResult({
    required this.sampleCount,
    required this.sampleRate,
    required this.peakAmplitude,
    required this.rms,
    required this.dcOffset,
    required this.diffSigma,
    required this.clickIndices,
    required this.nonHarmonicEnergyRatio,
    required this.hasClicks,
    required this.hasExcessiveDcOffset,
    required this.hasExcessiveNonHarmonicEnergy,
  });

  int get clickCount => clickIndices.length;

  /// True when the signal is non-silent and passes click, DC offset, and harmonicity checks.
  bool get isClean =>
      rms > 0.0 &&
      !hasClicks &&
      !hasExcessiveDcOffset &&
      !hasExcessiveNonHarmonicEnergy;
}

/// Pure-Dart acoustic inspector for PCM sample buffers and RIFF/WAVE bytes.
///
/// Computes peak amplitude, RMS, DC offset (mean), first-difference click
/// transients (`|x[n] - x[n-1]| > 8 * sigma_diff`), and non-harmonic energy
/// ratio via orthogonal DFT subspace projection onto `k * f0`.
class WavSignalInspector {
  static const double defaultClickSigmaMultiplier = 8.0;
  static const double defaultMaxDcOffset = 0.01;
  static const double defaultMaxNonHarmonicRatio = 0.05;
  static const int defaultMaxHarmonics = 16;

  const WavSignalInspector();

  /// Decodes RIFF/WAVE [wavBytes] with [OfflineWavDecoder] and inspects its mono samples.
  WavInspectionResult inspectWavBytes(
    Uint8List wavBytes, {
    double? fundamentalHz,
    double clickSigmaMultiplier = defaultClickSigmaMultiplier,
    double maxDcOffset = defaultMaxDcOffset,
    double maxNonHarmonicRatio = defaultMaxNonHarmonicRatio,
    int maxHarmonics = defaultMaxHarmonics,
  }) {
    final decoded = OfflineWavDecoder.decode(wavBytes);
    return inspectSamples(
      decoded.samples,
      sampleRate: decoded.sampleRate,
      fundamentalHz: fundamentalHz,
      clickSigmaMultiplier: clickSigmaMultiplier,
      maxDcOffset: maxDcOffset,
      maxNonHarmonicRatio: maxNonHarmonicRatio,
      maxHarmonics: maxHarmonics,
    );
  }

  /// Inspects normalized floating-point [samples] at [sampleRate].
  WavInspectionResult inspectSamples(
    List<double> samples, {
    required int sampleRate,
    double? fundamentalHz,
    double clickSigmaMultiplier = defaultClickSigmaMultiplier,
    double maxDcOffset = defaultMaxDcOffset,
    double maxNonHarmonicRatio = defaultMaxNonHarmonicRatio,
    int maxHarmonics = defaultMaxHarmonics,
  }) {
    final n = samples.length;
    if (n == 0) {
      return const WavInspectionResult(
        sampleCount: 0,
        sampleRate: 0,
        peakAmplitude: 0.0,
        rms: 0.0,
        dcOffset: 0.0,
        diffSigma: 0.0,
        clickIndices: <int>[],
        nonHarmonicEnergyRatio: null,
        hasClicks: false,
        hasExcessiveDcOffset: false,
        hasExcessiveNonHarmonicEnergy: false,
      );
    }

    double peak = 0.0;
    double sum = 0.0;
    double sumSq = 0.0;

    for (int i = 0; i < n; i++) {
      final x = samples[i];
      final absX = x.abs();
      if (absX > peak) peak = absX;
      sum += x;
      sumSq += x * x;
    }

    final dcOffset = sum / n;
    final rms = math.sqrt(sumSq / n);

    final clickAnalysis = _detectClicks(
      samples,
      sigmaMultiplier: clickSigmaMultiplier,
    );

    final double? nonHarmonicRatio =
        (fundamentalHz != null && fundamentalHz > 0.0 && sampleRate > 0)
            ? _computeNonHarmonicEnergyRatio(
                samples,
                totalEnergy: sumSq,
                sampleRate: sampleRate,
                fundamentalHz: fundamentalHz,
                maxHarmonics: maxHarmonics,
              )
            : null;

    final hasExcessiveDc = dcOffset.abs() > maxDcOffset;
    final hasExcessiveNonHarmonic =
        nonHarmonicRatio != null && nonHarmonicRatio > maxNonHarmonicRatio;

    return WavInspectionResult(
      sampleCount: n,
      sampleRate: sampleRate,
      peakAmplitude: peak,
      rms: rms,
      dcOffset: dcOffset,
      diffSigma: clickAnalysis.sigmaDiff,
      clickIndices: clickAnalysis.indices,
      nonHarmonicEnergyRatio: nonHarmonicRatio,
      hasClicks: clickAnalysis.indices.isNotEmpty,
      hasExcessiveDcOffset: hasExcessiveDc,
      hasExcessiveNonHarmonicEnergy: hasExcessiveNonHarmonic,
    );
  }

  _ClickDetectionResult _detectClicks(
    List<double> samples, {
    required double sigmaMultiplier,
  }) {
    final n = samples.length;
    if (n < 2) {
      return const _ClickDetectionResult(sigmaDiff: 0.0, indices: <int>[]);
    }

    final diffCount = n - 1;
    final diffs = Float64List(diffCount);
    double sumDiff = 0.0;
    for (int i = 0; i < diffCount; i++) {
      final d = samples[i + 1] - samples[i];
      diffs[i] = d;
      sumDiff += d;
    }
    final meanDiff = sumDiff / diffCount;

    double varSum = 0.0;
    for (int i = 0; i < diffCount; i++) {
      final centered = diffs[i] - meanDiff;
      varSum += centered * centered;
    }
    final sigmaDiff = math.sqrt(varSum / diffCount);

    final clickIndices = <int>[];
    if (sigmaDiff <= 1e-12) {
      for (int i = 0; i < diffCount; i++) {
        if (diffs[i].abs() > 1e-9) {
          clickIndices.add(i + 1);
        }
      }
      return _ClickDetectionResult(
        sigmaDiff: sigmaDiff,
        indices: clickIndices,
      );
    }

    final threshold = sigmaMultiplier * sigmaDiff;
    for (int i = 0; i < diffCount; i++) {
      if (diffs[i].abs() > threshold) {
        clickIndices.add(i + 1);
      }
    }

    return _ClickDetectionResult(
      sigmaDiff: sigmaDiff,
      indices: clickIndices,
    );
  }

  /// Projects [samples] onto the harmonic DFT basis `{cos(2*pi*k*f0*t), sin(2*pi*k*f0*t)}`
  /// for `k = 1..K` below Nyquist using Modified Gram-Schmidt orthonormalization.
  ///
  /// Orthonormalizing the DFT harmonic basis eliminates cross-harmonic leakage
  /// on non-integer-period windows while preserving exact Parseval energy bounds
  /// (`0 <= nonHarmonicEnergyRatio <= 1`).
  double _computeNonHarmonicEnergyRatio(
    List<double> samples, {
    required double totalEnergy,
    required int sampleRate,
    required double fundamentalHz,
    required int maxHarmonics,
  }) {
    if (totalEnergy <= 1e-15) {
      return 0.0;
    }

    final n = samples.length;
    final nyquist = sampleRate / 2.0;
    final twoPiOverFs = 2.0 * math.pi / sampleRate;
    final basis = <Float64List>[];

    for (int k = 1; k <= maxHarmonics; k++) {
      final freq = k * fundamentalHz;
      if (freq >= nyquist) break;

      final omega = twoPiOverFs * freq;
      final cosVec = Float64List(n);
      final sinVec = Float64List(n);
      for (int i = 0; i < n; i++) {
        final angle = omega * i;
        cosVec[i] = math.cos(angle);
        sinVec[i] = math.sin(angle);
      }

      _orthonormalizeAndAdd(basis, cosVec);
      _orthonormalizeAndAdd(basis, sinVec);
    }

    double harmonicEnergy = 0.0;
    for (final q in basis) {
      double dot = 0.0;
      for (int i = 0; i < n; i++) {
        dot += samples[i] * q[i];
      }
      harmonicEnergy += dot * dot;
    }

    final nonHarmonicEnergy = math.max(0.0, totalEnergy - harmonicEnergy);
    return (nonHarmonicEnergy / totalEnergy).clamp(0.0, 1.0);
  }

  void _orthonormalizeAndAdd(List<Float64List> basis, Float64List candidate) {
    final n = candidate.length;
    for (final q in basis) {
      double proj = 0.0;
      for (int i = 0; i < n; i++) {
        proj += candidate[i] * q[i];
      }
      for (int i = 0; i < n; i++) {
        candidate[i] -= proj * q[i];
      }
    }

    double normSq = 0.0;
    for (int i = 0; i < n; i++) {
      normSq += candidate[i] * candidate[i];
    }
    if (normSq > 1e-12) {
      final invNorm = 1.0 / math.sqrt(normSq);
      for (int i = 0; i < n; i++) {
        candidate[i] *= invNorm;
      }
      basis.add(candidate);
    }
  }
}

class _ClickDetectionResult {
  final double sigmaDiff;
  final List<int> indices;

  const _ClickDetectionResult({
    required this.sigmaDiff,
    required this.indices,
  });
}
