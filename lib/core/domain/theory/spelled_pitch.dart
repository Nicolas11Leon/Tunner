import 'pitch_math.dart';
import 'pitch_step.dart';
import 'pitch_temperament.dart';

/// Entidad de valor inmutable que representa una altura musical deletreada con
/// ortografia diatonica explicita: grado natural (`step`), alteracion (`alter`
/// en `[-2, +2]`) y octava cientifica (`octave` en `[-1, 9]`).
///
/// Pure Dart: cero dependencias de Flutter, UI, `dart:io` o plugins externos.
class SpelledPitch {
  /// Alteracion minima permitida (doble bemol).
  static const int minAlter = -2;

  /// Alteracion maxima permitida (doble sostenido).
  static const int maxAlter = 2;

  /// Octava cientifica minima permitida (MIDI 0 = C-1).
  static const int minOctave = -1;

  /// Octava cientifica maxima permitida (MIDI 127 = G9).
  static const int maxOctave = 9;

  /// Numero MIDI minimo estandar.
  static const int minMidi = 0;

  /// Numero MIDI maximo estandar.
  static const int maxMidi = 127;

  /// Grado diatonico natural (`C`..`B`).
  final PitchStep step;

  /// Alteracion cromatica en semitonos (`-2` = bb, `-1` = b, `0` = natural, `+1` = #, `+2` = ##).
  final int alter;

  /// Octava cientifica (`-1`..`9`).
  final int octave;

  /// Construye una altura deletreada validando estrictamente `alter` en `[-2, 2]`,
  /// `octave` en `[-1, 9]` y el numero MIDI resultante en `[0, 127]`.
  SpelledPitch(this.step, [this.alter = 0, this.octave = 4]) {
    RangeError.checkValueInInterval(alter, minAlter, maxAlter, 'alter');
    RangeError.checkValueInInterval(octave, minOctave, maxOctave, 'octave');
    final computedMidi = (octave + 1) * 12 + step.naturalSemitone + alter;
    RangeError.checkValueInInterval(
      computedMidi,
      minMidi,
      maxMidi,
      'midi',
      'SpelledPitch(${step.letter}, alter: $alter, octave: $octave) yields MIDI $computedMidi outside [0, 127].',
    );
  }

  /// Construye un [SpelledPitch] a partir de una letra de paso (`'C'..'B'`).
  factory SpelledPitch.fromParts({
    required String step,
    int alter = 0,
    int octave = 4,
  }) {
    return SpelledPitch(PitchStep.fromLetter(step), alter, octave);
  }

  /// Construye un [SpelledPitch] a partir de un numero MIDI estandar `[0, 127]`.
  factory SpelledPitch.fromMidi(int midi, {bool preferFlats = false}) {
    RangeError.checkValueInInterval(midi, minMidi, maxMidi, 'midi');
    final octave = (midi ~/ 12) - 1;
    final semitone = midi % 12;
    final template = preferFlats
        ? _flatChromaticTemplate[semitone]
        : _sharpChromaticTemplate[semitone];
    return SpelledPitch(template.$1, template.$2, octave);
  }

  /// Construye el [SpelledPitch] temperado 12-EDO mas cercano a [frequencyHz].
  factory SpelledPitch.fromFrequency(
    double frequencyHz, {
    double a4 = PitchMath.standardA4Hz,
    bool preferFlats = false,
  }) {
    final midi = PitchMath.frequencyToContinuousMidi(
      frequencyHz,
      a4: a4,
    ).round();
    RangeError.checkValueInInterval(
      midi,
      minMidi,
      maxMidi,
      'midi',
      'Frequency $frequencyHz Hz maps to MIDI $midi outside [0, 127].',
    );
    return SpelledPitch.fromMidi(midi, preferFlats: preferFlats);
  }

  static const List<(PitchStep, int)> _sharpChromaticTemplate = [
    (PitchStep.c, 0),
    (PitchStep.c, 1),
    (PitchStep.d, 0),
    (PitchStep.d, 1),
    (PitchStep.e, 0),
    (PitchStep.f, 0),
    (PitchStep.f, 1),
    (PitchStep.g, 0),
    (PitchStep.g, 1),
    (PitchStep.a, 0),
    (PitchStep.a, 1),
    (PitchStep.b, 0),
  ];

  static const List<(PitchStep, int)> _flatChromaticTemplate = [
    (PitchStep.c, 0),
    (PitchStep.d, -1),
    (PitchStep.d, 0),
    (PitchStep.e, -1),
    (PitchStep.e, 0),
    (PitchStep.f, 0),
    (PitchStep.g, -1),
    (PitchStep.g, 0),
    (PitchStep.a, -1),
    (PitchStep.a, 0),
    (PitchStep.b, -1),
    (PitchStep.b, 0),
  ];

