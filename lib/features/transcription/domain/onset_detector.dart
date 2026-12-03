import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/radix2_fft_engine.dart';

/// Configuración matemática para la detección de onsets por flujo espectral
/// (*Spectral Flux*) y caída de energía (*Energy Drop + Re-Attack*).
class OnsetDetectionConfig {
  /// Tamaño de la FFT Radix-2 (potencia de 2 $\ge 64$).
  ///
  /// Derivación: a $44.1\text{ kHz}$, $N_{\text{fft}} = 1024$ equivale a $23.22\text{ ms}$
  /// con resolución espectral $\Delta f \approx 43.07\text{ Hz}$, ofreciendo un
  /// equilibrio óptimo entre localización temporal de transitorios y resolución espectral.
  final int fftSize;

  /// Salto entre ventanas de análisis consecutivas en muestras.
  ///
  /// Derivación: `hopSize = 512` (50% de solapamiento a `fftSize = 1024`) produce
  /// una resolución temporal de $\approx 11.61\text{ ms}$ a $44.1\text{ kHz}$.
  final int hopSize;

  /// Radio de la ventana deslizante centrada para el umbral adaptativo de flujo espectral.
  final int fluxWindowRadius;

  /// Multiplicador $\lambda$ sobre la desviación estándar local para el umbral adaptativo:
  /// $\theta[k] = \mu_{\text{local}}[k] + \lambda \cdot \sigma_{\text{local}}[k] + \delta_{\text{floor}}$.
  final double fluxSensitivity;

  /// Piso mínimo de flujo espectral ($\delta_{\text{floor}}$) para evitar disparos en silencio.
  final double minFluxThreshold;

  /// Relación de caída RMS respecto al pico local ($r_{\text{drop}} = 0.50 \approx -6\text{ dB}$)
  /// para identificar un valle de re-articulación.
  final double energyDropRatio;

  /// Relación de recuperación RMS respecto al mínimo del valle ($r_{\text{rise}} = 1.35$)
  /// para disparar el onset de re-ataque.
  final double energyRiseRatio;

  /// Decaimiento exponencial por frame del pico local de energía RMS.
  final double peakDecayFactor;

  /// Periodo refractario mínimo (ms) entre dos onsets consecutivos para evitar
  /// disparos múltiples sobre un mismo transitorio de ataque.
  final double minOnsetIntervalMs;

  /// Umbral de ruido de fondo (RMS) por debajo del cual la señal se considera silencio.
  final double silenceRms;

  const OnsetDetectionConfig({
    this.fftSize = 1024,
    this.hopSize = 512,
    this.fluxWindowRadius = 6,
    this.fluxSensitivity = 1.5,
    this.minFluxThreshold = 0.002,
    this.energyDropRatio = 0.50,
    this.energyRiseRatio = 1.35,
    this.peakDecayFactor = 0.96,
    this.minOnsetIntervalMs = 45.0,
    this.silenceRms = 0.005,
  });
}

/// Métricas acústicas por frame calculadas por [OnsetDetector].
class OnsetFrameMetrics {
  final int frameIndex;
  final int timeMs;
  final double rmsEnergy;
  final double spectralFlux;
  final bool isEnergyDropValley;
  final bool isOnset;

  const OnsetFrameMetrics({
    required this.frameIndex,
    required this.timeMs,
    required this.rmsEnergy,
    required this.spectralFlux,
    required this.isEnergyDropValley,
    required this.isOnset,
  });
}

/// Resultado agregado de la detección de onsets sobre un buffer de audio.
class OnsetDetectionResult {
  final int sampleRate;
  final int hopSize;
  final int fftSize;
  final List<OnsetFrameMetrics> frames;
  final List<int> onsetFrameIndices;
  final List<int> onsetTimesMs;

  const OnsetDetectionResult({
    required this.sampleRate,
    required this.hopSize,
    required this.fftSize,
    required this.frames,
    required this.onsetFrameIndices,
    required this.onsetTimesMs,
  });

  static const OnsetDetectionResult empty = OnsetDetectionResult(
    sampleRate: 44100,
    hopSize: 512,
    fftSize: 1024,
    frames: [],
    onsetFrameIndices: [],
    onsetTimesMs: [],
  );

  /// Indica si existe al menos un onset detectado en el intervalo `[startMs, endMs]`.
  bool hasOnsetInRange(int startMs, int endMs) {
    for (final t in onsetTimesMs) {
      if (t >= startMs && t <= endMs) return true;
      if (t > endMs) break;
    }
    return false;
  }
}

