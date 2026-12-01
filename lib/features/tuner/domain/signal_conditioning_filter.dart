import 'dart:math' as math;
import 'dart:typed_data';
import 'microphone_calibration_models.dart';

/// Filtros y acondicionamiento digital de señal acústica (DSP) en Pure Dart.
class SignalConditioningFilter {
  /// Coeficiente del filtro IIR paso alto DC-blocker.
  /// $R = 1 - (2\pi \cdot f_c / f_s)$. Para $f_c = 15\text{ Hz}$ y $f_s = 44100\text{ Hz}$, $R \approx 0.99786$.
  static const double defaultDcBlockerPole = 0.99786;

  /// Calcula dinámicamente el polo R del DC-blocker IIR en función de la frecuencia de muestreo [sampleRate] (fs)
  /// y la frecuencia de corte [cutoffHz] (fc):
  /// R = 1 - (2 * pi * fc / fs)
  /// Derivación matemática conforme a AGENTS.md §5.3:
  /// - Para fs = 44100 Hz, fc = 15 Hz -> R ~ 0.99786
  /// - Para fs = 48000 Hz, fc = 15 Hz -> R ~ 0.99803
  /// - Para fs = 96000 Hz, fc = 15 Hz -> R ~ 0.99901
  static double computeDynamicPole(
    double sampleRate, {
    double cutoffHz = 15.0,
  }) {
    if (sampleRate <= 0) return defaultDcBlockerPole;
    return 1.0 - (2.0 * math.pi * cutoffHz / sampleRate);
  }

  double _xPrev = 0.0;
  double _yPrev = 0.0;

  /// Offset DC estático calibrado a sustraer de la señal en tiempo real.
  double calibratedDcOffset = 0.0;

  /// Restablece el estado interno del filtro recursivo.
  void reset() {
    _xPrev = 0.0;
    _yPrev = 0.0;
  }

  /// Aplica el filtro DC-Blocker IIR muestra a muestra:
  /// $y[n] = x[n] - x[n-1] + R \cdot y[n-1]$
  double processDcBlockerSample(
    double x, [
    double pole = defaultDcBlockerPole,
  ]) {
    final y = x - _xPrev + (pole * _yPrev);
    _xPrev = x;
    _yPrev = y;
    return y;
  }

  /// Procesa un arreglo de muestras de punto flotante generando una copia acondicionada:
  /// 1. Sustrae el offset DC calibrado y aplica el filtro IIR paso alto DC-blocker con polo
  ///    derivado de [sampleRate] ($R = 1 - 2\pi f_c / f_s$, $f_c = 15\text{ Hz}$) si [enableDcBlocker] es `true`.
  /// 2. Aplica el multiplicador de ganancia digital [gain].
  /// 3. Si $|s| > 1.0$, aplica un limitador suave tipo arco tangente normalizado:
  ///    $y = \operatorname{sign}(s)\cdot\left(1 + 0.1\cdot\frac{\arctan(|s| - 1)}{\pi / 2}\right)$,
  ///    acotando asintóticamente la excursión máxima a $\pm 1.1$ con continuidad $C^1$ en $|s| = 1.0$.
  Float64List conditionSamples(
    Float64List input, {
    double gain = 1.0,
    bool enableDcBlocker = true,
    double sampleRate = 44100.0,
  }) {
    final output = Float64List(input.length);
    conditionInto(
      input,
      output,
      gain: gain,
      enableDcBlocker: enableDcBlocker,
      sampleRate: sampleRate,
    );
    return output;
  }

  /// Variante sin reserva de memoria de [conditionSamples]: escribe el resultado
  /// en [output] (misma longitud o mayor que [input]). [input] y [output]
  /// pueden ser el mismo buffer (procesamiento in situ), pues cada salida solo
  /// depende de la muestra de entrada homologa y del estado recursivo.
  void conditionInto(
    Float64List input,
    Float64List output, {
    double gain = 1.0,
    bool enableDcBlocker = true,
    double sampleRate = 44100.0,
  }) {
    final length = input.length;
    final pole = computeDynamicPole(sampleRate);

    for (int i = 0; i < length; i++) {
      double s = input[i] - calibratedDcOffset;

      if (enableDcBlocker) {
        s = processDcBlockerSample(s, pole);
      }

      s *= gain;

      // Limitador suave arco tangente normalizado (asíntota +-1.1, pendiente continua en |s| = 1)
      if (s > 1.0) {
        s = 1.0 + (math.atan(s - 1.0) / (math.pi / 2)) * 0.1;
      } else if (s < -1.0) {
        s = -1.0 + (math.atan(s + 1.0) / (math.pi / 2)) * 0.1;
      }

      output[i] = s;
    }
  }

  /// Analiza un conjunto de frames de audio tomados en silencio ambiental y genera un reporte
  /// estadístico para la configuración adaptativa del Noise Gate y la ganancia.
  static NoiseProfileReport analyzeNoiseFrames(List<Float64List> frames) {
    if (frames.isEmpty) {
      return const NoiseProfileReport(
        meanRms: 0.002,
        peakRms: 0.005,
        recommendedNoiseGate: 0.005,
        detectedDcOffset: 0.0,
        totalFramesAnalyzed: 0,
      );
    }

    double sumRms = 0.0;
    double maxRms = 0.0;
    double sumDc = 0.0;
    int totalSamples = 0;

    for (final frame in frames) {
      if (frame.isEmpty) continue;
      double frameSquares = 0.0;
      double frameSum = 0.0;

      for (int i = 0; i < frame.length; i++) {
        final sample = frame[i];
        frameSum += sample;
        frameSquares += sample * sample;
      }

      final frameRms = math.sqrt(frameSquares / frame.length);
      sumRms += frameRms;
      if (frameRms > maxRms) {
        maxRms = frameRms;
      }

      sumDc += frameSum;
      totalSamples += frame.length;
    }

    final meanRms = frames.isNotEmpty ? (sumRms / frames.length) : 0.002;
    final averageDc = totalSamples > 0 ? (sumDc / totalSamples) : 0.0;

    // Fórmula del umbral recomendado: 1.8 veces el RMS medio o el pico + margen de seguridad
    // Garantiza que la compuerta no caiga por debajo de 0.003 ni supere 0.080 en salas ruidosas
    final recommendedGate = math.max(
      0.003,
      math.min(0.080, math.max(meanRms * 1.8, maxRms * 1.15)),
    );

    return NoiseProfileReport(
      meanRms: meanRms,
      peakRms: maxRms,
      recommendedNoiseGate: recommendedGate,
      detectedDcOffset: averageDc,
      totalFramesAnalyzed: frames.length,
    );
  }
}