  static const Map<String, PitchStep> _solfegePrefixes = {
    'SOL': PitchStep.g,
    'DO': PitchStep.c,
    'RE': PitchStep.d,
    'MI': PitchStep.e,
    'FA': PitchStep.f,
    'LA': PitchStep.a,
    'SI': PitchStep.b,
  };

  /// Tabla canonica de prefijos alemanes ordenada de mayor a menor longitud para
  /// evitar coincidencias parciales (ej. 'Cisis' antes de 'Cis' y de 'C').
  static const List<({String token, PitchStep step, int alter})> _germanTokens =
      [
        (token: 'CISIS', step: PitchStep.c, alter: 2),
        (token: 'DISIS', step: PitchStep.d, alter: 2),
        (token: 'EISIS', step: PitchStep.e, alter: 2),
        (token: 'FISIS', step: PitchStep.f, alter: 2),
        (token: 'GISIS', step: PitchStep.g, alter: 2),
        (token: 'AISIS', step: PitchStep.a, alter: 2),
        (token: 'HISIS', step: PitchStep.b, alter: 2),
        (token: 'CESES', step: PitchStep.c, alter: -2),
        (token: 'DESES', step: PitchStep.d, alter: -2),
        (token: 'FESES', step: PitchStep.f, alter: -2),
        (token: 'GESES', step: PitchStep.g, alter: -2),
        (token: 'HESES', step: PitchStep.b, alter: -2),
        (token: 'ESES', step: PitchStep.e, alter: -2),
        (token: 'ASAS', step: PitchStep.a, alter: -2),
        (token: 'ASES', step: PitchStep.a, alter: -2),
        (token: 'BES', step: PitchStep.b, alter: -2),
        (token: 'CIS', step: PitchStep.c, alter: 1),
        (token: 'DIS', step: PitchStep.d, alter: 1),
        (token: 'EIS', step: PitchStep.e, alter: 1),
        (token: 'FIS', step: PitchStep.f, alter: 1),
        (token: 'GIS', step: PitchStep.g, alter: 1),
        (token: 'AIS', step: PitchStep.a, alter: 1),
        (token: 'HIS', step: PitchStep.b, alter: 1),
        (token: 'CES', step: PitchStep.c, alter: -1),
        (token: 'DES', step: PitchStep.d, alter: -1),
        (token: 'FES', step: PitchStep.f, alter: -1),
        (token: 'GES', step: PitchStep.g, alter: -1),
        (token: 'ES', step: PitchStep.e, alter: -1),
        (token: 'AS', step: PitchStep.a, alter: -1),
        (token: 'H', step: PitchStep.b, alter: 0),
        (token: 'B', step: PitchStep.b, alter: -1),
        (token: 'C', step: PitchStep.c, alter: 0),
        (token: 'D', step: PitchStep.d, alter: 0),
        (token: 'E', step: PitchStep.e, alter: 0),
        (token: 'F', step: PitchStep.f, alter: 0),
        (token: 'G', step: PitchStep.g, alter: 0),
        (token: 'A', step: PitchStep.a, alter: 0),
      ];

  static final RegExp _strictIntegerRegex = RegExp(r'^-?\d+$');

  /// Numero MIDI estandar en `[0, 127]`.
  ///
  /// Formula canonica:
  /// $$\text{midi} = (\text{octave} + 1) \cdot 12 + s(\text{step}) + \text{alter}$$
  int get midi => (octave + 1) * 12 + step.naturalSemitone + alter;

  /// Clase de altura cromatica (`0 = Do/C`, ..., `11 = Si/B`).
  int get pitchClass => ((midi % 12) + 12) % 12;

  /// Paso diatonico absoluto para posicionamiento en pentagrama:
  /// $$\text{diatonicStep} = \text{octave} \cdot 7 + \text{diatonicIndex}(\text{step})$$
  int get diatonicStep => (octave * 7) + step.diatonicIndex;

  /// Letra diatonica en mayuscula (`'C'..'B'`).
  String get stepLetter => step.letter;

  /// Base de solfeo latino (`'Do'..'Si'`).
  String get solfegeBase => step.solfegeName;

  /// Simbolo ASCII de alteracion (`''`, `'#'`, `'##'`, `'b'`, `'bb'`).
  String get accidentalSymbol {
    if (alter == 0) return '';
    if (alter > 0) return '#' * alter;
    return 'b' * alter.abs();
  }

  /// Representacion canonica en Scientific Pitch Notation (ej. `'C#4'`, `'Bb3'`).
  String get spn => '${step.letter}$accidentalSymbol$octave';