/// Detector de onsets en Pure Dart que combina:
/// 1. **Spectral Flux rectificado de media onda** sobre magnitudes FFT Hann-windowed.
/// 2. **Caída de energía RMS + re-ataque** para capturar re-articulaciones suaves
///    de notas repetidas sin silencio absoluto intermedio.
class OnsetDetector {
  final OnsetDetectionConfig config;

  const OnsetDetector({this.config = const OnsetDetectionConfig()});

  /// Analiza muestras monofónicas normalizadas `[-1.0, 1.0]` y retorna los onsets detectados.
  OnsetDetectionResult detectFromSamples(
    Float64List samples, {
    required int sampleRate,
    int? hopSize,
  }) {
    final int safeSr = sampleRate > 0 ? sampleRate : 44100;
    final int effectiveHop = math.max(64, hopSize ?? config.hopSize);
    final int fftSize = config.fftSize;

    if (samples.length < 64) {
      return OnsetDetectionResult(
        sampleRate: safeSr,
        hopSize: effectiveHop,
        fftSize: fftSize,
        frames: const [],
        onsetFrameIndices: const [],
        onsetTimesMs: const [],
      );
    }

    final int frameCount = samples.length <= fftSize
        ? 1
        : ((samples.length - fftSize) ~/ effectiveHop) + 1;

    final fftEngine = Radix2FftEngine.reusableForSize(fftSize);
    final int binCount = (fftSize >> 1) + 1;
    final prevMagnitudes = Float64List(binCount);
    final rmsValues = Float64List(frameCount);
    final fluxValues = Float64List(frameCount);
    final timeMsValues = Int32List(frameCount);

    for (int f = 0; f < frameCount; f++) {
      final int start = f * effectiveHop;
      final int usedLen = math.min(fftSize, samples.length - start);

      double sumSq = 0.0;
      for (int i = 0; i < usedLen; i++) {
        final double v = samples[start + i];
        sumSq += v * v;
      }
      rmsValues[f] = usedLen > 0 ? math.sqrt(sumSq / usedLen) : 0.0;
      timeMsValues[f] = ((start + usedLen * 0.5) * 1000.0 / safeSr).round();

      final mags = fftEngine.computeMagnitudeSpectrum(
        samples,
        start: start,
        length: usedLen,
      );

      if (f == 0) {
        fluxValues[0] = 0.0;
      } else {
        double fluxSum = 0.0;
        for (int b = 0; b < binCount; b++) {
          final double diff = mags[b] - prevMagnitudes[b];
          if (diff > 0.0) {
            fluxSum += diff;
          }
        }
        fluxValues[f] = fluxSum / binCount;
      }

      prevMagnitudes.setAll(0, mags);
    }

    // Detección combinada:
    // (a) Caída de energía + re-ataque
    // (b) Picos locales de Spectral Flux sobre umbral adaptativo local
    final double activeThreshold = config.silenceRms * 2.0;
    final valleyFlags = List<bool>.filled(frameCount, false);
    final candidateOnsets = List<bool>.filled(frameCount, false);

    double localPeakRms = 0.0;
    bool inValley = false;
    double valleyMinRms = double.infinity;
    bool hasSeenActive = false;

    for (int f = 0; f < frameCount; f++) {
      final double rms = rmsValues[f];
      localPeakRms = math.max(rms, localPeakRms * config.peakDecayFactor);

      if (!hasSeenActive && rms > activeThreshold) {
        hasSeenActive = true;
        candidateOnsets[f] = true;
      }

      if (localPeakRms > activeThreshold &&
          rms < localPeakRms * config.energyDropRatio) {
        inValley = true;
        valleyFlags[f] = true;
        if (rms < valleyMinRms) {
          valleyMinRms = rms;
        }
      } else if (inValley) {
        valleyFlags[f] = true;
        final double riseTarget = math.max(
          valleyMinRms * config.energyRiseRatio,
          activeThreshold,
        );
        if (rms > riseTarget) {
          candidateOnsets[f] = true;
          inValley = false;
          valleyMinRms = double.infinity;
          localPeakRms = rms;
        } else if (rms < valleyMinRms) {
          valleyMinRms = rms;
        }
      }
    }

    // Umbral adaptativo de Spectral Flux y peak picking
    final int radius = config.fluxWindowRadius;
    for (int f = 1; f < frameCount - 1; f++) {
      if (rmsValues[f] <= activeThreshold) continue;
      final double currentFlux = fluxValues[f];
      if (currentFlux < fluxValues[f - 1] || currentFlux <= fluxValues[f + 1]) {
        continue;
      }

      final int wStart = math.max(0, f - radius);
      final int wEnd = math.min(frameCount - 1, f + radius);
      final int wLen = wEnd - wStart + 1;

      double sum = 0.0;
      for (int i = wStart; i <= wEnd; i++) {
        sum += fluxValues[i];
      }
      final double mean = sum / wLen;

      double varSum = 0.0;
      for (int i = wStart; i <= wEnd; i++) {
        final double d = fluxValues[i] - mean;
        varSum += d * d;
      }
      final double stdDev = math.sqrt(varSum / wLen);
      final double adaptiveThreshold =
          mean + config.fluxSensitivity * stdDev + config.minFluxThreshold;

      if (currentFlux > adaptiveThreshold) {
        candidateOnsets[f] = true;
      }
    }

    // Aplicar periodo refractario (debounce) entre onsets
    final onsetIndices = <int>[];
    final onsetTimes = <int>[];
    final finalOnsetFlags = List<bool>.filled(frameCount, false);
    double lastOnsetMs = -config.minOnsetIntervalMs * 2.0;

    for (int f = 0; f < frameCount; f++) {
      if (!candidateOnsets[f]) continue;
      final double tMs = timeMsValues[f].toDouble();
      if (tMs - lastOnsetMs >= config.minOnsetIntervalMs) {
        finalOnsetFlags[f] = true;
        onsetIndices.add(f);
        onsetTimes.add(timeMsValues[f]);
        lastOnsetMs = tMs;
      }
    }

    final frames = List<OnsetFrameMetrics>.generate(
      frameCount,
      (f) => OnsetFrameMetrics(
        frameIndex: f,
        timeMs: timeMsValues[f],
        rmsEnergy: rmsValues[f],
        spectralFlux: fluxValues[f],
        isEnergyDropValley: valleyFlags[f],
        isOnset: finalOnsetFlags[f],
      ),
      growable: false,
    );

    return OnsetDetectionResult(
      sampleRate: safeSr,
      hopSize: effectiveHop,
      fftSize: fftSize,
      frames: frames,
      onsetFrameIndices: onsetIndices,
      onsetTimesMs: onsetTimes,
    );
  }
}

