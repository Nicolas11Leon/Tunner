/// Valores de diseño DSP compartidos y agrupados por algoritmo.
///
/// Los coeficientes que forman parte de identidades matemáticas permanecen
/// junto a sus ecuaciones. Los límites de formato/protocolo se definen junto
/// a sus codecs. Aquí viven parámetros que se pueden identificar, nombrar y
/// revisar sin ocultar la matemática del motor.
/// Parámetros del remuestreador sinc de Hann.
abstract final class ResamplerDspConstants {
  /// Semiancho base del kernel: K=8 produce 16 taps y lóbulos laterales
  /// atenuados por la ventana Hann. Durante downsampling se escala por 1/fc.
  static const int sincHalfWidth = 8;

  /// Tolerancia de argumento para usar sinc(0)=1 en lugar de 0/0.
  /// 1e-8 evita pérdida de precisión cuando |pi*z| se aproxima a cero.
  static const double sincZeroTolerance = 1e-8;

  /// Umbral mínimo de normalización de pesos del kernel para evitar división
  /// por un residuo numérico prácticamente nulo.
  static const double minimumWeightSum = 1e-12;
}

/// Parámetros del limitador look-ahead offline.
abstract final class LimiterDspConstants {
  /// Techo lineal ~ -0.017 dBFS; conserva margen frente a cuantización.
  static const double defaultCeiling = 0.998;

  /// Anticipación temporal elegida para capturar transitorios sin desplazar
  /// muestras; n=5 ms*fs da 221 muestras a 44.1 kHz (redondeo al entero).
  static const double defaultLookaheadMs = 5.0;

  /// Ataque exponencial que suaviza la reducción dentro de la ventana.
  static const double defaultAttackMs = 1.5;

  /// Recuperación lenta para evitar modulación audible entre transitorios.
  static const double defaultReleaseMs = 50.0;

  /// Piso numérico de pico antes de calcular la ganancia techo/pico.
  static const double minimumPeak = 1e-12;

  /// Conversión de ms a segundos dentro de la ecuación coeficiente/muestras.
  static const double millisecondsToSeconds = 0.001;
}

/// Parámetros del ecualizador Biquad RBJ.
abstract final class BiquadDspConstants {
  /// Q de Butterworth: 1/sqrt(2), valor numérico conservado históricamente.
  static const double butterworthQ = 0.70710678;
  static const int defaultSampleRate = 44100;
  static const double lowShelfHz = 100.0;
  static const double peakingHz = 1000.0;
  static const double highShelfHz = 8000.0;
  static const double minimumFrequencyHz = 10.0;
  static const double nyquistGuardHz = 100.0;
  static const double minimumQ = 0.1;
  static const double maximumQ = 10.0;

  /// Rechaza normalización cuando |a0| <= 1e-7 para evitar amplificar ruido.
  static const double minimumNormalizationDenominator = 1e-7;

  /// Cambios de ganancia menores a 0.001 dB son inaudibles a la resolución
  /// del control y se tratan como bypass exacto.
  static const double neutralGainToleranceDb = 0.001;
}

/// Parámetros del compresor/limitador de envolvente maestro.
abstract final class DynamicsDspConstants {
  static const double defaultRatio = 2.0;
  static const double defaultAttackMs = 10.0;
  static const double defaultReleaseMs = 100.0;
  static const int defaultSampleRate = 44100;
  static const double minimumTimeSamples = 1.0;

  /// Límite superior protege conversiones y exponenciales ante parámetros
  /// patológicos; equivale a 2.27 s a 44.1 kHz.
  static const double maximumTimeSamples = 100000.0;
  static const double millisecondsToSeconds = 0.001;
}

/// Parámetros del bypass y estabilidad temporal de la reverberación.
abstract final class ReverbDspConstants {
  static const int canonicalSampleRate = 44100;

  /// Rampa por defecto de bypass para evitar discontinuidad de amplitud.
  static const double bypassRampMs = 5.0;
  static const double millisecondsToSeconds = 0.001;
  static const int maximumBypassRampSamples = 48000;
  static const int minimumDelaySamples = 1;
  static const int maximumCombDelaySamples = 16384;
  static const int maximumAllPassDelaySamples = 8192;
  static const double allPassFeedback = 0.5;

  /// Escala de feedback Freeverb: feedback=0.7+0.28*roomSize mantiene
  /// la realimentación estable en [0.70,0.98] para roomSize normalizado.
  static const double roomFeedbackBase = 0.7;
  static const double roomFeedbackSpan = 0.28;
  static const double dampingSpan = 0.4;
}

/// Límites y valores iniciales de la envolvente ADSR.
abstract final class AdsrDspConstants {
  static const double defaultAttackSeconds = 0.02;
  static const double defaultDecaySeconds = 0.08;
  static const double defaultSustainLevel = 0.7;
  static const double defaultReleaseSeconds = 0.15;
  static const double defaultSampleRate = 44100.0;

  /// Un milisegundo mínimo garantiza al menos un segmento temporal usable.
  static const double minimumStageSeconds = 0.001;

  /// Rechaza tasas sub-audio que harían degenerar los contadores por etapa.
  static const double minimumSampleRate = 1000.0;

  /// Amplitud por debajo de -80 dBFS se considera silencio para liberar voz.
  static const double idleAmplitudeThreshold = 0.0001;
}
