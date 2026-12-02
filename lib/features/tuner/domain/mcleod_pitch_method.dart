import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/ffi/i_native_dsp_bridge.dart';

/// Resultado inmutable del análisis acústico de tono mediante McLeod Pitch Method (MPM).
class PitchDetectionResult {
  /// Indica si se detectó una altura tonal válida con claridad suficiente.
  final bool pitched;

  /// Frecuencia fundamental estimada en Hertz (Hz). 0.0 si no hay tono.
  final double pitchHz;

  /// Métrica de claridad y periodicidad del tono en el rango [0.0, 1.0].
  /// Derivada de la altura del pico de la función de correlación normalizada (NSDF).
  final double clarity;

  /// Valor cuadrático medio (RMS) de la amplitud de la señal en el rango [0.0, 1.0].
  final double rms;

  const PitchDetectionResult({
    required this.pitched,
    required this.pitchHz,
    required this.clarity,
    required this.rms,
  });

  const PitchDetectionResult.unpitched({this.rms = 0.0})
    : pitched = false,
      pitchHz = 0.0,
      clarity = 0.0;

  Map<String, dynamic> toJson() => {
    'pitched': pitched,
    'pitchHz': pitchHz,
    'clarity': clarity,
    'rms': rms,
  };

  factory PitchDetectionResult.fromJson(Map<String, dynamic> json) =>
      PitchDetectionResult(
        pitched: json['pitched'] as bool? ?? false,
        pitchHz: (json['pitchHz'] as num?)?.toDouble() ?? 0.0,
        clarity: (json['clarity'] as num?)?.toDouble() ?? 0.0,
        rms: (json['rms'] as num?)?.toDouble() ?? 0.0,
      );

  @override
  String toString() {
    return 'PitchDetectionResult(pitched: $pitched, pitchHz: ${pitchHz.toStringAsFixed(2)}, clarity: ${clarity.toStringAsFixed(3)}, rms: ${rms.toStringAsFixed(4)})';
  }
}

/// Buffers de trabajo preasignados y reutilizables para [McleodPitchMethod].
///
/// Evita reservar arreglos de tamano $O(N)$ en cada estimacion (a razon de una
/// estimacion cada hop de $N/4$ muestras, es decir ~43 por segundo):
///
/// - `energyPrefix`: longitud $N + 1$ (sumas de prefijo $E[0..N]$).
/// - `nsdf`: longitud $N$ (el retardo maximo es $\tau_{\max} \le N - 2$, es
///   decir $N - 1$ valores).
/// - `ffiInput` / `ffiOutput`: longitud $N$ (espejo `Float32` para el puente
///   nativo).
/// - `peakLags` / `peakHeights` / `peakDeltas`: longitud $\lfloor N/2 \rfloor + 2$.
///   Un lobulo positivo exige al menos una muestra $> 0$ y los lobulos se
///   separan por al menos una muestra $\le 0$, luego en $N - 1$ valores caben
///   como maximo $\lceil (N-1)/2 \rceil$ lobulos.
///
/// Propiedad: una instancia pertenece a un unico hilo/Isolate y no debe
/// compartirse. La NSDF devuelta por [McleodPitchMethod.computeNsdf] con
/// scratch es una vista valida hasta la siguiente llamada.
class McleodScratch {
  static const int lanczosGridLength = 11;

  Float64List energyPrefix = Float64List(0);
  Float64List nsdf = Float64List(0);
  Float32List ffiInput = Float32List(0);
  Float32List ffiOutput = Float32List(0);
  Float64List fftRe = Float64List(0);
  Float64List fftIm = Float64List(0);
  Float64List fftPowerHalf = Float64List(0);
  Int32List peakLags = Int32List(0);
  Float64List peakHeights = Float64List(0);
  Float64List peakDeltas = Float64List(0);
  final Float64List lanczosGrid = Float64List(lanczosGridLength);

  int _capacity = 0;
  int _fftHalfCapacity = 0;

  /// Capacidad actual en muestras de ventana $N$.
  int get capacity => _capacity;

