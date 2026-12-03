import 'dart:math' as math;

import 'pitch_temperament.dart';

/// Primitivas matematicas puras en tiempo $O(1)$ para conversiones 12-EDO,
/// modulacion por temperamento y calculo de desviacion en cents.
class PitchMath {
  const PitchMath._();

  /// Frecuencia estandar de referencia de concierto para La4 (MIDI 69).
  static const double standardA4Hz = 440.0;

  /// Numero MIDI de La4 bajo el estandar MIDI 1.0.
  static const int midiA4 = 69;

  /// Semitonos por octava en el sistema 12-EDO.
  static const double semitonesPerOctave = 12.0;

  /// Cents por octava ($12 \times 100 = 1200$).
  static const double centsPerOctave = 1200.0;

  /// Cents por semitono en 12-EDO.
  static const double centsPerSemitone = 100.0;

  /// Calcula la frecuencia en Hz para un numero MIDI entero bajo calibracion [a4]
  /// y tabla opcional de [temperament].
  ///
  /// Formula canonica:
  /// $$f(\text{midi}) = f_{A4} \cdot 2^{\frac{\text{midi} - 69}{12}} \cdot 2^{\frac{\Delta_{\text{cents}}}{1200}}$$
  static double midiToFrequency(
    int midi, {
    double a4 = standardA4Hz,
    PitchTemperament temperament = PitchTemperament.equal,
    int rootKey = 0,
    bool anchorA4 = false,
  }) {
    validatePositiveFinite(a4, 'a4');
    final equalFreq = a4 * math.pow(2.0, (midi - midiA4) / semitonesPerOctave);
    if (identical(temperament, PitchTemperament.equal) ||
        temperament.id == 'equal') {
      return equalFreq.toDouble();
    }

    if (temperament.centsOffsets.length != 12) {
      throw ArgumentError.value(
        temperament.centsOffsets.length,
        'temperament.centsOffsets.length',
        'Temperament centsOffsets must contain exactly 12 entries.',
      );
    }

    final normalizedNote = ((midi % 12) + 12) % 12;
    final normalizedRoot = ((rootKey % 12) + 12) % 12;
    final degree = (normalizedNote - normalizedRoot + 12) % 12;
    var centsOffset = temperament.centsOffsets[degree];

    if (anchorA4) {
      final a4Degree = (9 - normalizedRoot + 12) % 12;
      centsOffset -= temperament.centsOffsets[a4Degree];
    }

    return (equalFreq * math.pow(2.0, centsOffset / centsPerOctave)).toDouble();
  }

  /// Calcula la frecuencia en Hz para un numero MIDI continuo fraccional en 12-EDO:
  /// $$f(m) = f_{A4} \cdot 2^{\frac{m - 69}{12}}$$
  static double continuousMidiToFrequency(
    double continuousMidi, {
    double a4 = standardA4Hz,
  }) {
    validatePositiveFinite(a4, 'a4');
    if (!continuousMidi.isFinite) {
      throw ArgumentError.value(
        continuousMidi,
        'continuousMidi',
        'Continuous MIDI value must be finite.',
      );
    }
    return (a4 * math.pow(2.0, (continuousMidi - midiA4) / semitonesPerOctave))
        .toDouble();
  }

  /// Convierte una frecuencia positiva en Hz a numero MIDI continuo fraccional:
  /// $$m_{\text{cont}} = 69 + 12 \cdot \log_2\left(\frac{f}{f_{A4}}\right)$$
  static double frequencyToContinuousMidi(
    double frequencyHz, {
    double a4 = standardA4Hz,
  }) {
    validatePositiveFinite(frequencyHz, 'frequencyHz');
    validatePositiveFinite(a4, 'a4');
    return midiA4 +
        semitonesPerOctave * (math.log(frequencyHz / a4) / math.ln2);
  }

  /// Calcula la desviacion logaritmica en cents entre dos frecuencias positivas:
  /// $$\text{cents} = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right)$$
  static double centsBetween(double frequencyHz, double referenceHz) {
    validatePositiveFinite(frequencyHz, 'frequencyHz');
    validatePositiveFinite(referenceHz, 'referenceHz');
    return centsPerOctave * (math.log(frequencyHz / referenceHz) / math.ln2);
  }

  static void validatePositiveFinite(double value, String name) {
    if (!value.isFinite || value <= 0.0) {
      throw ArgumentError.value(
        value,
        name,
        '$name must be a positive finite number.',
      );
    }
  }
}
