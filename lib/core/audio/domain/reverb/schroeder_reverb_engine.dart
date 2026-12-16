import 'dart:typed_data';
import '../audio_dsp_constants.dart';
import 'all_pass_filter.dart';
import 'comb_filter.dart';

/// Motor de reverberacion algoritmica estereo basado en la topologia Freeverb / Schroeder-Moorer.
///
/// Emplea 8 filtros en peine en paralelo por canal con tiempos de retardo primos relativos
/// y amortiguacion paso-bajo, seguidos de 4 filtros paso-todo en serie. Aplica decorrelacion
/// estereo mediante un desfase de retardo fijo en el canal derecho y soporta bypass con
/// crossfade lineal por muestra libre de clics.
class SchroederReverbEngine {
  // Retardos en muestras canonicos a 44.1 kHz (8 combs Freeverb + 4 all-pass Schroeder)
  static const List<int> _combTunings = [
    1116,
    1188,
    1277,
    1356,
    1422,
    1491,
    1557,
    1617,
  ];
  static const List<int> _allPassTunings = [556, 441, 341, 225];
  static const int _stereoSpread = 23;

  final List<CombFilter> _combLeft = [];
  final List<CombFilter> _combRight = [];
  final List<AllPassFilter> _allPassLeft = [];
  final List<AllPassFilter> _allPassRight = [];

  final int sampleRate;
  double _roomSize = 0.5;
  double _damping = 0.5;
  double _wetMix = 0.33;
  double _dryMix = 0.8;
  double _width = 1.0;

  bool _bypassed = false;
  double _activeMix = 1.0;
  double _activeTarget = 1.0;
  double _activeStep = 0.0;
  int _activeRampRemaining = 0;

  SchroederReverbEngine({
    this.sampleRate = ReverbDspConstants.canonicalSampleRate,
    double roomSize = 0.5,
    double damping = 0.5,
    double wetMix = 0.33,
    double dryMix = 0.8,
    double width = 1.0,
    bool bypassed = false,
  }) : _roomSize = roomSize,
       _damping = damping,
       _wetMix = wetMix,
       _dryMix = dryMix,
       _width = width,
       _bypassed = bypassed,
       _activeMix = bypassed ? 0.0 : 1.0,
       _activeTarget = bypassed ? 0.0 : 1.0 {
    _initFilters();
    _updateParameters();
  }

  int get combCount => _combLeft.length;
  int get allPassCount => _allPassLeft.length;
  bool get isBypassed => _bypassed;

  double get roomSize => _roomSize;
  double get damping => _damping;
  double get wetMix => _wetMix;
  double get dryMix => _dryMix;
  double get width => _width;

  set roomSize(double val) {
    _roomSize = val.clamp(0.0, 1.0);
    _updateParameters();
  }

  set damping(double val) {
    _damping = val.clamp(0.0, 1.0);
    _updateParameters();
  }

  set wetMix(double val) => _wetMix = val.clamp(0.0, 1.0);
  set dryMix(double val) => _dryMix = val.clamp(0.0, 1.0);
  set width(double val) => _width = val.clamp(0.0, 1.0);

  /// Conmuta el estado de bypass aplicando un crossfade lineal suave de [rampMs] ms.
  void setBypassed(
    bool bypassed, {
    double rampMs = ReverbDspConstants.bypassRampMs,
  }) {
    _bypassed = bypassed;
    final double target = bypassed ? 0.0 : 1.0;
    _activeTarget = target;
    if (rampMs <= 0.0 || sampleRate <= 0) {
      _activeMix = target;
      _activeStep = 0.0;
      _activeRampRemaining = 0;
      return;
    }
    final int samples =
        (rampMs * ReverbDspConstants.millisecondsToSeconds * sampleRate)
            .round()
            .clamp(
              ReverbDspConstants.minimumDelaySamples,
              ReverbDspConstants.maximumBypassRampSamples,
            );
    _activeStep = (target - _activeMix) / samples;
    _activeRampRemaining = samples;
  }

