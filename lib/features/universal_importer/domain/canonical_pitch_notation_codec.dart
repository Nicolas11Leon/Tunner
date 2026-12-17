import '../../../core/domain/theory/theory.dart';

/// Representacion canonica e inmutable de una altura musical parseada.
/// Pure Dart: cero dependencias de Flutter UI.
class ParsedPitchNotation {
  /// Letra diatonica anglosajona en mayuscula ('C', 'D', 'E', 'F', 'G', 'A', 'B').
  final String step;

  /// Nombre diatonico latino canonico ('Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si').
  final String solfegeBase;

  /// Alteracion cromatica en semitonos (-2..2; -1 = bemol, 0 = natural, +1 = sostenido).
  final int alter;

  /// Octava cientifica en rango MIDI completo (-1..9).
  final int octave;

  /// Numero MIDI estandar (0..127), donde C-1 = 0, C4 = 60, A4 = 69 y G9 = 127.
  final int midiNumber;

  const ParsedPitchNotation({
    required this.step,
    required this.solfegeBase,
    required this.alter,
    required this.octave,
    required this.midiNumber,
  });

  /// Construye un [ParsedPitchNotation] desde la entidad canonica [SpelledPitch].
  factory ParsedPitchNotation.fromSpelledPitch(SpelledPitch pitch) {
    return ParsedPitchNotation(
      step: pitch.stepLetter,
      solfegeBase: pitch.solfegeBase,
      alter: pitch.alter,
      octave: pitch.octave,
      midiNumber: pitch.midi,
    );
  }

  /// Simbolo de alteracion ASCII ('', '#', 'b', '##', 'bb').
  String get accidentalSymbol {
    if (alter == 0) return '';
    if (alter > 0) return '#' * alter;
    return 'b' * alter.abs();
  }

  /// Representacion latina (ej: 'Sib4', 'Do#5', 'Si4').
  String get solfegeName => '$solfegeBase$accidentalSymbol$octave';

  /// Representacion anglosajona (ej: 'Bb4', 'C#5', 'B4').
  String get englishName => '$step$accidentalSymbol$octave';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ParsedPitchNotation &&
        other.step == step &&
        other.solfegeBase == solfegeBase &&
        other.alter == alter &&
        other.octave == octave &&
        other.midiNumber == midiNumber;
  }

  @override
  int get hashCode => Object.hash(step, solfegeBase, alter, octave, midiNumber);

  @override
  String toString() =>
      'ParsedPitchNotation($solfegeName / $englishName, midi: $midiNumber)';
}

/// Codec canonico unificado para conversion bidireccional entre notacion musical
/// (latina y anglosajona), numeros MIDI y frecuencias en Hz.
///
/// Distingue explicitamente la letra de nota 'B'/'b' (Si natural) del modificador
/// de bemol posterior ('b'/'♭'), evitando la colision clasica de parsers ad-hoc.
class CanonicalPitchNotationCodec {
  const CanonicalPitchNotationCodec._();

  /// Parsea un nombre de nota en notacion latina, anglosajona o alemana
  /// delegando en [PitchConverter.tryParse].
  /// Retorna `null` si la cadena representa un silencio ('--', 'rest') o es invalida.
  static ParsedPitchNotation? parse(String rawName, {int defaultOctave = 4}) {
    final spelled = PitchConverter.tryParse(
      rawName,
      defaultOctave: defaultOctave,
    );
    if (spelled == null) return null;
    return ParsedPitchNotation.fromSpelledPitch(spelled);
  }

  /// Parsea una nota o devuelve un valor seguro por defecto (Do4 / C4).
  static ParsedPitchNotation parseOrDefault(
    String rawName, {
    String fallbackStep = 'C',
    int fallbackOctave = 4,
  }) {
    final parsed = parse(rawName, defaultOctave: fallbackOctave);
    if (parsed != null) return parsed;
    final safeStep = PitchStep.values.firstWhere(
      (s) => s.letter == fallbackStep.toUpperCase(),
      orElse: () => PitchStep.c,
    );
    final safeOctave = fallbackOctave.clamp(
      SpelledPitch.minOctave,
      SpelledPitch.maxOctave,
    );
    return ParsedPitchNotation.fromSpelledPitch(
      SpelledPitch(safeStep, 0, safeOctave),
    );
  }

  /// Convierte un nombre de nota (latino, anglosajon o aleman) a numero MIDI (0..127).
  static int? noteNameToMidi(String rawName, {int defaultOctave = 4}) {
    return PitchConverter.tryNoteNameToMidi(
      rawName,
      defaultOctave: defaultOctave,
    );
  }

  /// Convierte un numero MIDI (0..127) a notacion latina ('Do4', 'Sib4', 'Fa#3').
  static String midiToSolfege(int midiNumber, {bool preferFlats = false}) {
    return PitchConverter.midiToSolfege(
      midiNumber.clamp(SpelledPitch.minMidi, SpelledPitch.maxMidi),
      preferFlats: preferFlats,
    );
  }

  /// Convierte un numero MIDI (0..127) a notacion anglosajona ('C4', 'Bb4', 'F#3').
  static String midiToEnglish(int midiNumber, {bool preferFlats = false}) {
    return PitchConverter.midiToSpn(
      midiNumber.clamp(SpelledPitch.minMidi, SpelledPitch.maxMidi),
      preferFlats: preferFlats,
    );
  }

  /// Convierte un numero MIDI a frecuencia en Hz bajo afinacion temperada (12-EDO).
  static double midiToFrequency(int midiNumber, {double a4Ref = 440.0}) {
    final safeRef = (a4Ref > 0.0 && a4Ref.isFinite) ? a4Ref : 440.0;
    return PitchConverter.midiToFrequency(midiNumber, a4: safeRef);
  }

  /// Convierte una frecuencia positiva en Hz al numero MIDI entero mas cercano.
  static int? frequencyToMidi(double frequencyHz, {double a4Ref = 440.0}) {
    final safeRef = (a4Ref > 0.0 && a4Ref.isFinite) ? a4Ref : 440.0;
    return PitchConverter.tryFrequencyToMidi(
      frequencyHz,
      a4: safeRef,
      clampToMidiRange: true,
    );
  }

  /// Transpone una armadura en quintas (`-7..7`) segun [chromaticSemitones].
  static int transposeKeyFifths(int fifths, int chromaticSemitones) {
    final cMod = ((chromaticSemitones % 12) + 12) % 12;
    if (cMod == 0) return fifths;
    var shift = (cMod * 7) % 12;
    if (shift > 6) shift -= 12;
    var result = fifths + shift;
    while (result > 7) {
      result -= 12;
    }
    while (result < -7) {
      result += 12;
    }
    return result;
  }

  /// Infiere los pasos diatonicos estandar a partir de [chromaticSemitones].
  static int inferDiatonicTranspose(int chromaticSemitones) {
    const stepsInOctave = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6];
    final octaves = (chromaticSemitones / 12).floor();
    final cMod = ((chromaticSemitones % 12) + 12) % 12;
    return octaves * 7 + stepsInOctave[cMod];
  }
}