  /// Representacion canonica en solfeo latino (ej. `'Do#4'`, `'Sib3'`).
  String get solfege => '${step.solfegeName}$accidentalSymbol$octave';

  /// Alias de [spn].
  String toSpn() => spn;

  /// Alias de [solfege].
  String toSolfege() => solfege;

  /// Representacion en nomenclatura alemana (ej. `'H4'`, `'B3'`, `'Fis4'`, `'Es3'`).
  String toGerman() {
    final prefix = switch (alter) {
      0 => step.germanNaturalName,
      1 => '${step.germanNaturalName}is',
      2 => '${step.germanNaturalName}isis',
      -1 => switch (step) {
        PitchStep.b => 'B',
        PitchStep.e => 'Es',
        PitchStep.a => 'As',
        _ => '${step.letter}es',
      },
      -2 => switch (step) {
        PitchStep.b => 'Heses',
        PitchStep.e => 'Eses',
        PitchStep.a => 'Asas',
        _ => '${step.letter}eses',
      },
      _ => throw StateError('Invalid alter $alter'),
    };
    return '$prefix$octave';
  }

  /// Calcula la frecuencia exacta en Hz de esta altura bajo calibracion [a4]
  /// y sistema de temperamento [temperament].
  double frequency({
    double a4 = PitchMath.standardA4Hz,
    PitchTemperament temperament = PitchTemperament.equal,
    int rootKey = 0,
    bool anchorA4 = false,
  }) {
    return PitchMath.midiToFrequency(
      midi,
      a4: a4,
      temperament: temperament,
      rootKey: rootKey,
      anchorA4: anchorA4,
    );
  }

  /// Transpone cromaticamente por [semitones] validando que el MIDI resultante
  /// permanezca dentro de `[0, 127]`.
  SpelledPitch transposeBySemitones(int semitones, {bool? preferFlats}) {
    final targetMidi = midi + semitones;
    final useFlats = preferFlats ?? (alter < 0);
    return SpelledPitch.fromMidi(targetMidi, preferFlats: useFlats);
  }

  /// Indica si esta altura suena al mismo numero MIDI que [other].
  bool isEnharmonicWith(SpelledPitch other) => midi == other.midi;

  /// Parsea estrictamente una cadena de nota musical en SPN, solfeo latino o aleman.
  ///
  /// Lanza [InvalidPitchFormatException] ante cualquier cadena invalida, vacia,
  /// silencio o fuera de los rangos `alter[-2..2]`, `octave[-1..9]`, `midi[0..127]`.
  /// Nunca retorna `C4` por defecto.
  static SpelledPitch parse(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw InvalidPitchFormatException('Empty pitch string.', input: input);
    }

    final lower = trimmed.toLowerCase();
    if (trimmed == '--' || lower == 'rest' || lower == 'silencio') {
      throw InvalidPitchFormatException(
        'Rest marker "$input" is not a pitched note.',
        input: input,
      );
    }

    final parsed = switch (notation) {
      PitchNotation.spn => _tryParseSpn(
        trimmed,
        rawInput: input,
        defaultOctave: defaultOctave,
      ),
      PitchNotation.solfege => _tryParseSolfege(
        trimmed,
        rawInput: input,
        defaultOctave: defaultOctave,
      ),
      PitchNotation.german => _tryParseGerman(
        trimmed,
        rawInput: input,
        defaultOctave: defaultOctave,
      ),
      PitchNotation.auto =>
        _tryParseSolfege(
              trimmed,
              rawInput: input,
              defaultOctave: defaultOctave,
            ) ??
            _tryParseSpn(
              trimmed,
              rawInput: input,
              defaultOctave: defaultOctave,
            ) ??
            _tryParseGerman(
              trimmed,
              rawInput: input,
              defaultOctave: defaultOctave,
            ),
    };

    if (parsed == null) {
      throw InvalidPitchFormatException(
        'Invalid pitch notation "$input" for mode ${notation.name}.',
        input: input,
      );
    }