  void _initFilters() {
    _combLeft.clear();
    _combRight.clear();
    _allPassLeft.clear();
    _allPassRight.clear();

    final scaleFactor = sampleRate / ReverbDspConstants.canonicalSampleRate;
    final spread = (_stereoSpread * scaleFactor).round();

    for (final tuning in _combTunings) {
      final scaledTuning = (tuning * scaleFactor).round().clamp(
        ReverbDspConstants.minimumDelaySamples,
        ReverbDspConstants.maximumCombDelaySamples,
      );
      _combLeft.add(CombFilter(scaledTuning));
      _combRight.add(CombFilter(scaledTuning + spread));
    }

    for (final tuning in _allPassTunings) {
      final scaledTuning = (tuning * scaleFactor).round().clamp(
        ReverbDspConstants.minimumDelaySamples,
        ReverbDspConstants.maximumAllPassDelaySamples,
      );
      _allPassLeft.add(
        AllPassFilter(
          scaledTuning,
          feedback: ReverbDspConstants.allPassFeedback,
        ),
      );
      _allPassRight.add(
        AllPassFilter(
          scaledTuning + spread,
          feedback: ReverbDspConstants.allPassFeedback,
        ),
      );
    }
  }

  void _updateParameters() {
    // Escalamiento canonico Freeverb de feedback para estabilidad de filtros en peine
    final feedbackVal =
        _roomSize * ReverbDspConstants.roomFeedbackSpan +
        ReverbDspConstants.roomFeedbackBase;
    final dampVal = _damping * ReverbDspConstants.dampingSpan;

    for (var i = 0; i < _combLeft.length; i++) {
      _combLeft[i].feedback = feedbackVal;
      _combLeft[i].damp = dampVal;
      _combRight[i].feedback = feedbackVal;
      _combRight[i].damp = dampVal;
    }
  }

  /// Procesa bloques de audio estereo de forma no bloqueante y sin asignaciones en bucle.
  void processStereo(
    Float32List leftIn,
    Float32List rightIn,
    Float32List leftOut,
    Float32List rightOut,
    int numSamples,
  ) {
    final wet1 = _wetMix * ((_width / 2.0) + 0.5);
    final wet2 = _wetMix * ((1.0 - _width) / 2.0);
    const double combNorm = 1.0 / 8.0;

    for (var i = 0; i < numSamples; i++) {
      final dryL = leftIn[i];
      final dryR = rightIn[i];
      final inputSample = (dryL + dryR) * 0.5;

      var outLeft = 0.0;
      var outRight = 0.0;

      // 1. Banco de 8 filtros en peine en paralelo normalizado (1 / 8 = 0.125)
      for (var c = 0; c < _combLeft.length; c++) {
        outLeft += _combLeft[c].process(inputSample);
        outRight += _combRight[c].process(inputSample);
      }
      outLeft *= combNorm;
      outRight *= combNorm;

      // 2. 4 filtros paso-todo en serie
      for (var a = 0; a < _allPassLeft.length; a++) {
        outLeft = _allPassLeft[a].process(outLeft);
        outRight = _allPassRight[a].process(outRight);
      }

      // 3. Mezcla espacial y crossfade suave de bypass
      final procL = (dryL * _dryMix) + (outLeft * wet1) + (outRight * wet2);
      final procR = (dryR * _dryMix) + (outRight * wet1) + (outLeft * wet2);

      if (_activeRampRemaining > 0) {
        _activeMix += _activeStep;
        _activeRampRemaining--;
        if (_activeRampRemaining == 0) {
          _activeMix = _activeTarget;
        }
      }

      final mix = _activeMix;
      leftOut[i] = dryL * (1.0 - mix) + procL * mix;
      rightOut[i] = dryR * (1.0 - mix) + procR * mix;
    }
  }

  /// Limpia las lineas de retardo para suprimir cualquier cola de reverberacion residual.
  void mute() {
    for (final c in _combLeft) {
      c.mute();
    }
    for (final c in _combRight) {
      c.mute();
    }
    for (final a in _allPassLeft) {
      a.mute();
    }
    for (final a in _allPassRight) {
      a.mute();
    }
  }
}
