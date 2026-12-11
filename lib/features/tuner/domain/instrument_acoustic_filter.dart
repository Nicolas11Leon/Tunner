import 'dart:math' as math;

/// Configuración inmutable para el aislamiento acústico y rechazo de voz / ruidos.
class InstrumentAcousticFilterConfig {
  /// Límite inferior canónico del piano estándar de 88 teclas ($A_0 = 27.5\text{ Hz}$).
  static const double pianoMinFrequencyHz = 27.5;

  /// Límite superior canónico del piano estándar de 88 teclas ($C_8 \approx 4186.01\text{ Hz}$).
  static const double pianoMaxFrequencyHz = 4186.01;

  /// Límite inferior universal con margen de tolerancia de afinación de $-1$ semitono
  /// debajo de $A_0$: $f_{\min} = 27.5 \cdot 2^{-1/12} \approx 25.9565\text{ Hz}$
  /// (permite afinar un $A_0$ calante hasta $-100\text{ cents}$ sin rechazo espurio;
  /// redondeo conservador en el último dígito IEEE-754 para evitar falsos negativos).
  static const double minUniversalFrequencyHz = 25.9565435987465;

  /// Límite superior universal con margen de tolerancia de afinación de $+1$ semitono
  /// sobre $C_8$: $f_{\max} = 4186.01 \cdot 2^{+1/12} \approx 4434.9231\text{ Hz}$
  /// (permite afinar un $C_8$ creciente hasta $+100\text{ cents}$ sin rechazo espurio;
  /// redondeo conservador hacia arriba en el último dígito IEEE-754).
  static const double maxUniversalFrequencyHz = 4434.92310786777;

  /// Límite físico inferior audible en Hz para el margen de instrumentos específicos.
  static const double _audibleMinFrequencyHz = 20.0;

  /// Factor de margen de respiración armónica de $\pm 10\%$ alrededor de la tesitura
  /// nominal de un instrumento ($10\%$ inferior / superior cubre $\sim \pm 165\text{ cents}$).
  static const double _instrumentMarginLowerFactor = 0.90;
  static const double _instrumentMarginUpperFactor = 1.10;

  /// Activa o desactiva el aislamiento de tesitura y rechazo de habla.
  final bool enabled;

  /// Frecuencia mínima del instrumento acústico activo en Hz.
  final double minFrequencyHz;

  /// Frecuencia máxima del instrumento acústico activo en Hz.
  final double maxFrequencyHz;

  /// Umbral mínimo de claridad armónica MPM (rango 0.0 a 1.0).
  /// Instrumentos acústicos: ~0.80 - 0.85; Voz cantada: ~0.70; Desactivado: ~0.40.
  final double minClarity;

  /// Cantidad mínima de frames consecutivos estables antes de enganchar la nota (Tone Lock).
  final int minConsecutiveFrames;

  /// Tolerancia máxima de desviación en cents entre frames consecutivos para Tone Lock.
  final double maxCentsDeviation;

  /// Frecuencia mínima opcional para dimensionar la ventana adaptativa de
  /// análisis DSP sin restringir el rango universal (e.g. voz cantada >= 65 Hz).
  final double? adaptiveWindowMinFrequencyHz;
  final double pitchSmoothingMs;

  /// Frecuencia mínima efectiva en Hz para calcular el tamaño de ventana DSP.
  /// Cuando el aislamiento está desactivado y no hay pista explícita, cubre
  /// hasta $A_0 = 27.5\text{ Hz}$.
  double get effectiveWindowMinFrequencyHz =>
      adaptiveWindowMinFrequencyHz ?? (enabled ? minFrequencyHz : 27.5);

  const InstrumentAcousticFilterConfig({
    this.enabled = true,
    this.minFrequencyHz = minUniversalFrequencyHz,
    this.maxFrequencyHz = maxUniversalFrequencyHz,
    this.minClarity = 0.82,
    this.minConsecutiveFrames = 2,
    this.maxCentsDeviation = 35.0,
    this.adaptiveWindowMinFrequencyHz,
    this.pitchSmoothingMs = 0.0,
  });

  /// Configuración abierta para afinación universal cromática o voz entonada.
  ///
  /// Extiende los extremos del piano ($A_0 = 27.5\text{ Hz}$ y $C_8 = 4186.01\text{ Hz}$)
  /// en $\pm 1$ semitono temperado ($2^{\pm 1/12}$):
  /// $[27.5 \cdot 2^{-1/12},\; 4186.01 \cdot 2^{+1/12}] \approx [25.9565,\; 4434.9231]\text{ Hz}$.
  factory InstrumentAcousticFilterConfig.universal({
    bool enabled = false,
    double? adaptiveWindowMinFrequencyHz,
  }) {
    return InstrumentAcousticFilterConfig(
      enabled: enabled,
      minFrequencyHz: minUniversalFrequencyHz,
      maxFrequencyHz: maxUniversalFrequencyHz,
      minClarity: 0.70,
      minConsecutiveFrames: 1,
      maxCentsDeviation: 50.0,
      adaptiveWindowMinFrequencyHz: adaptiveWindowMinFrequencyHz,
    );
  }

