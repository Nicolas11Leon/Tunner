part of 'mcleod_pitch_method.dart';

class _PitchSpectralRefinement {
  /// Frecuencia umbral (Hz) a partir de la cual se activa el refinamiento
  /// espectral local con ventana de Hann (criterio `DSP-02`, > 2 kHz).
  static const double _spectralRefinementMinHz = 2000.0;

  /// En señales tonales con ruido leve, el sesgo de la interpolación NSDF
  /// puede superar un cent. Para N >= 4096 se contrasta el máximo con tres
  /// muestras espectrales separadas por fs/(4N). La banda de claridad
  /// [0.995, 0.9999) limita el coste a tonos con evidencia fuerte y ruido
  /// medible; el corpus de -30 dB presenta claridad cercana a 0.999.
  static const int _noisyRefinementMinSamples = 4096;
  static const double _noisyRefinementMinClarity = 0.995;
  static const double _noisyRefinementMaxClarity = 0.9999;

  /// Interpola el máximo parabólico de log E(f) con paso fs/(4N).
  /// Para una parábola, el desplazamiento en unidades de paso es
  /// (log E_izq - log E_der) / (2 (log E_izq - 2 log E_centro + log E_der)).
  static double _refineNoisyTonalPeak(
    Float64List samples,
    int rate,
    double hz,
  ) {
    var centerHz = hz;
    var step = rate / samples.length / 4.0;
    double logEnergy(double f) =>
        math.log(math.max(_weightedToneEnergy(samples, rate, f), 1e-30));
    for (var round = 0; round < 2; round++) {
      if (centerHz <= step || centerHz + step >= rate * 0.49) break;
      final left = logEnergy(centerHz - step);
      final center = logEnergy(centerHz);
      final right = logEnergy(centerHz + step);
      final denominator = left - 2.0 * center + right;
      if (denominator >= 0 || !denominator.isFinite) break;
      final delta = (0.5 * (left - right) / denominator).clamp(-1.0, 1.0);
      centerHz += delta * step;
      if (centerHz >= 100) break;
      step /= 4;
    }
    return centerHz;
  }

  /// Energía de una senoide y DC mediante mínimos cuadrados ponderados
  /// por Hann. Centrar las bases elimina DC antes de resolver Gram 2x2.
  static double _weightedToneEnergy(Float64List x, int rate, double hz) {
    final theta = 2 * math.pi * hz / rate;
    final ct = math.cos(theta), st = math.sin(theta);
    final phi = 2 * math.pi / (x.length - 1);
    final cp = math.cos(phi), sp = math.sin(phi);
    double c = 1, s = 0, wc = 1, ws = 0;
    double wSum = 0, xSum = 0, cSum = 0, sSum = 0;
    double cc = 0, ss = 0, cs = 0, xc = 0, xs = 0;
    for (final value in x) {
      final w = 0.5 * (1 - wc);
      wSum += w;
      xSum += w * value;
      cSum += w * c;
      sSum += w * s;
      cc += w * c * c;
      ss += w * s * s;
      cs += w * c * s;
      xc += w * value * c;
      xs += w * value * s;
      final nc = c * ct - s * st;
      s = s * ct + c * st;
      c = nc;
      final nwc = wc * cp - ws * sp;
      ws = ws * cp + wc * sp;
      wc = nwc;
    }
    cc -= cSum * cSum / wSum;
    ss -= sSum * sSum / wSum;
    cs -= cSum * sSum / wSum;
    xc -= xSum * cSum / wSum;
    xs -= xSum * sSum / wSum;
    final det = cc * ss - cs * cs;
    if (det <= 1e-18) return 0;
    return math.max(
      0.0,
      (ss * xc * xc - 2 * cs * xc * xs + cc * xs * xs) / det,
    );
  }

  /// Semiancho de busqueda espectral alrededor de la estimacion MPM en cents.
  /// Con $\pm 25\text{ cents}$ cubre la deriva de interpolacion Lanczos cerca
  /// de Nyquist sin abandonar el lobulo fundamental.
  static const double _spectralSearchHalfWidthCents = 25.0;