  /// Garantiza capacidad para ventanas de hasta [windowSamples] muestras.
  /// Solo reserva memoria cuando la ventana crece (no en regimen estacionario).
  void ensureCapacity(int windowSamples) {
    if (windowSamples > _capacity) {
      _capacity = windowSamples;
      energyPrefix = Float64List(windowSamples + 1);
      nsdf = Float64List(windowSamples);
      ffiInput = Float32List(windowSamples);
      ffiOutput = Float32List(windowSamples);
      final peakCapacity = (windowSamples >> 1) + 2;
      peakLags = Int32List(peakCapacity);
      peakHeights = Float64List(peakCapacity);
      peakDeltas = Float64List(peakCapacity);
    }

    final maxNeededFft = _nextPow2AtLeast16((windowSamples * 2) - 2) >> 1;
    if (maxNeededFft > _fftHalfCapacity) {
      _fftHalfCapacity = maxNeededFft;
      fftRe = Float64List(maxNeededFft);
      fftIm = Float64List(maxNeededFft);
      fftPowerHalf = Float64List(maxNeededFft + 1);
    }
  }

  static int _nextPow2AtLeast16(int minLen) {
    int size = 16;
    while (size < minLen) {
      size <<= 1;
    }
    return size;
  }
}

/// Implementación canónica y en Pure Dart del algoritmo McLeod Pitch Method (MPM)
/// para la estimación de alta fidelidad de la frecuencia fundamental en tiempo real.
///
/// Referencia:
/// Philip McLeod and Geoff Wyvill (2005). "A Smarter Way to Find Pitch".
/// ICMC Proceedings, International Computer Music Conference.
class McleodPitchMethod {
  /// Umbral dinámico relativo para el primer pico local (típicamente 0.85 a 0.93).
  /// Previene eficazmente los errores de salto de octava ("octave jumps").
  final double kThreshold;

  /// Umbral mínimo absoluto de claridad para considerar un pico como armónicamente válido.
  final double minClarity;

  /// Umbral de corte de potencia RMS para el Noise Gate (silencio acústico).
  final double silenceThreshold;

  /// Frecuencia mínima detectable en Hz (por defecto 25.0 Hz; cubre hasta
  /// $A_0 - 1\text{ semitono} = 27.5 \cdot 2^{-1/12} \approx 25.96\text{ Hz}$).
  final double minPitchHz;

  /// Frecuencia máxima detectable en Hz (por defecto 4500.0 Hz; cubre hasta
  /// $C_8 + 1\text{ semitono} = 4186.01 \cdot 2^{+1/12} \approx 4434.92\text{ Hz}$
  /// con margen de tolerancia en el extremo superior).
  final double maxPitchHz;

  /// Puente nativo opcional para aceleración FFI C99 de autocorrelación.
  final INativeDspBridge? bridge;

  const McleodPitchMethod({
    this.kThreshold = 0.90,
    this.minClarity = 0.40,
    this.silenceThreshold = 0.005, // Aprox. -46 dBFS
    this.minPitchHz = 25.0,
    this.maxPitchHz = 4500.0,
    this.bridge,
  });

  /// Convierte un buffer de bytes PCM de 16 bits little-endian a un arreglo
  /// de muestras normalizadas de punto flotante en el rango [-1.0, 1.0].
  static Float64List convertPcm16BytesToFloats(Uint8List bytes) {
    final sampleCount = bytes.length ~/ 2;
    final floats = Float64List(sampleCount);
    final byteData = ByteData.sublistView(bytes);

    for (int i = 0; i < sampleCount; i++) {
      final sampleInt16 = byteData.getInt16(i * 2, Endian.little);
      floats[i] = sampleInt16 / 32768.0;
    }
    return floats;
  }

