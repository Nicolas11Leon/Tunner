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

/// Parámetros de decisión del desplazador TD-PSOLA y preservación de formantes.
abstract final class VocalPitchShiftDspConstants {
  static const double minimumSupportedPitchHz = 27.5;
  static const double maximumSupportedPitchHz = 4186.0;

  /// Diferencias relativas inferiores a 0.5% no justifican activar PSOLA.
  static const double activeShiftRatioTolerance = 0.005;
  static const double minimumDetectedPitchHz = 20.0;
  static const double minimumPitchRatio = 0.5;
  static const double maximumPitchRatio = 2.0;

  /// Ventana de correlación busca marcas en ±25% del período detectado,
  /// limitada a 40 muestras para acotar costo y evitar saltos largos.
  static const double markSearchPeriodFraction = 0.25;
  static const int minimumMarkSearchRadiusSamples = 1;
  static const int maximumMarkSearchRadiusSamples = 40;
  static const double normalizationWeightFloor = 1e-4;
  static const int minimumFormantFrameSamples = 128;
  static const int minimumFormantPeriodSamples = 20;
  static const int shortStftFrameSamples = 256;
  static const int mediumStftFrameSamples = 512;
  static const int longStftFrameSamples = 1024;
  static const double sourcePeriodWindowFraction = 0.55;
  static const double cepstralCutoffPeriodFraction = 0.65;

  /// Lifter de formantes acotado a 2.8 ms para separar envolvente tímbrica
  /// de estructura armónica en la voz.
  /// 2.8 ms convertido a segundos, usado directamente en f_s*t.
  static const double maximumFormantLifterSeconds = 0.0028;
  static const double cepstralTaperStartFraction = 0.75;
  static const double minimumFrameEnergy = 1e-10;
  static const double logMagnitudeFloor = 1e-12;
  static const double minimumRmsEnergy = 1e-12;
  static const double minimumStftNormalization = 1e-6;

  /// ±ln(4) corresponde a ±12.04 dB de compensación de envolvente.
  static const double maxEnvelopeCompensationLog = 1.386294;
  static const double minimumRmsScale = 0.25;
  static const double maximumRmsScale = 4.0;
}

/// Parámetros del modelo geométrico y espectral del panner binaural.
abstract final class BinauralPannerDspConstants {
  /// Buffer potencia de dos: 128 muestras cubren la ITD de cabeza humana
  /// con margen hasta 96 kHz y permiten envolver índices con máscara.
  static const int delayBufferSamples = 128;
  static const double directlyBehindAngleToleranceRadians = 0.001;
  static const double ildMinimumFrequencyHz = 1500.0;
  static const double ildMaximumFrequencyHz = 18000.0;

  /// Factor empírico de elevación sobre brillo/pérdida interaural.
  static const double elevationGainScale = 0.15;
  static const double contralateralGainLossScale = 0.4;
  static const double referenceDistanceMeters = 1.0;
  static const double defaultSampleRateHz = 44100.0;
  static const double secondsToMilliseconds = 1000.0;
}

/// Parámetros de coste, headroom y decaimiento del convolutor IR offline.
abstract final class IrConvolutionDspConstants {
  /// Partición mínima evita planes FFT degenerados para IR muy cortas.
  static const int minimumPartitionSamples = 16;
  static const int smallSignalThresholdSamples = 1024;
  static const int longIrMinimumPartitionSamples = 256;
  static const int maximumPartitionSamples = 2048;

  /// El FFT de convolución lineal requiere al menos 2B para evitar aliasing
  /// circular de cada partición.
  static const int fftPaddingFactor = 2;
  static const double peakNormalizationThreshold = 1.0;
  static const double normalizedPeakCeiling = 0.95;

  /// ln(0.001) fija la amplitud a -60 dB al tiempo RT60.
  static const double rt60LogAmplitude = -6.90775527898;
  static const int syntheticIrRandomSeed = 42;
  static const double millisecondsPerSecond = 1000.0;
}

/// Fallbacks acústicos y límites numéricos del oscilador de SoundFont.
abstract final class Sf2OscillatorDspConstants {
  static const double defaultDelaySeconds = 0.001;
  static const double defaultAttackSeconds = 0.015;
  static const double defaultHoldSeconds = 0.010;
  static const double defaultDecaySeconds = 0.400;
  static const double defaultSustainLevel = 0.40;
  static const double defaultReleaseSeconds = 0.080;
  static const double minimumTimeSeconds = 0.0005;
  static const double maximumTimeSeconds = 30.0;

  /// Velocidad normalizada debajo de 0.1 queda en un mínimo audible,
  /// evitando notas silenciosas por la respuesta exponencial MIDI.
  static const double minimumVelocityGain = 0.1;
  static const double maximumVelocityGain = 1.0;
  static const double minimumConcertPitchHz = 20.0;
  static const double defaultConcertPitchHz = 440.0;
  static const double centsPerSemitone = 100.0;

  /// Cola de envolvente por debajo de -80 dBFS se trata como silencio.
  static const double envelopeSilenceThreshold = 0.0001;
}

/// Perfiles tímbricos fallback de StemAudioSynthesizer, independientes de codecs.
abstract final class StemFallbackDspConstants {
  /// Melodía: ataque y liberación amortiguan los bordes de cada nota.
  static const double melodyAttackSeconds = 0.015;
  static const double melodyMaximumAttackNoteFraction = 0.15;
  static const double melodyReleaseSeconds = 0.025;
  static const double melodyMaximumReleaseNoteFraction = 0.20;
  static const double melodySustainAmplitude = 0.85;
  static const double melodyFundamentalGain = 0.75;
  static const double melodySecondHarmonicGain = 0.18;
  static const double melodyThirdHarmonicGain = 0.07;

  /// Margen interno deja headroom frente a acumulación de parciales.
  static const double melodyPcmAmplitudeScale = 24000.0;

  /// Acorde de acompañamiento suave para sostener raíz, tercera y quinta.
  static const double accompanimentAttackSeconds = 0.050;
  static const double accompanimentReleaseSeconds = 0.080;
  static const double accompanimentSustainAmplitude = 0.60;
  static const double accompanimentRootGain = 0.50;
  static const double accompanimentThirdGain = 0.30;
  static const double accompanimentFifthGain = 0.20;
  static const double accompanimentPcmAmplitudeScale = 16000.0;

  /// Pista por instrumento: ataque/release cortos y segundo parcial moderado.
  static const double trackAttackSeconds = 0.015;
  static const double trackReleaseSeconds = 0.030;
  static const double trackSustainAmplitude = 0.85;
  static const double trackSecondHarmonicGain = 0.35;
  static const double trackPcmAmplitudeScale = 22000.0;

  /// Fallback histórico para pistas de consola sin paneo explícito.
  static const double secondTrackRightGain = 0.80;
  static const double thirdTrackLeftGain = 0.75;
  static const double additionalTrackOppositeChannelGain = 0.65;
}
