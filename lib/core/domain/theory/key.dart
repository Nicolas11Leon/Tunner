import 'interval.dart';
import 'key_mode.dart';
import 'pitch_step.dart';
import 'spelled_pitch.dart';

/// Entidad de valor inmutable que representa una tonalidad musical definida por
/// su tonica deletreada ([tonic]) y su modo ([mode]).
///
/// Calcula la armadura (`fifths`) de forma puramente algebraica mediante la linea
/// de quintas y deletrea alturas cromaticas o diatonicas (`spell`, `spellMidi`)
/// respetando el contexto tonal sin tablas fijas de sostenidos.
///
/// Pure Dart: cero dependencias de Flutter, UI, `dart:io` o plugins externos.
class Key {
  /// Tonica de la tonalidad.
  final SpelledPitch tonic;

  /// Modo de la tonalidad (7 modos diatonicos + menor armonica + menor melodica).
  final KeyMode mode;

  const Key(this.tonic, [this.mode = KeyMode.major]);

  /// Construye una tonalidad desde letra natural (`'C'..'B'`), alteracion y modo.
  factory Key.fromParts({
    required String step,
    int alter = 0,
    KeyMode mode = KeyMode.major,
    int octave = 4,
  }) {
    return Key(
      SpelledPitch.fromParts(step: step, alter: alter, octave: octave),
      mode,
    );
  }

  /// Construye una tonalidad de forma algebraica a partir de la armadura [fifths]
  /// y el [mode], invirtiendo:
  /// $$q = \text{fifths} - \Delta_5(\text{mode}), \quad \text{alter} = \left\lfloor \frac{q + 1}{7} \right\rfloor$$
  factory Key.fromFifths(
    int fifths, [
    KeyMode mode = KeyMode.major,
    int octave = 4,
  ]) {
    final q = fifths - mode.fifthsOffset;
    final alter = _floorDiv(q + 1, 7);
    final remainder = _floorMod(q + 1, 7) - 1;
    final step = _stepFromNaturalFifths(remainder);
    return Key(SpelledPitch(step, alter, octave), mode);
  }