    return parsed;
  }

  /// Parsea de forma segura retornando `null` ante entrada invalida o silencio.
  static SpelledPitch? tryParse(
    String input, {
    PitchNotation notation = PitchNotation.auto,
    int? defaultOctave = 4,
  }) {
    try {
      return parse(input, notation: notation, defaultOctave: defaultOctave);
    } on InvalidPitchFormatException {
      return null;
    }
  }

  static SpelledPitch? _tryParseSolfege(
    String trimmed, {
    required String rawInput,
    required int? defaultOctave,
  }) {
    final upper = trimmed.toUpperCase();
    for (final entry in _solfegePrefixes.entries) {
      if (upper.startsWith(entry.key)) {
        final suffix = trimmed.substring(entry.key.length);
        return _parseAccidentalAndOctave(
          step: entry.value,
          suffix: suffix,
          rawInput: rawInput,
          defaultOctave: defaultOctave,
        );
      }
    }
    return null;
  }

  static SpelledPitch? _tryParseSpn(
    String trimmed, {
    required String rawInput,
    required int? defaultOctave,
  }) {
    final firstUpper = trimmed[0].toUpperCase();
    PitchStep? step;
    for (final candidate in PitchStep.values) {
      if (candidate.letter == firstUpper) {
        step = candidate;
        break;
      }
    }
    if (step == null) return null;

    final suffix = trimmed.substring(1);
    return _parseAccidentalAndOctave(
      step: step,
      suffix: suffix,
      rawInput: rawInput,
      defaultOctave: defaultOctave,
    );
  }

  static SpelledPitch? _tryParseGerman(
    String trimmed, {
    required String rawInput,
    required int? defaultOctave,
  }) {
    final upper = trimmed.toUpperCase();
    for (final entry in _germanTokens) {
      if (upper.startsWith(entry.token)) {
        final octavePart = trimmed.substring(entry.token.length);
        final octave = _parseStrictOctave(
          octavePart,
          rawInput: rawInput,
          defaultOctave: defaultOctave,
        );
        if (octave == null) return null;
        return _constructValidated(
          step: entry.step,
          alter: entry.alter,
          octave: octave,
          rawInput: rawInput,
        );
      }
    }
    return null;
  }

  static SpelledPitch? _parseAccidentalAndOctave({
    required PitchStep step,
    required String suffix,
    required String rawInput,
    required int? defaultOctave,
  }) {
    final normalized = suffix
        .replaceAll('♯', '#')
        .replaceAll('♭', 'b')
        .replaceAll('𝄪', 'x')
        .replaceAll('𝄫', 'bb');

    int cursor = 0;
    int sharpCount = 0;
    int flatCount = 0;
    bool hasNatural = false;

    while (cursor < normalized.length) {
      final ch = normalized[cursor];
      if (ch == '#') {
        sharpCount++;
        cursor++;
      } else if (ch == 'x' || ch == 'X') {
        sharpCount += 2;
        cursor++;
      } else if (ch == 'b' || ch == 'B') {
        flatCount++;
        cursor++;
      } else if (ch == '♮') {
        hasNatural = true;
        cursor++;
      } else {
        break;
      }
    }

    if ((sharpCount > 0 && flatCount > 0) ||
        (hasNatural && (sharpCount > 0 || flatCount > 0))) {
      throw InvalidPitchFormatException(
        'Conflicting accidentals in "$rawInput".',
        input: rawInput,
      );
    }

    final alter = sharpCount > 0 ? sharpCount : -flatCount;
    if (alter < minAlter || alter > maxAlter) {
      throw InvalidPitchFormatException(
        'Accidental alteration $alter out of allowed range [$minAlter, $maxAlter] in "$rawInput".',
        input: rawInput,
      );
    }

    final octaveSegment = normalized.substring(cursor);
    final octave = _parseStrictOctave(
      octaveSegment,
      rawInput: rawInput,
      defaultOctave: defaultOctave,
    );
    if (octave == null) return null;

    return _constructValidated(
      step: step,
      alter: alter,
      octave: octave,
      rawInput: rawInput,
    );
  }

  static int? _parseStrictOctave(
    String segment, {
    required String rawInput,
    required int? defaultOctave,
  }) {
    if (segment.isEmpty) {
      if (defaultOctave == null) {
        throw InvalidPitchFormatException(
          'Missing octave in "$rawInput".',
          input: rawInput,
        );
      }
      return defaultOctave;
    }
    if (!_strictIntegerRegex.hasMatch(segment)) {
      return null;
    }
    final octave = int.tryParse(segment);
    if (octave == null || octave < minOctave || octave > maxOctave) {
      throw InvalidPitchFormatException(
        'Octave "$segment" out of allowed range [$minOctave, $maxOctave] in "$rawInput".',
        input: rawInput,
      );
    }
    return octave;
  }

  static SpelledPitch _constructValidated({
    required PitchStep step,
    required int alter,
    required int octave,
    required String rawInput,
  }) {
    try {
      return SpelledPitch(step, alter, octave);
    } on RangeError catch (err) {
      throw InvalidPitchFormatException(
        'Pitch "$rawInput" is out of valid MIDI range [0, 127]: ${err.message}',
        input: rawInput,
      );
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SpelledPitch &&
        other.step == step &&
        other.alter == alter &&
        other.octave == octave;
  }

  @override
  int get hashCode => Object.hash(step, alter, octave);

  @override
  String toString() => 'SpelledPitch($spn)';
}