/// Rastreador incremental de caída de energía RMS + re-ataque para uso en
/// streaming frame-a-frame (como [LiveTranscriptionEngine]).
class StreamingEnergyOnsetTracker {
  final double energyDropRatio;
  final double energyRiseRatio;
  final double peakDecayFactor;
  final double silenceRms;
  final double minOnsetIntervalMs;

  double _localPeakRms = 0.0;
  bool _inValley = false;
  double _valleyMinRms = double.infinity;
  double _accumulatedMs = 0.0;
  double _lastOnsetMs = -1000.0;

  StreamingEnergyOnsetTracker({
    this.energyDropRatio = 0.50,
    this.energyRiseRatio = 1.35,
    this.peakDecayFactor = 0.96,
    this.silenceRms = 0.005,
    this.minOnsetIntervalMs = 45.0,
  });

  void reset() {
    _localPeakRms = 0.0;
    _inValley = false;
    _valleyMinRms = double.infinity;
    _accumulatedMs = 0.0;
    _lastOnsetMs = -minOnsetIntervalMs * 2.0;
  }

  /// Actualiza el rastreador con la energía RMS del frame actual y su duración.
  /// Retorna `true` si se detecta un nuevo onset de re-articulación.
  bool processFrame({required double rmsEnergy, required double dtMs}) {
    _accumulatedMs += dtMs;
    _localPeakRms = math.max(rmsEnergy, _localPeakRms * peakDecayFactor);
    final double activeThreshold = silenceRms * 2.0;

    if (_localPeakRms > activeThreshold &&
        rmsEnergy < _localPeakRms * energyDropRatio) {
      _inValley = true;
      if (rmsEnergy < _valleyMinRms) {
        _valleyMinRms = rmsEnergy;
      }
      return false;
    }

    if (_inValley) {
      final double riseTarget = math.max(
        _valleyMinRms * energyRiseRatio,
        activeThreshold,
      );
      if (rmsEnergy > riseTarget) {
        _inValley = false;
        _valleyMinRms = double.infinity;
        _localPeakRms = rmsEnergy;
        if (_accumulatedMs - _lastOnsetMs >= minOnsetIntervalMs) {
          _lastOnsetMs = _accumulatedMs;
          return true;
        }
      } else if (rmsEnergy < _valleyMinRms) {
        _valleyMinRms = rmsEnergy;
      }
    }

    return false;
  }
}
