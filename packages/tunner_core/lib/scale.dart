import 'interval.dart';
import 'key.dart';
import 'key_mode.dart';
import 'pitch_step.dart';
import 'spelled_pitch.dart';

/// Entidad de valor inmutable que representa una escala musical heptatonica
/// construida sobre una [Key] o [SpelledPitch] tonica con deletreo diatonico estricto.
///
/// Para cada grado $d \in \{0..6\}$ con desplazamiento de semitonos $S_{\text{mode}}[d]$:
/// $$\text{letter} = (\text{tonicLetter} + d) \bmod 7$$
/// $$\text{alter} = \text{semitones} - \text{semitonosNaturales}(\text{letter})$$
/// con acarreo de octava continuo sobre `SpelledPitch`.
///
/// Pure Dart: cero dependencias de Flutter, UI, `dart:io` o plugins externos.
class Scale {
  /// Tonalidad base de la escala.
  final Key key;

  /// Octava cientifica de inicio de la tonica.
  final int baseOctave;

  /// Lista inmutable de los 7 grados de la escala en orden diatonico ascendente.
  final List<SpelledPitch> degrees;

  Scale._({required this.key, required this.baseOctave, required this.degrees});

  /// Construye una escala a partir de [key] y una [octave] inicial opcional
  /// (por defecto `key.tonic.octave`).
  factory Scale(Key key, {int? octave}) {
    final startOctave = octave ?? key.tonic.octave;
    final startTonic = SpelledPitch(
      key.tonic.step,
      key.tonic.alter,
      startOctave,
    );
    final offsets = key.mode.semitoneOffsets;
    final tonicDiatonic = startTonic.diatonicStep;
    final tonicMidi = startTonic.midi;

    final built = List<SpelledPitch>.generate(7, (degree) {
      final rawDiatonic = tonicDiatonic + degree;
      final degreeOctave = _floorDiv(rawDiatonic, 7);
      final step = PitchStep.fromDiatonicIndex(rawDiatonic);
      final targetMidi = tonicMidi + offsets[degree];
      final naturalMidi = (degreeOctave + 1) * 12 + step.naturalSemitone;
      final alter = targetMidi - naturalMidi;
      return SpelledPitch(step, alter, degreeOctave);
    }, growable: false);

    return Scale._(
      key: Key(startTonic, key.mode),
      baseOctave: startOctave,
      degrees: List<SpelledPitch>.unmodifiable(built),
    );
  }

  /// Construye una escala a partir de una [Key].
  factory Scale.fromKey(Key key, {int? octave}) => Scale(key, octave: octave);

  /// Construye una escala directamente sobre una [tonic] deletreada y su [mode].
  factory Scale.fromTonic(SpelledPitch tonic, [KeyMode mode = KeyMode.major]) =>
      Scale(Key(tonic, mode), octave: tonic.octave);

  /// Parsea una especificacion de escala (ej. `'Cb4 major'`, `'G#4 harmonic minor'`).
  factory Scale.parse(String input) => Scale(Key.parse(input));

  /// Variante segura de [Scale.parse] que retorna `null` ante entrada invalida.
  static Scale? tryParse(String input) {
    final parsedKey = Key.tryParse(input);
    return parsedKey == null ? null : Scale(parsedKey);
  }

  static int _floorDiv(int a, int b) {
    final q = a ~/ b;
    final r = a % b;
    if (r != 0 && ((a < 0) != (b < 0))) {
      return q - 1;
    }
    return q;
  }

  /// Tonica inicial de la escala en su octava base.
  SpelledPitch get tonic => degrees.first;

  /// Modo de la escala.
  KeyMode get mode => key.mode;

  /// Alias de [degrees].
  List<SpelledPitch> get pitches => degrees;

  /// Patron de semitonos respecto a la tonica.
  List<int> get semitoneSteps => key.mode.semitoneOffsets;

  /// Lista de los 7 intervalos desde la tonica hasta cada grado de la escala.
  List<Interval> get intervalsFromTonic => List<Interval>.unmodifiable(
    degrees.map((pitch) => Interval.between(tonic, pitch)),
  );

  /// Retorna la altura correspondiente al grado [degreeNumber] (`1`-based: `1` = tonica).
  /// Soporta grados compuestos (`>= 8`) sumando octavas diatonicas.
  SpelledPitch degree(int degreeNumber) {
    if (degreeNumber < 1) {
      throw RangeError.value(
        degreeNumber,
        'degreeNumber',
        'Scale degree must be >= 1.',
      );
    }
    final zeroBased = degreeNumber - 1;
    final octaveShift = zeroBased ~/ 7;
    final baseDegree = degrees[zeroBased % 7];
    if (octaveShift == 0) {
      return baseDegree;
    }
    return SpelledPitch(
      baseDegree.step,
      baseDegree.alter,
      baseDegree.octave + octaveShift,
    );
  }

  /// Genera la secuencia ascendente de la escala a lo largo de [octaves] octavas.
  List<SpelledPitch> ascending({
    int octaves = 1,
    bool includeOctaveTop = false,
  }) {
    if (octaves < 1) {
      throw RangeError.value(octaves, 'octaves', 'octaves must be >= 1.');
    }
    final count = octaves * 7 + (includeOctaveTop ? 1 : 0);
    return List<SpelledPitch>.unmodifiable(
      List<SpelledPitch>.generate(count, (i) => degree(i + 1)),
    );
  }

  /// Genera la secuencia descendente de la escala (usando menor natural descendente
  /// cuando [mode] es `KeyMode.melodicMinor`).
  List<SpelledPitch> descending({
    int octaves = 1,
    bool includeOctaveTop = true,
  }) {
    final source = mode == KeyMode.melodicMinor
        ? Scale.fromTonic(tonic, KeyMode.minor)
        : this;
    final up = source.ascending(
      octaves: octaves,
      includeOctaveTop: includeOctaveTop,
    );
    return List<SpelledPitch>.unmodifiable(up.reversed);
  }

  /// Indica si [pitch] coincide ortograficamente (`step` y `alter`) con algun
  /// grado de esta escala.
  bool containsPitch(SpelledPitch pitch) => degreeOf(pitch) != null;

  /// Indica si la clase de altura [pitchClass] (`0..11`) pertenece a la escala.
  bool containsPitchClass(int pitchClass) {
    final normalized = ((pitchClass % 12) + 12) % 12;
    return degrees.any((p) => p.pitchClass == normalized);
  }

  /// Retorna el numero de grado (`1..7`) si [pitch] coincide ortograficamente
  /// con un grado de la escala, o `null` en caso contrario.
  int? degreeOf(SpelledPitch pitch) {
    for (int i = 0; i < degrees.length; i++) {
      final deg = degrees[i];
      if (deg.step == pitch.step && deg.alter == pitch.alter) {
        return i + 1;
      }
    }
    return null;
  }

  /// Transpone la escala completa por [interval].
  Scale transpose(Interval interval) =>
      Scale.fromTonic(tonic.transpose(interval), mode);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Scale && other.key == key && other.baseOctave == baseOctave;
  }

  @override
  int get hashCode => Object.hash(key, baseOctave);

  @override
  String toString() => 'Scale(${key.tonicName} ${mode.name})';
}
