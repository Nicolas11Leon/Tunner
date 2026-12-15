part of 'mcleod_pitch_method.dart';

class _McleodNsdf {
  static Float64List _computeNsdfWithAutoCorrelateBridge(
    Float64List samples,
    int clampedMaxLag,
    Float64List nsdf,
    INativeDspBridge? bridge,
    McleodScratch? scratch,
  ) {
    final n = samples.length;
    nsdf[0] = 1.0;

    final energyPrefix = scratch != null
        ? scratch.energyPrefix
        : Float64List(n + 1);
    for (int i = 0; i < n; i++) {
      final s = samples[i];
      energyPrefix[i + 1] = energyPrefix[i] + (s * s);
    }
    final totalEnergy = energyPrefix[n];

    Float32List? ffiCorrelations;
    if (bridge != null && bridge.isNativeAvailable) {
      final in32 = scratch != null
          ? Float32List.sublistView(scratch.ffiInput, 0, n)
          : Float32List(n);
      for (int i = 0; i < n; i++) {
        in32[i] = samples[i];
      }
      ffiCorrelations = scratch != null
          ? Float32List.sublistView(scratch.ffiOutput, 0, clampedMaxLag + 1)
          : Float32List(clampedMaxLag + 1);
      bridge.autoCorrelate(in32, ffiCorrelations);
    }

    for (int tau = 1; tau <= clampedMaxLag; tau++) {
      double crossCorrelation = 0.0;
      if (ffiCorrelations != null) {
        crossCorrelation = ffiCorrelations[tau];
      } else {
        final limit = n - tau;
        int j = 0;
        for (; j + 3 < limit; j += 4) {
          crossCorrelation +=
              samples[j] * samples[j + tau] +
              samples[j + 1] * samples[j + 1 + tau] +
              samples[j + 2] * samples[j + 2 + tau] +
              samples[j + 3] * samples[j + 3 + tau];
        }
        for (; j < limit; j++) {
          crossCorrelation += samples[j] * samples[j + tau];
        }
      }

      final energySum = energyPrefix[n - tau] + totalEnergy - energyPrefix[tau];
      if (energySum > 1e-12) {
        final val = (2.0 * crossCorrelation) / energySum;
        nsdf[tau] = val.clamp(-1.0, 1.0);
      } else {
        nsdf[tau] = 0.0;
      }
    }

    return nsdf;
  }