  /// Evalua la energia espectral con ventana de Hann en una frecuencia [freqHz]
  /// usando el algoritmo de Goertzel y recurrencia de Chebyshev (sin reservas).
  static double _hannDtftMagnitudeSq(
    Float64List samples,
    int sampleRate,
    double freqHz,
  ) {
    final n = samples.length;
    if (n < 4 || freqHz <= 0.0 || freqHz >= sampleRate * 0.495) {
      return 0.0;
    }

    final phi = (2.0 * math.pi) / (n - 1);
    final twoCosPhi = 2.0 * math.cos(phi);
    double cosPrev = 1.0;
    double cosCurr = math.cos(phi);

    final omega = (2.0 * math.pi * freqHz) / sampleRate;
    final coeff = 2.0 * math.cos(omega);

    double s1 = 0.0;
    double s2 = 0.0;

    // n = 0 -> w[0] = 0.0, s0 = 0.0
    // n = 1 -> w[1] = 0.5 * (1 - cos(phi))
    final w1 = 0.5 * (1.0 - cosCurr);
    s1 = w1 * samples[1];

    for (int i = 2; i < n; i++) {
      final cosNext = (twoCosPhi * cosCurr) - cosPrev;
      cosPrev = cosCurr;
      cosCurr = cosNext;
      final w = 0.5 * (1.0 - cosCurr);
      final s0 = (w * samples[i]) + (coeff * s1) - s2;
      s2 = s1;
      s1 = s0;
    }

    final magSq = (s1 * s1) + (s2 * s2) - (coeff * s1 * s2);
    return magSq > 0.0 ? magSq : 0.0;
  }

  /// Refina en el dominio espectral (ventana de Hann) una estimacion MPM > 2 kHz.
  ///
  /// Por encima de 2 kHz, el retardo $\tau$ es pequeno ($\le 24$ muestras a
  /// 48 kHz) y cada muestra equivale a $> 70\text{ cents}$, mientras que la
  /// distancia al segundo armonico supera $2000\text{ Hz}$ (> 85 bins),
  /// eliminando el sesgo fino de interpolacion temporal cerca de Nyquist.
  static double _refineHighFrequencySpectralPeak({
    required Float64List samples,
    required int sampleRate,
    required double coarseHz,
    required double minPitchHz,
    required double maxPitchHz,
  }) {
    final nyquistGuardHz = sampleRate * 0.49;
    if (coarseHz >= nyquistGuardHz) return coarseHz;

    const int gridPoints = 11; // -25 .. +25 cents en pasos de 5 cents
    const double stepCents =
        (_spectralSearchHalfWidthCents * 2.0) / (gridPoints - 1);

    double bestHz = coarseHz;
    double bestEnergy = -1.0;
    int bestIdx = -1;
    double firstEnergy = 0.0;
    double lastEnergy = 0.0;

    for (int i = 0; i < gridPoints; i++) {
      final offsetCents = -_spectralSearchHalfWidthCents + (i * stepCents);
      final candidateHz =
          coarseHz * math.pow(2.0, offsetCents / 1200.0).toDouble();
      final energy = _hannDtftMagnitudeSq(samples, sampleRate, candidateHz);
      if (i == 0) firstEnergy = energy;
      if (i == gridPoints - 1) lastEnergy = energy;
      if (energy > bestEnergy) {
        bestEnergy = energy;
        bestHz = candidateHz;
        bestIdx = i;
      }
    }

    final edgeEnergy = math.max(firstEnergy, lastEnergy);
    if (bestIdx <= 0 ||
        bestIdx >= gridPoints - 1 ||
        bestEnergy <= edgeEnergy * 1.05) {
      return coarseHz;
    }

    // Tres rondas de zoom parabolico alrededor del maximo espectral local.
    double stepHz =
        bestHz * (math.pow(2.0, stepCents / 1200.0).toDouble() - 1.0);
    double centerHz = bestHz;
    double centerEnergy = bestEnergy;

    for (int round = 0; round < 3; round++) {
      final leftHz = centerHz - stepHz;
      final rightHz = centerHz + stepHz;
      if (leftHz <= 0.0 || rightHz >= nyquistGuardHz) break;

      final leftEnergy = _hannDtftMagnitudeSq(samples, sampleRate, leftHz);
      final rightEnergy = _hannDtftMagnitudeSq(samples, sampleRate, rightHz);
      final denom = leftEnergy - (2.0 * centerEnergy) + rightEnergy;
      if (denom >= -1e-18) break;

      final deltaRatio = (0.5 * (leftEnergy - rightEnergy) / denom).clamp(
        -0.5,
        0.5,
      );
      final nextCenterHz = centerHz + (deltaRatio * stepHz);
      final nextCenterEnergy = _hannDtftMagnitudeSq(
        samples,
        sampleRate,
        nextCenterHz,
      );
      if (nextCenterEnergy >= centerEnergy) {
        centerHz = nextCenterHz;
        centerEnergy = nextCenterEnergy;
      }
      stepHz *= 0.25;
    }

    final centsShift =
        1200.0 * (math.log(centerHz / coarseHz) / math.ln2).abs();
    if (centsShift > _spectralSearchHalfWidthCents ||
        centerHz < minPitchHz ||
        centerHz > maxPitchHz) {
      return coarseHz;
    }

    return centerHz;
  }
}
