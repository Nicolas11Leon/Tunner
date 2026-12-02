/// Excepcion lanzada cuando una cadena de altura musical no cumple la sintaxis
/// valida de SPN, solfeo latino o notacion alemana, o excede los limites
/// permitidos de alteracion, octava o rango MIDI [0, 127].
class InvalidPitchFormatException extends FormatException {
  /// Cadena original recibida por el parser.
  final String input;

  InvalidPitchFormatException(String message, {required this.input})
    : super(message, input);
}

/// Convencion de nomenclatura empleada para parsear una altura deletreada.
enum PitchNotation {
  /// Detecta automaticamente solfeo latino, SPN e inflexiones alemanas inequivocas.
  /// En modo automatico, 'B' sin sufijo aleman se interpreta como SPN (Si natural).
  auto,

  /// Scientific Pitch Notation anglosajona (C, D, E, F, G, A, B).
  spn,

  /// Solfeo latino (Do, Re, Mi, Fa, Sol, La, Si).
  solfege,

  /// Nomenclatura alemana (C, D, E, F, G, A, H = Si natural, B = Sib, -is, -es).
  german,
}

/// Grado diatonico natural de la escala heptatonica (C..B / Do..Si).
enum PitchStep {
  c(
    letter: 'C',
    solfegeName: 'Do',
    germanNaturalName: 'C',
    naturalSemitone: 0,
    diatonicIndex: 0,
  ),
  d(
    letter: 'D',
    solfegeName: 'Re',
    germanNaturalName: 'D',
    naturalSemitone: 2,
    diatonicIndex: 1,
  ),
  e(
    letter: 'E',
    solfegeName: 'Mi',
    germanNaturalName: 'E',
    naturalSemitone: 4,
    diatonicIndex: 2,
  ),
  f(
    letter: 'F',
    solfegeName: 'Fa',
    germanNaturalName: 'F',
    naturalSemitone: 5,
    diatonicIndex: 3,
  ),
  g(
    letter: 'G',
    solfegeName: 'Sol',
    germanNaturalName: 'G',
    naturalSemitone: 7,
    diatonicIndex: 4,
  ),
  a(
    letter: 'A',
    solfegeName: 'La',
    germanNaturalName: 'A',
    naturalSemitone: 9,
    diatonicIndex: 5,
  ),
  b(
    letter: 'B',
    solfegeName: 'Si',
    germanNaturalName: 'H',
    naturalSemitone: 11,
    diatonicIndex: 6,
  );

  /// Letra anglosajona en mayuscula ('C'..'B').
  final String letter;

  /// Nombre diatonico en solfeo latino ('Do'..'Si').
  final String solfegeName;

  /// Nombre natural en notacion alemana ('C'..'A', 'H').
  final String germanNaturalName;

  /// Desplazamiento cromatico natural en semitonos respecto a Do (0..11).
  final int naturalSemitone;

  /// Indice diatonico natural (0..6) usado para calculo de paso en pentagrama
  /// e intervalos: letter = (tonicIndex + degree) mod 7.
  final int diatonicIndex;

  const PitchStep({
    required this.letter,
    required this.solfegeName,
    required this.germanNaturalName,
    required this.naturalSemitone,
    required this.diatonicIndex,
  });

  /// Resuelve un [PitchStep] a partir de su letra SPN ('C'..'B', insensible a mayusculas).
  /// Lanza [InvalidPitchFormatException] si la letra es invalida.
  static PitchStep fromLetter(String rawLetter) {
    final normalized = rawLetter.trim().toUpperCase();
    for (final step in PitchStep.values) {
      if (step.letter == normalized) {
        return step;
      }
    }
    throw InvalidPitchFormatException(
      'Invalid diatonic step letter "$rawLetter". Expected C, D, E, F, G, A, or B.',
      input: rawLetter,
    );
  }

  /// Resuelve un [PitchStep] por indice diatonico entero aplicando aritmetica modular:
  /// `index mod 7` en [0, 6].
  static PitchStep fromDiatonicIndex(int index) {
    final normalized = ((index % 7) + 7) % 7;
    return PitchStep.values[normalized];
  }
}