  static Float64List _computeNsdfFftPureDart(
    Float64List samples,
    int clampedMaxLag,
    Float64List nsdf,
    McleodScratch? scratch,
  ) {
    final n = samples.length;
    final m = McleodScratch._nextPow2AtLeast16(n + clampedMaxLag);
    final halfM = m >> 1;

    final energyPrefix = scratch != null
        ? scratch.energyPrefix
        : Float64List(n + 1);
    energyPrefix[0] = 0.0;
    for (int i = 0; i < n; i++) {
      final s = samples[i];
      energyPrefix[i + 1] = energyPrefix[i] + (s * s);
    }
    final totalEnergy = energyPrefix[n];

    final fftRe = scratch != null ? scratch.fftRe : Float64List(halfM);
    final fftIm = scratch != null ? scratch.fftIm : Float64List(halfM);
    final powerHalf = scratch != null
        ? scratch.fftPowerHalf
        : Float64List(halfM + 1);

    for (int idx = 0; idx < halfM; idx++) {
      final s0 = idx << 1;
      final s1 = s0 + 1;
      fftRe[idx] = s0 < n ? samples[s0] : 0.0;
      fftIm[idx] = s1 < n ? samples[s1] : 0.0;
    }

    _fftComplexInPlace(fftRe, fftIm, halfM, inverse: false);

    final dcSum = fftRe[0] + fftIm[0];
    final nyqDiff = fftRe[0] - fftIm[0];
    powerHalf[0] = dcSum * dcSum;
    powerHalf[halfM] = nyqDiff * nyqDiff;

    final thetaStep = (2.0 * math.pi) / m;
    final stepCos = math.cos(thetaStep);
    final stepSin = math.sin(thetaStep);
    double c = stepCos;
    double s = stepSin;

    final quarterM = halfM >> 1;
    for (int k = 1; k <= quarterM; k++) {
      final kp = halfM - k;
      final ar = fftRe[k];
      final ai = fftIm[k];
      final br = fftRe[kp];
      final bi = -fftIm[kp];

      final er = 0.5 * (ar + br);
      final ei = 0.5 * (ai + bi);
      final or_ = 0.5 * (ai - bi);
      final oi = -0.5 * (ar - br);

      final wOr = (c * or_) + (s * oi);
      final wOi = (c * oi) - (s * or_);

      final xkRe = er + wOr;
      final xkIm = ei + wOi;
      powerHalf[k] = (xkRe * xkRe) + (xkIm * xkIm);

      if (kp != k) {
        final xkpRe = er - wOr;
        final xkpIm = ei - wOi;
        powerHalf[kp] = (xkpRe * xkpRe) + (xkpIm * xkpIm);
      }

      final nextC = (c * stepCos) - (s * stepSin);
      s = (c * stepSin) + (s * stepCos);
      c = nextC;
    }

    fftRe[0] = 0.5 * (powerHalf[0] + powerHalf[halfM]);
    fftIm[0] = 0.5 * (powerHalf[0] - powerHalf[halfM]);

    c = stepCos;
    s = stepSin;
    for (int k = 1; k <= quarterM; k++) {
      final kp = halfM - k;
      final pk = powerHalf[k];
      final pkp = powerHalf[kp];
      final a = 0.5 * (pk + pkp);
      final d = 0.5 * (pk - pkp);
      final bc = d * c;
      final bs = d * s;

      fftRe[k] = a - bs;
      fftIm[k] = bc;
      if (kp != k) {
        fftRe[kp] = a + bs;
        fftIm[kp] = bc;
      }

      final nextC = (c * stepCos) - (s * stepSin);
      s = (c * stepSin) + (s * stepCos);
      c = nextC;
    }

    _fftComplexInPlace(fftRe, fftIm, halfM, inverse: true);

    nsdf[0] = 1.0;
    final invK = 1.0 / halfM;
    for (int tau = 1; tau <= clampedMaxLag; tau++) {
      final pairIdx = tau >> 1;
      final rawCorr = (tau & 1) == 0 ? fftRe[pairIdx] : fftIm[pairIdx];
      final crossCorrelation = rawCorr * invK;
      final energySum = energyPrefix[n - tau] + totalEnergy - energyPrefix[tau];
      if (energySum > 1e-12) {
        final val = (2.0 * crossCorrelation) / energySum;
        nsdf[tau] = val.clamp(-1.0, 1.0);
      } else {
        nsdf[tau] = 0.0;
      }
    }

    return nsdf;
  }

  static void _fftComplexInPlace(
    Float64List re,
    Float64List im,
    int n, {
    required bool inverse,
  }) {
    int j = 0;
    for (int i = 1; i < n; i++) {
      int bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        final ti = im[i];
        re[i] = re[j];
        im[i] = im[j];
        re[j] = tr;
        im[j] = ti;
      }
    }

    final dir = inverse ? 1.0 : -1.0;
    for (int len = 2; len <= n; len <<= 1) {
      final half = len >> 1;
      final angle = dir * ((2.0 * math.pi) / len);
      final wStepRe = math.cos(angle);
      final wStepIm = math.sin(angle);

      for (int start = 0; start < n; start += len) {
        double wRe = 1.0;
        double wIm = 0.0;
        for (int k = 0; k < half; k++) {
          final evenIdx = start + k;
          final oddIdx = evenIdx + half;
          final oddRe = re[oddIdx];
          final oddIm = im[oddIdx];
          final prodRe = (wRe * oddRe) - (wIm * oddIm);
          final prodIm = (wRe * oddIm) + (wIm * oddRe);

          final evenRe = re[evenIdx];
          final evenIm = im[evenIdx];
          re[evenIdx] = evenRe + prodRe;
          im[evenIdx] = evenIm + prodIm;
          re[oddIdx] = evenRe - prodRe;
          im[oddIdx] = evenIm - prodIm;

          final nextWRe = (wRe * wStepRe) - (wIm * wStepIm);
          wIm = (wRe * wStepIm) + (wIm * wStepRe);
          wRe = nextWRe;
        }
      }
    }
  }
}