  /// Variante sin reserva de memoria de [convertPcm16BytesToFloats]: escribe
  /// en [target] (que debe tener espacio para `bytes.length ~/ 2` muestras a
  /// partir de [targetOffset]) y devuelve el numero de muestras escritas.
  static int convertPcm16BytesToFloatsInto(
    Uint8List bytes,
    Float64List target, {
    int targetOffset = 0,
  }) {
    final sampleCount = bytes.length ~/ 2;
    final byteData = ByteData.sublistView(bytes);
    for (int i = 0; i < sampleCount; i++) {
      target[targetOffset + i] =
          byteData.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return sampleCount;
  }

  /// Calcula el valor eficaz acústico (Root Mean Square - RMS) de la señal.
  static double calculateRms(Float64List samples) {
    if (samples.isEmpty) return 0.0;
    double sumSquares = 0.0;
    for (int i = 0; i < samples.length; i++) {
      final s = samples[i];
      sumSquares += s * s;
    }
    return math.sqrt(sumSquares / samples.length);
  }

  /// Calcula la Función de Diferencia Cuadrada Normalizada (NSDF) r'(tau)
  /// para el rango de retardos tau = [0, maxLag] en $O(N \log N)$ mediante el
  /// teorema de Wiener-Khinchin.
  ///
  /// 1. Si [bridge] esta disponible y soporta `computeNsdf` nativo (`libtunner_dsp`),
  ///    delega la FFT real y normalizacion a C99 en doble precision.
  /// 2. En caso contrario (fallback Pure Dart), ejecuta el algoritmo equivalente
  ///    Wiener-Khinchin por FFT real empaquetada usando los buffers de [scratch].
  static Float64List computeNsdf(
    Float64List samples,
    int maxLag, {
    INativeDspBridge? bridge,
    McleodScratch? scratch,
  }) {
    final n = samples.length;
    final clampedMaxLag = math.min(maxLag, n - 2);
    if (clampedMaxLag <= 0) return Float64List(0);

    // Con [scratch] la NSDF es una vista del buffer preasignado (sin reserva
    // O(N)); sin el, se asigna como en la API original.
    scratch?.ensureCapacity(n);
    final nsdf = scratch != null
        ? Float64List.sublistView(scratch.nsdf, 0, clampedMaxLag + 1)
        : Float64List(clampedMaxLag + 1);

    if (bridge != null && bridge.isNativeAvailable) {
      if (bridge.computeNsdf(samples, nsdf, clampedMaxLag)) {
        return nsdf;
      }
      // Compatibilidad con puentes de prueba que solo implementan autoCorrelate.
      return _computeNsdfWithAutoCorrelateBridge(
        samples,
        clampedMaxLag,
        nsdf,
        bridge,
        scratch,
      );
    }

    return _computeNsdfFftPureDart(samples, clampedMaxLag, nsdf, scratch);
  }

  /// Evaluacion directa $O(N \cdot L)$ de referencia (conservada para
  /// comparativas de rendimiento en spikes y compatibilidad con `autoCorrelate`).
  static Float64List computeNsdfDirect(
    Float64List samples,
    int maxLag, {
    INativeDspBridge? bridge,
    McleodScratch? scratch,
  }) {
    final n = samples.length;
    final clampedMaxLag = math.min(maxLag, n - 2);
    if (clampedMaxLag <= 0) return Float64List(0);

    scratch?.ensureCapacity(n);
    final nsdf = scratch != null
        ? Float64List.sublistView(scratch.nsdf, 0, clampedMaxLag + 1)
        : Float64List(clampedMaxLag + 1);

    return _computeNsdfWithAutoCorrelateBridge(
      samples,
      clampedMaxLag,
      nsdf,
      (bridge != null && bridge.isNativeAvailable) ? bridge : null,
      scratch,
    );
  }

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

  /// Semiancho del núcleo ventana Lanczos ($a = 8$) para reconstrucción de banda
  /// limitada de la NSDF alrededor de picos estrechos de alta frecuencia.
  static const int _lanczosRadius = 8;

  /// Paso de submuestreo ($\Delta\tau = 1/8$ de muestra) para localizar la vecindad
  /// del máximo continuo antes del ajuste parabólico final.
  static const double _lanczosSubStep = 0.125;

  /// Radio en pasos de [_lanczosSubStep] explorado alrededor del máximo entero ($4 \times 0.125 = \pm 0.5$ muestras).
  static const int _lanczosHalfSearchSteps = 4;

  /// Número de desplazamientos discretos precomputados $k \in [-5, +5]$ ($11$ filas).
  static const int _lanczosOffsetCount = 11;

  /// Número de taps del núcleo Lanczos por desplazamiento: $2a + 1 = 17$.
  static const int _lanczosTapCount = (_lanczosRadius * 2) + 1;

  /// Umbral de razón de curvatura discreta $\frac{2\beta - \alpha - \gamma}{\beta} \ge 0.12$
  /// (derivado de la serie de Taylor de un pico armónico: cuando $\sigma_\omega^2 \ge 0.12$,
  /// el error de 4.º orden de una parábola de 3 puntos sobre $[-1, 0, +1]$ atenúa
  /// la altura estimada $y_{\text{peak}}$ en $> 1\%$ respecto al máximo continuo real).
  static const double _narrowPeakCurvatureThreshold = 0.12;

  /// Tabla estática precomputada de pesos Lanczos-$a$ ($a = 8$) para los
  /// desplazamientos $k \cdot 0.125$ con $k \in [-5, +5]$ y taps $d \in [-8, +8]$.
  static final Float64List _lanczosKernelTable = _buildLanczosKernelTable();

  static Float64List _buildLanczosKernelTable() {
    final table = Float64List(_lanczosOffsetCount * _lanczosTapCount);
    for (int kIdx = 0; kIdx < _lanczosOffsetCount; kIdx++) {
      final k = kIdx - (_lanczosHalfSearchSteps + 1); // -5 .. +5
      final offset = k * _lanczosSubStep;
      final rowBase = kIdx * _lanczosTapCount;
      for (int dIdx = 0; dIdx < _lanczosTapCount; dIdx++) {
        final d = dIdx - _lanczosRadius; // -8 .. +8
        final x = offset - d;
        if (x.abs() < 1e-12) {
          table[rowBase + dIdx] = 1.0;
        } else if (x.abs() < _lanczosRadius) {
          final piX = math.pi * x;
          final piXOverA = piX / _lanczosRadius;
          table[rowBase + dIdx] =
              (math.sin(piX) / piX) * (math.sin(piXOverA) / piXOverA);
        }
      }
    }
    return table;
  }

  static double _evaluateLanczosAtOffsetIndex(
    Float64List nsdf,
    int lag,
    int kIdx,
  ) {
    final rowBase = kIdx * _lanczosTapCount;
    double sum = 0.0;
    for (int dIdx = 0; dIdx < _lanczosTapCount; dIdx++) {
      final sampleIdx = lag + dIdx - _lanczosRadius;
      if (sampleIdx >= 0 && sampleIdx < nsdf.length) {
        sum += nsdf[sampleIdx] * _lanczosKernelTable[rowBase + dIdx];
      }
    }
    return sum;
  }

  /// Ajusta una parábola $P(x) = a x^2 + b x + c$ a tres muestras equiespaciadas
  /// con espaciado [step] alrededor del máximo central $\beta$:
  /// - $\delta = \text{step} \cdot \frac{\alpha - \gamma}{2(\alpha - 2\beta + \gamma)}$
  /// - $y_{\text{peak}} = \beta - \frac{(\alpha - \gamma)^2}{8(\alpha - 2\beta + \gamma)}$,
  ///   acotado a $[0.0, 1.0]$.
  ///
  /// Referencia: McLeod & Wyvill (2005), "A Smarter Way to Find Pitch", ICMC.
  static ({double delta, double height}) _parabolicVertex(
    double alpha,
    double beta,
    double gamma, {
    double step = 1.0,
  }) {
    final curvature = alpha - 2.0 * beta + gamma;
    if (curvature.abs() <= 1e-12) {
      return (delta: 0.0, height: beta.clamp(0.0, 1.0));
    }
    final diff = alpha - gamma;
    final delta = step * (diff / (2.0 * curvature));
    final height = (beta - (diff * diff) / (8.0 * curvature)).clamp(0.0, 1.0);
    return (delta: delta, height: height);
  }

  /// Interpola parabólicamente un máximo local discreto de la NSDF en [lag].
  ///
  /// 1. Para picos anchos ($\frac{2\beta - \alpha - \gamma}{\beta} < 0.12$), aplica
  ///    directamente la fórmula parabólica canónica de 3 puntos sobre $(\alpha, \beta, \gamma)$.
  /// 2. Para picos estrechos de alta frecuencia ($A_7\text{--}C_8$ con armónicos a
  ///    $44.1/48\text{ kHz}$), donde el lóbulo principal tiene semiancho menor a 2 muestras
  ///    y la parábola entera subestima $y_{\text{peak}}$ por debajo de $k \cdot \text{highestPeak}$,
  ///    reconstruye primero la NSDF continua de banda limitada mediante núcleo Lanczos ($a = 8$)
  ///    a resolución $\Delta\tau = 0.125$ muestras y aplica el mismo vértice parabólico
  ///    sobre la terna más alta, eliminando los saltos sistemáticos de octava descendente.
  static ({double delta, double height}) _interpolateParabolicPeak(
    Float64List nsdf,
    int lag,
    Float64List lanczosGridScratch,
  ) {
    final alpha = nsdf[lag - 1];
    final beta = nsdf[lag];
    final gamma = nsdf[lag + 1];

    final curvature = alpha - 2.0 * beta + gamma;
    if (curvature.abs() <= 1e-12) {
      return (delta: 0.0, height: beta.clamp(0.0, 1.0));
    }

    final curvatureRatio = -curvature / beta;
    if (curvatureRatio < _narrowPeakCurvatureThreshold) {
      return _parabolicVertex(alpha, beta, gamma);
    }

    // Muestreo en rejilla sub-muestra [-0.5, +0.5] con paso 0.125 (índices kIdx = 1..9)
    // donde kIdx = 5 corresponde al desplazamiento 0 (nsdf[lag]).
    const int centerKIdx = _lanczosHalfSearchSteps + 1; // 5
    const int minGridKIdx = 1; // -0.500
    const int maxGridKIdx = centerKIdx + _lanczosHalfSearchSteps; // 9 (+0.500)

    lanczosGridScratch[centerKIdx] = beta;
    int bestKIdx = centerKIdx;
    double bestValue = beta;

    for (int kIdx = minGridKIdx; kIdx <= maxGridKIdx; kIdx++) {
      final value = kIdx == centerKIdx
          ? beta
          : _evaluateLanczosAtOffsetIndex(nsdf, lag, kIdx);
      lanczosGridScratch[kIdx] = value;
      if (value > bestValue) {
        bestValue = value;
        bestKIdx = kIdx;
      }
    }

    if (bestKIdx == minGridKIdx) {
      lanczosGridScratch[0] = _evaluateLanczosAtOffsetIndex(nsdf, lag, 0);
    } else if (bestKIdx == maxGridKIdx) {
      lanczosGridScratch[maxGridKIdx + 1] = _evaluateLanczosAtOffsetIndex(
        nsdf,
        lag,
        maxGridKIdx + 1,
      );
    }

    final vertex = _parabolicVertex(
      lanczosGridScratch[bestKIdx - 1],
      lanczosGridScratch[bestKIdx],
      lanczosGridScratch[bestKIdx + 1],
      step: _lanczosSubStep,
    );
    final centerOffset = (bestKIdx - centerKIdx) * _lanczosSubStep;
    return (delta: centerOffset + vertex.delta, height: vertex.height);
  }

  /// Estima la frecuencia fundamental de un buffer de audio en punto flotante.
  ///
  /// [sampleRate] es la frecuencia de muestreo efectiva de [samples]; el retardo
  /// $\tau$ (muestras) se convierte a Hz como $f = f_s / \tau$. Si se aporta
  /// [scratch] la estimacion no reserva arreglos de tamano $O(N)$.
  PitchDetectionResult estimatePitch(
    Float64List samples, {
    int sampleRate = 44100,
    McleodScratch? scratch,
  }) {
    if (samples.length < 64) {
      return const PitchDetectionResult.unpitched();
    }

    final rms = calculateRms(samples);
    if (rms < silenceThreshold) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    // El retardo máximo se determina por la frecuencia mínima que se desea detectar
    final maxLagForMinPitch = (sampleRate / minPitchHz).ceil();
    // El retardo mínimo se determina por la frecuencia máxima detectable
    final minLagForMaxPitch = math.max(1, (sampleRate / maxPitchHz).floor());

    final maxLag = math.min(maxLagForMinPitch, samples.length - 2);
    if (maxLag <= minLagForMaxPitch) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    final nsdf = computeNsdf(samples, maxLag, bridge: bridge, scratch: scratch);
    if (nsdf.isEmpty) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    // Recolección de keyMaxima en lóbulos positivos posteriores al primer cruce por cero
    final work = scratch ?? (McleodScratch()..ensureCapacity(samples.length));
    final peakLags = work.peakLags;
    final peakHeights = work.peakHeights;
    final peakDeltas = work.peakDeltas;
    final lanczosGridScratch = work.lanczosGrid;
    int peakCount = 0;

    void tryCollectKeyMaximum(int lag) {
      if (lag > 0 &&
          lag < nsdf.length - 1 &&
          nsdf[lag] >= nsdf[lag - 1] &&
          nsdf[lag] >= nsdf[lag + 1]) {
        final interpolated = _interpolateParabolicPeak(
          nsdf,
          lag,
          lanczosGridScratch,
        );
        peakLags[peakCount] = lag;
        peakHeights[peakCount] = interpolated.height;
        peakDeltas[peakCount] = interpolated.delta;
        peakCount++;
      }
    }

    bool inPositiveLobe = false;
    int currentPeakIdx = -1;
    double currentPeakVal = -1.0;
    bool hasPassedZeroCrossing = false;

    // Verificar si ya cruzó por cero antes de minLagForMaxPitch
    for (int tau = 1; tau < minLagForMaxPitch; tau++) {
      if (nsdf[tau] <= 0.0) {
        hasPassedZeroCrossing = true;
        break;
      }
    }

    for (int tau = minLagForMaxPitch; tau < nsdf.length - 1; tau++) {
      final val = nsdf[tau];

      if (val <= 0.0) {
        hasPassedZeroCrossing = true;
        if (inPositiveLobe) {
          tryCollectKeyMaximum(currentPeakIdx);
          inPositiveLobe = false;
          currentPeakIdx = -1;
          currentPeakVal = -1.0;
        }
      } else {
        if (hasPassedZeroCrossing) {
          if (!inPositiveLobe) {
            inPositiveLobe = true;
            currentPeakIdx = tau;
            currentPeakVal = val;
          } else if (val > currentPeakVal) {
            currentPeakIdx = tau;
            currentPeakVal = val;
          }
        }
      }
    }

    // Si terminó dentro de un lóbulo positivo
    if (inPositiveLobe) {
      tryCollectKeyMaximum(currentPeakIdx);
    }

    if (peakCount == 0) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    // Calcular highestPeak sobre las alturas parabólicamente interpoladas y_peak
    double highestPeak = 0.0;
    for (int i = 0; i < peakCount; i++) {
      if (peakHeights[i] > highestPeak) {
        highestPeak = peakHeights[i];
      }
    }

    if (highestPeak < minClarity) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    // Dynamic Peak Picking (McLeod & Wyvill 2005): seleccionar el PRIMER pico cuya
    // altura interpolada parabólicamente y_peak supere kThreshold * highestPeak.
    final cutoff = highestPeak * kThreshold;
    int selectedIndex = 0;
    for (int i = 0; i < peakCount; i++) {
      if (peakHeights[i] >= cutoff) {
        selectedIndex = i;
        break;
      }
    }

    final tauExact = peakLags[selectedIndex] + peakDeltas[selectedIndex];
    if (tauExact <= 0.0) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    var pitchHz = sampleRate / tauExact;
    final clarity = peakHeights[selectedIndex];

    if (pitchHz < minPitchHz || pitchHz > maxPitchHz) {
      return PitchDetectionResult.unpitched(rms: rms);
    }

    if (pitchHz > _spectralRefinementMinHz) {
      pitchHz = _refineHighFrequencySpectralPeak(
        samples: samples,
        sampleRate: sampleRate,
        coarseHz: pitchHz,
        minPitchHz: minPitchHz,
        maxPitchHz: maxPitchHz,
      );
    }

    return PitchDetectionResult(
      pitched: true,
      pitchHz: pitchHz,
      clarity: clarity,
      rms: rms,
    );
  }

  /// Frecuencia umbral (Hz) a partir de la cual se activa el refinamiento
  /// espectral local con ventana de Hann (criterio `DSP-02`, > 2 kHz).
  static const double _spectralRefinementMinHz = 2000.0;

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

  /// Conveniencia: analiza directamente un buffer binario PCM de 16 bits.
  PitchDetectionResult estimatePitchFromPcm16(
    Uint8List pcmBytes, {
    int sampleRate = 44100,
  }) {
    final floatSamples = convertPcm16BytesToFloats(pcmBytes);
    return estimatePitch(floatSamples, sampleRate: sampleRate);
  }
}
