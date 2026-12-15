import 'dart:math' as math;
import 'dart:typed_data';
import '../audio/domain/ffi/i_native_dsp_bridge.dart';

part 'mcleod_nsdf.dart';
part 'mcleod_spectral_refinement.dart';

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
      return _McleodNsdf._computeNsdfWithAutoCorrelateBridge(
        samples,
        clampedMaxLag,
        nsdf,
        bridge,
        scratch,
      );
    }

    return _McleodNsdf._computeNsdfFftPureDart(
      samples,
      clampedMaxLag,
      nsdf,
      scratch,
    );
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

    return _McleodNsdf._computeNsdfWithAutoCorrelateBridge(
      samples,
      clampedMaxLag,
      nsdf,
      (bridge != null && bridge.isNativeAvailable) ? bridge : null,
      scratch,
    );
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

    if (pitchHz <= _PitchSpectralRefinement._spectralRefinementMinHz &&
        samples.length >= _PitchSpectralRefinement._noisyRefinementMinSamples &&
        clarity >= _PitchSpectralRefinement._noisyRefinementMinClarity &&
        clarity < _PitchSpectralRefinement._noisyRefinementMaxClarity) {
      pitchHz = _PitchSpectralRefinement._refineNoisyTonalPeak(
        samples,
        sampleRate,
        pitchHz,
      );
    } else if (pitchHz > _PitchSpectralRefinement._spectralRefinementMinHz) {
      pitchHz = _PitchSpectralRefinement._refineHighFrequencySpectralPeak(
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

  /// Conveniencia: analiza directamente un buffer binario PCM de 16 bits.
  PitchDetectionResult estimatePitchFromPcm16(
    Uint8List pcmBytes, {
    int sampleRate = 44100,
  }) {
    final floatSamples = convertPcm16BytesToFloats(pcmBytes);
    return estimatePitch(floatSamples, sampleRate: sampleRate);
  }
}