  /// Crea una configuración estricta adaptada a la tesitura de un instrumento específico.
  factory InstrumentAcousticFilterConfig.forInstrument({
    required double minFrequencyHz,
    required double maxFrequencyHz,
    bool enabled = true,
    double minClarity = 0.82,
  }) {
    // Margen armónico de respiración del 10% inferior y superior, acotado al piso audible
    // (20.0 Hz) y al techo universal C8 + 1 semitono (~4434.92 Hz).
    final lowerBound = math.max(
      _audibleMinFrequencyHz,
      minFrequencyHz * _instrumentMarginLowerFactor,
    );
    final upperBound = math.min(
      maxUniversalFrequencyHz,
      maxFrequencyHz * _instrumentMarginUpperFactor,
    );

    return InstrumentAcousticFilterConfig(
      enabled: enabled,
      minFrequencyHz: lowerBound,
      maxFrequencyHz: upperBound,
      minClarity: minClarity,
      minConsecutiveFrames: 2,
      maxCentsDeviation: 35.0,
      adaptiveWindowMinFrequencyHz: lowerBound,
    );
  }

  /// Evalúa si una frecuencia cae dentro de los márgenes acústicos del filtro.
  bool isFrequencyAllowed(double freqHz) {
    return freqHz >= minFrequencyHz && freqHz <= maxFrequencyHz;
  }

  InstrumentAcousticFilterConfig copyWith({
    bool? enabled,
    double? minFrequencyHz,
    double? maxFrequencyHz,
    double? minClarity,
    int? minConsecutiveFrames,
    double? maxCentsDeviation,
    double? adaptiveWindowMinFrequencyHz,
    double? pitchSmoothingMs,
  }) {
    return InstrumentAcousticFilterConfig(
      enabled: enabled ?? this.enabled,
      minFrequencyHz: minFrequencyHz ?? this.minFrequencyHz,
      maxFrequencyHz: maxFrequencyHz ?? this.maxFrequencyHz,
      minClarity: minClarity ?? this.minClarity,
      minConsecutiveFrames: minConsecutiveFrames ?? this.minConsecutiveFrames,
      maxCentsDeviation: maxCentsDeviation ?? this.maxCentsDeviation,
      adaptiveWindowMinFrequencyHz:
          adaptiveWindowMinFrequencyHz ?? this.adaptiveWindowMinFrequencyHz,
      pitchSmoothingMs: pitchSmoothingMs ?? this.pitchSmoothingMs,
    );
  }
}

/// Discriminador de estabilidad tonal (Tone Lock) y rechazo de prosodia vocal errática.
///
/// La voz hablada ordinaria cambia bruscamente de frecuencia cada 20-40 ms (> 80 cents),
/// mientras que una nota tocada en un instrumento musical se mantiene dentro de una ventana
/// de pocos cents por múltiples cuadros de tiempo.
class ToneLockTracker {
  double _lastCandidatePitch = 0.0;
  int _stableFrameCount = 0;
  double _lockedPitch = 0.0;

  double get lockedPitch => _lockedPitch;
  int get stableFrameCount => _stableFrameCount;
  bool get isLocked => _lockedPitch > 0.0 && _stableFrameCount >= 2;

  void reset() {
    _lastCandidatePitch = 0.0;
    _stableFrameCount = 0;
    _lockedPitch = 0.0;
  }

  /// Evalúa si el tono candidato califica como nota musical sostenida o debe descartarse.
  /// Retorna la frecuencia confirmada si supera el Tone Lock, o `null` si se descarta.
  double? processFrame({
    required double rawPitchHz,
    required double clarity,
    required InstrumentAcousticFilterConfig config,
  }) {
    if (!config.enabled) {
      // Modo abierto: admite todo el espectro de 88 teclas ampliado en +/-1 semitono
      // ([A0 * 2^(-1/12), C8 * 2^(+1/12)] ~= [25.9565, 4434.9231] Hz).
      if (rawPitchHz >=
              InstrumentAcousticFilterConfig.minUniversalFrequencyHz &&
          rawPitchHz <=
              InstrumentAcousticFilterConfig.maxUniversalFrequencyHz) {
        return rawPitchHz;
      }
      return null;
    }

    // 1. Filtrado de Tesitura del Instrumento
    if (rawPitchHz < config.minFrequencyHz ||
        rawPitchHz > config.maxFrequencyHz) {
      reset();
      return null;
    }

    // 2. Filtrado de Claridad Armónica (Descarta ruido y consonantes)
    if (clarity < config.minClarity) {
      reset();
      return null;
    }

    // 3. Verificación de Estabilidad Tonal (Tone Lock)
    if (_lastCandidatePitch <= 0.0) {
      _lastCandidatePitch = rawPitchHz;
      _stableFrameCount = 1;
      if (config.minConsecutiveFrames <= 1) {
        _lockedPitch = rawPitchHz;
        return _lockedPitch;
      }
      return null;
    }

    final centsDiff =
        1200.0 * (math.log(rawPitchHz / _lastCandidatePitch) / math.ln2).abs();

    if (centsDiff <= config.maxCentsDeviation) {
      _stableFrameCount++;
      _lastCandidatePitch = rawPitchHz;

      if (_stableFrameCount >= config.minConsecutiveFrames) {
        _lockedPitch = rawPitchHz;
        return _lockedPitch;
      }
      return null;
    } else {
      // Salto brusco (prosodia de habla o transición rápida de transitorio)
      _lastCandidatePitch = rawPitchHz;
      _stableFrameCount = 1;
      return null;
    }
  }
}