  /// Parsea una cadena de tonalidad (ej. `'Cb major'`, `'F# major'`, `'G# harmonic minor'`,
  /// `'D dorian'`, `'Am'`, `'Bb'`).
  factory Key.parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw FormatException('Empty key string.', input);
    }

    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      final token = parts.first;
      if (token.length >= 2 && token.endsWith('m') && !token.endsWith('dim')) {
        final tonicPart = token.substring(0, token.length - 1);
        final tonic = SpelledPitch.tryParse(tonicPart);
        if (tonic != null) {
          return Key(tonic, KeyMode.minor);
        }
      }
      final tonic = SpelledPitch.parse(token);
      return Key(tonic, KeyMode.major);
    }

    final tonic = SpelledPitch.parse(parts.first);
    final modeToken = parts
        .sublist(1)
        .join(' ')
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
    final mode = _parseMode(modeToken);
    if (mode == null) {
      throw FormatException('Unknown key mode in "$input".', input);
    }
    return Key(tonic, mode);
  }

  /// Variante segura de [Key.parse] que retorna `null` si la entrada es invalida.
  static Key? tryParse(String input) {
    try {
      return Key.parse(input);
    } on FormatException {
      return null;
    }
  }

  static KeyMode? _parseMode(String normalized) => switch (normalized) {
    'major' || 'maj' || 'ionian' => KeyMode.major,
    'minor' || 'min' || 'aeolian' || 'natural minor' => KeyMode.minor,
    'dorian' => KeyMode.dorian,
    'phrygian' => KeyMode.phrygian,
    'lydian' => KeyMode.lydian,
    'mixolydian' => KeyMode.mixolydian,
    'locrian' => KeyMode.locrian,
    'harmonic minor' || 'harmonicminor' => KeyMode.harmonicMinor,
    'melodic minor' || 'melodicminor' => KeyMode.melodicMinor,
    _ => null,
  };

  /// Coordenada natural en la linea de quintas:
  /// $\text{F}=-1,\; \text{C}=0,\; \text{G}=1,\; \text{D}=2,\; \text{A}=3,\; \text{E}=4,\; \text{B}=5$.
  static int _naturalFifths(PitchStep step) => switch (step) {
    PitchStep.f => -1,
    PitchStep.c => 0,
    PitchStep.g => 1,
    PitchStep.d => 2,
    PitchStep.a => 3,
    PitchStep.e => 4,
    PitchStep.b => 5,
  };

  static PitchStep _stepFromNaturalFifths(int q) => switch (q) {
    -1 => PitchStep.f,
    0 => PitchStep.c,
    1 => PitchStep.g,
    2 => PitchStep.d,
    3 => PitchStep.a,
    4 => PitchStep.e,
    5 => PitchStep.b,
    _ => throw StateError('Invalid natural fifths coordinate $q'),
  };

  static int _lineOfFifthsCoordinate(PitchStep step, int alter) =>
      _naturalFifths(step) + 7 * alter;

  static int _floorDiv(int a, int b) {
    final q = a ~/ b;
    final r = a % b;
    if (r != 0 && ((a < 0) != (b < 0))) {
      return q - 1;
    }
    return q;
  }

  static int _floorMod(int a, int b) => ((a % b) + b) % b;

  /// Numero de sostenidos (`> 0`) o bemoles (`< 0`) de la armadura de clave.
  ///
  /// Formula algebraica:
  /// $$\text{fifths} = \text{naturalFifths}(\text{tonic.step}) + 7 \cdot \text{tonic.alter} + \Delta_5(\text{mode})$$
  int get fifths =>
      _lineOfFifthsCoordinate(tonic.step, tonic.alter) + mode.fifthsOffset;

  /// Nombre teorico sin octava de la tonica (ej. `'Cb'`, `'F#'`, `'G#'`).
  String get tonicName => '${tonic.step.letter}${tonic.accidentalSymbol}';

  /// Transpone la tonalidad por [interval] preservando su modo.
  Key transpose(Interval interval) {
    final canonicalTonic = SpelledPitch(tonic.step, tonic.alter, 4);
    final transposedCanonical = interval.transpose(canonicalTonic);

    // Intenta preservar la octava original si el resultado permanece en MIDI [0, 127].
    final candidateMidi =
        (tonic.octave + 1) * 12 +
        transposedCanonical.step.naturalSemitone +
        transposedCanonical.alter;
    final targetOctave =
        (candidateMidi >= SpelledPitch.minMidi &&
            candidateMidi <= SpelledPitch.maxMidi)
        ? tonic.octave
        : 4;

    return Key(
      SpelledPitch(
        transposedCanonical.step,
        transposedCanonical.alter,
        targetOctave,
      ),
      mode,
    );
  }

  /// Calcula los 7 grados diatonicos de esta tonalidad usando:
  /// $$\text{letter} = (\text{tonicLetter} + d) \bmod 7, \quad \text{alter} = \text{semitones} - \text{semitonosNaturales}(\text{letter})$$
  List<({PitchStep step, int alter, int pitchClass})> _diatonicSpellings() {
    final tonicLetter = tonic.step.diatonicIndex;
    final tonicPc = tonic.pitchClass;
    final offsets = mode.semitoneOffsets;

    return List<({PitchStep step, int alter, int pitchClass})>.generate(7, (
      degree,
    ) {
      final step = PitchStep.fromDiatonicIndex(tonicLetter + degree);
      final targetPc = (tonicPc + offsets[degree]) % 12;
      var alter = ((targetPc - step.naturalSemitone) % 12 + 12) % 12;
      if (alter > 6) {
        alter -= 12;
      }
      return (step: step, alter: alter, pitchClass: targetPc);
    }, growable: false);
  }

  /// Deletrea una clase de altura cromatica [pitchClass] (`0..11`) respetando el
  /// contexto tonal de esta [Key], priorizando los 7 grados diatonicos/modales
  /// de la tonalidad y resolviendo notas cromaticas por proximidad en la linea de quintas.
  SpelledPitch spell(int pitchClass, {int octave = 4}) {
    final pc = _floorMod(pitchClass, 12);

    // 1. Coincidencia exacta con un grado propio de la escala/modo.
    for (final degree in _diatonicSpellings()) {
      if (degree.pitchClass == pc) {
        return _constructBoundedPitch(degree.step, degree.alter, octave);
      }
    }

    // 2. Nota cromatica externa: seleccion por cercania al centro tonal en linea de quintas.
    final centerFifths = fifths + 2;
    PitchStep? bestStep;
    int bestAlter = 0;
    int bestFifthsDistance = 1 << 30;
    int bestAlterAbs = 1 << 30;
    int bestSignPenalty = 1 << 30;

    for (final step in PitchStep.values) {
      for (
        int alter = SpelledPitch.minAlter;
        alter <= SpelledPitch.maxAlter;
        alter++
      ) {
        final candidatePc = _floorMod(step.naturalSemitone + alter, 12);
        if (candidatePc != pc) continue;

        final q = _lineOfFifthsCoordinate(step, alter);
        final fifthsDistance = (q - centerFifths).abs();
        final alterAbs = alter.abs();
        final signPenalty = fifths < 0
            ? (alter < 0 ? 0 : 1)
            : (alter > 0 ? 0 : 1);

        final isBetter =
            fifthsDistance < bestFifthsDistance ||
            (fifthsDistance == bestFifthsDistance && alterAbs < bestAlterAbs) ||
            (fifthsDistance == bestFifthsDistance &&
                alterAbs == bestAlterAbs &&
                signPenalty < bestSignPenalty);

        if (isBetter) {
          bestStep = step;
          bestAlter = alter;
          bestFifthsDistance = fifthsDistance;
          bestAlterAbs = alterAbs;
          bestSignPenalty = signPenalty;
        }
      }
    }

    return _constructBoundedPitch(bestStep!, bestAlter, octave);
  }

  /// Deletrea un numero [midi] (`0..127`) preservando su altura exacta dentro del
  /// contexto tonal (ej. MIDI `71` -> `Cb5` en `Cb` mayor; MIDI `65` -> `E#4` en `F#` mayor).
  SpelledPitch spellMidi(int midi) {
    RangeError.checkValueInInterval(
      midi,
      SpelledPitch.minMidi,
      SpelledPitch.maxMidi,
      'midi',
    );
    final spelled = spell(midi % 12);
    final octave =
        _floorDiv(midi - spelled.step.naturalSemitone - spelled.alter, 12) - 1;
    return SpelledPitch(spelled.step, spelled.alter, octave);
  }

  static SpelledPitch _constructBoundedPitch(
    PitchStep step,
    int alter,
    int octave,
  ) {
    var resolvedOctave = octave.clamp(
      SpelledPitch.minOctave,
      SpelledPitch.maxOctave,
    );
    final computedMidi =
        (resolvedOctave + 1) * 12 + step.naturalSemitone + alter;
    if (computedMidi < SpelledPitch.minMidi) {
      resolvedOctave++;
    } else if (computedMidi > SpelledPitch.maxMidi) {
      resolvedOctave--;
    }
    return SpelledPitch(step, alter, resolvedOctave);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Key &&
        other.tonic.step == tonic.step &&
        other.tonic.alter == tonic.alter &&
        other.mode == mode;
  }

  @override
  int get hashCode => Object.hash(tonic.step, tonic.alter, mode);

  @override
  String toString() => 'Key($tonicName ${mode.name})';
}
