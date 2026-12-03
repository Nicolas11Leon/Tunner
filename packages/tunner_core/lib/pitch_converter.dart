import 'pitch_math.dart';
import 'pitch_step.dart';
import 'pitch_temperament.dart';
import 'spelled_pitch.dart';

/// Conversor canonico unico del proyecto Tunner para transformaciones
/// bidireccionales entre nombre de nota deletreada, numero MIDI y frecuencia en Hz.
///
/// Todas las operaciones son Pure Dart (sin dependencias de Flutter/UI/plugins)
/// y ejecutan en tiempo constante $O(1)$.
class PitchConverter {
  const PitchConverter._();

  /// Frecuencia estandar de referencia de concierto para La4 (MIDI 69).
  static const double standardA4Hz = PitchMath.standardA4Hz;

  /// Numero MIDI de La4 bajo el estandar MIDI 1.0.
  static const int midiA4 = PitchMath.midiA4;

  /// Semitonos por octava en el sistema 12-EDO.
  static const double semitonesPerOctave = PitchMath.semitonesPerOctave;

  /// Cents por octava ($12 \times 100 = 1200$).
  static const double centsPerOctave = PitchMath.centsPerOctave;

  /// Cents por semitono en 12-EDO.
  static const double centsPerSemitone = PitchMath.centsPerSemitone;

  /// Parsea una cadena musical (SPN, solfeo latino o aleman) a [SpelledPitch].
  /// Lanza [InvalidPitchFormatException] ante entradas invalidas (nunca C4 por defecto).
  static SpelledPitch parse(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) => SpelledPitch.parse(
    input,
    notation: notation,
    defaultOctave: defaultOctave,
  );

  /// Variante segura de [parse] que retorna `null` ante silencios (`--`, `rest`,
  /// `silencio`) o cadenas invalidas, sin lanzar excepcion ni caer a C4.
  static SpelledPitch? tryParse(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) => SpelledPitch.tryParse(
    input,
    notation: notation,
    defaultOctave: defaultOctave,
  );

  /// Convierte un nombre de nota valido a su numero MIDI estandar en `[0, 127]`.
  /// Lanza [InvalidPitchFormatException] ante entradas invalidas.
  static int noteNameToMidi(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) => parse(input, notation: notation, defaultOctave: defaultOctave).midi;

  /// Variante que retorna `null` si [input] es invalido o representa silencio.
  static int? tryNoteNameToMidi(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) => tryParse(input, notation: notation, defaultOctave: defaultOctave)?.midi;

  /// Calcula la frecuencia exacta en Hz a partir de un numero MIDI entero.
  static double midiToFrequency(
    int midi, {
    double a4 = standardA4Hz,
    PitchTemperament temperament = PitchTemperament.equal,
    int rootKey = 0,
    bool anchorA4 = false,
  }) => PitchMath.midiToFrequency(
    midi,
    a4: a4,
    temperament: temperament,
    rootKey: rootKey,
    anchorA4: anchorA4,
  );

  /// Calcula la frecuencia en Hz para un numero MIDI continuo fraccional en 12-EDO.
  static double continuousMidiToFrequency(
    double continuousMidi, {
    double a4 = standardA4Hz,
  }) => PitchMath.continuousMidiToFrequency(continuousMidi, a4: a4);

  /// Convierte una frecuencia positiva en Hz a numero MIDI continuo fraccional.
  static double frequencyToContinuousMidi(
    double frequencyHz, {
    double a4 = standardA4Hz,
  }) => PitchMath.frequencyToContinuousMidi(frequencyHz, a4: a4);

  /// Convierte una frecuencia positiva en Hz al numero MIDI entero mas cercano.
  static int frequencyToMidi(
    double frequencyHz, {
    double a4 = standardA4Hz,
    bool clampToMidiRange = false,
  }) {
    final rounded = frequencyToContinuousMidi(frequencyHz, a4: a4).round();
    if (clampToMidiRange) {
      return rounded.clamp(SpelledPitch.minMidi, SpelledPitch.maxMidi);
    }
    RangeError.checkValueInInterval(
      rounded,
      SpelledPitch.minMidi,
      SpelledPitch.maxMidi,
      'midi',
      'Frequency $frequencyHz Hz maps to MIDI $rounded outside [0, 127].',
    );
    return rounded;
  }

  /// Variante segura de [frequencyToMidi] que retorna `null` si [frequencyHz]
  /// no es positiva/finita o si [clampToMidiRange] es `false` y excede `[0, 127]`.
  static int? tryFrequencyToMidi(
    double frequencyHz, {
    double a4 = standardA4Hz,
    bool clampToMidiRange = true,
  }) {
    if (frequencyHz <= 0.0 || !frequencyHz.isFinite) return null;
    if (a4 <= 0.0 || !a4.isFinite) return null;
    final rounded = frequencyToContinuousMidi(frequencyHz, a4: a4).round();
    if (clampToMidiRange) {
      return rounded.clamp(SpelledPitch.minMidi, SpelledPitch.maxMidi);
    }
    if (rounded < SpelledPitch.minMidi || rounded > SpelledPitch.maxMidi) {
      return null;
    }
    return rounded;
  }

  /// Calcula la desviacion logaritmica en cents entre dos frecuencias positivas.
  static double centsBetween(double frequencyHz, double referenceHz) =>
      PitchMath.centsBetween(frequencyHz, referenceHz);

  /// Convierte una frecuencia positiva a [SpelledPitch] mas cercano y su
  /// desviacion exacta en cents (`[-50, +50]`).
  static ({SpelledPitch pitch, double cents}) frequencyToSpelledPitch(
    double frequencyHz, {
    double a4 = standardA4Hz,
    bool preferFlats = false,
  }) {
    final continuous = frequencyToContinuousMidi(frequencyHz, a4: a4);
    final roundedMidi = continuous.round();
    final pitch = SpelledPitch.fromMidi(roundedMidi, preferFlats: preferFlats);
    final cents = (continuous - roundedMidi) * centsPerSemitone;
    return (pitch: pitch, cents: cents);
  }

  /// Formatea un numero MIDI `[0, 127]` en notacion SPN anglosajona (ej. `C4`, `Bb3`).
  static String midiToSpn(int midi, {bool preferFlats = false}) =>
      SpelledPitch.fromMidi(midi, preferFlats: preferFlats).spn;

  /// Formatea un numero MIDI `[0, 127]` en solfeo latino (ej. `Do4`, `Sib3`).
  static String midiToSolfege(int midi, {bool preferFlats = false}) =>
      SpelledPitch.fromMidi(midi, preferFlats: preferFlats).solfege;

  /// Formatea un numero MIDI `[0, 127]` en notacion alemana (ej. `C4`, `B3`, `H4`).
  static String midiToGerman(int midi, {bool preferFlats = false}) =>
      SpelledPitch.fromMidi(midi, preferFlats: preferFlats).toGerman();
}
