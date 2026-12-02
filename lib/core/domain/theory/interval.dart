import 'pitch_step.dart';
import 'spelled_pitch.dart';

/// Calidad canonica de un intervalo musical en notacion tonal.
enum IntervalQuality {
  doublyDiminished('dd'),
  diminished('d'),
  minor('m'),
  perfect('P'),
  major('M'),
  augmented('A'),
  doublyAugmented('AA');

  /// Codigo abreviado estandar (`dd`, `d`, `m`, `P`, `M`, `A`, `AA`).
  final String code;

  const IntervalQuality(this.code);
}

/// Entidad de valor inmutable que representa un intervalo musical dirigido
/// mediante su desplazamiento diatonico ([diatonicSteps]) y su distancia
/// cromatica en semitonos 12-EDO ([semitones]).
///
/// Forma un grupo abeliano sobre $\mathbb{Z} \times \mathbb{Z}$ bajo suma,
/// resta e inversion de direccion, preservando ortografia exacta al transponer
/// [SpelledPitch].
///
/// Pure Dart: cero dependencias de Flutter, UI, `dart:io` o plugins externos.
class Interval {
  /// Semitonos esperados de referencia mayor/justa para grados simples `0..6`.
  static const List<int> _baselineSemitones = <int>[0, 2, 4, 5, 7, 9, 11];

  static const Interval unison = Interval(0, 0);
  static const Interval augmentedUnison = Interval(0, 1);
  static const Interval minorSecond = Interval(1, 1);
  static const Interval majorSecond = Interval(1, 2);
  static const Interval minorThird = Interval(2, 3);
  static const Interval majorThird = Interval(2, 4);
  static const Interval perfectFourth = Interval(3, 5);
  static const Interval augmentedFourth = Interval(3, 6);
  static const Interval diminishedFifth = Interval(4, 6);
  static const Interval perfectFifth = Interval(4, 7);
  static const Interval minorSixth = Interval(5, 8);
  static const Interval majorSixth = Interval(5, 9);
  static const Interval minorSeventh = Interval(6, 10);
  static const Interval majorSeventh = Interval(6, 11);
  static const Interval octave = Interval(7, 12);

  /// Desplazamiento en pasos diatonicos (0 = unisono, 1 = segunda, ..., 7 = octava;
  /// negativo para intervalos descendentes).
  final int diatonicSteps;

  /// Desplazamiento cromatico en semitonos 12-EDO (negativo para descendentes).
  final int semitones;

  const Interval(this.diatonicSteps, this.semitones);

  /// Construye un [Interval] a partir de su [quality] y su numero diatonico
  /// con signo (`number != 0`, ej. `1` = unisono, `3` = tercera, `-5` = quinta descendente).
  factory Interval.fromQuality(IntervalQuality quality, int number) {
    if (number == 0) {
      throw ArgumentError.value(
        number,
        'number',
        'Interval diatonic number cannot be 0.',
      );
    }

    final sign = number < 0 ? -1 : 1;
    final unsignedSteps = number.abs() - 1;
    final octaves = unsignedSteps ~/ 7;
    final simple = unsignedSteps % 7;
    final isPerfectClass = _isPerfectSimpleStep(simple);

    final int delta;
    if (isPerfectClass) {
      delta = switch (quality) {
        IntervalQuality.doublyDiminished => -2,
        IntervalQuality.diminished => -1,
        IntervalQuality.perfect => 0,
        IntervalQuality.augmented => 1,
        IntervalQuality.doublyAugmented => 2,
        IntervalQuality.minor || IntervalQuality.major => throw ArgumentError(
          'Quality "${quality.code}" is invalid for perfect-class interval number $number.',
        ),
      };
    } else {
      delta = switch (quality) {
        IntervalQuality.doublyDiminished => -3,
        IntervalQuality.diminished => -2,
        IntervalQuality.minor => -1,
        IntervalQuality.major => 0,
        IntervalQuality.augmented => 1,
        IntervalQuality.doublyAugmented => 2,
        IntervalQuality.perfect => throw ArgumentError(
          'Quality "P" is invalid for imperfect-class interval number $number.',
        ),
      };
    }

    final unsignedSemitones = octaves * 12 + _baselineSemitones[simple] + delta;
    return Interval(sign * unsignedSteps, sign * unsignedSemitones);
  }

  /// Calcula el intervalo dirigido exacto desde [from] hasta [to].
  factory Interval.between(SpelledPitch from, SpelledPitch to) {
    return Interval(to.diatonicStep - from.diatonicStep, to.midi - from.midi);
  }

  static final RegExp _parseRegex = RegExp(r'^([+-]?)(AA|dd|[PMmAd])(\d+)$');

  /// Parsea una especificacion textual de intervalo (ej. `'P5'`, `'M3'`, `'-m2'`, `'AA4'`, `'dd7'`).
  factory Interval.parse(String input) {
    final trimmed = input.trim();
    final match = _parseRegex.firstMatch(trimmed);
    if (match == null) {
      throw FormatException('Invalid interval string "$input".', input);
    }
    final signStr = match.group(1)!;
    final qualityStr = match.group(2)!;
    final numberStr = match.group(3)!;

    final number = int.tryParse(numberStr);
    if (number == null || number <= 0) {
      throw FormatException('Invalid interval number in "$input".', input);
    }

    final quality = IntervalQuality.values.firstWhere(
      (q) => q.code == qualityStr,
    );
    final signedNumber = signStr == '-' ? -number : number;
    try {
      return Interval.fromQuality(quality, signedNumber);
    } on ArgumentError catch (err) {
      throw FormatException('Invalid interval "$input": ${err.message}', input);
    }
  }

  /// Variante segura de [Interval.parse] que retorna `null` ante entrada invalida.
  static Interval? tryParse(String input) {
    try {
      return Interval.parse(input);
    } on FormatException {
      return null;
    }
  }

  static bool _isPerfectSimpleStep(int simpleStep) =>
      simpleStep == 0 || simpleStep == 3 || simpleStep == 4;

  static int _floorDiv(int a, int b) {
    final q = a ~/ b;
    final r = a % b;
    if (r != 0 && ((a < 0) != (b < 0))) {
      return q - 1;
    }
    return q;
  }

  /// Indica si el intervalo es descendente.
  bool get isDescending =>
      diatonicSteps < 0 || (diatonicSteps == 0 && semitones < 0);

  /// Indica si el intervalo es estrictamente ascendente.
  bool get isAscending =>
      diatonicSteps > 0 || (diatonicSteps == 0 && semitones > 0);

  /// Indica si representa el unisono justo (`P1`).
  bool get isUnison => diatonicSteps == 0 && semitones == 0;

  /// Indica si supera una octava diatonica simple.
  bool get isCompound => diatonicSteps.abs() > 7;

  /// Numero diatonico absoluto (`1` para unisono, `2` para segunda, etc.).
  int get unsignedNumber => diatonicSteps.abs() + 1;

  /// Numero diatonico con signo (`1` para unisono, `-5` para quinta descendente).
  int get diatonicNumber => isDescending ? -unsignedNumber : unsignedNumber;

  /// Calidad intervalar dentro de `{dd, d, m, P, M, A, AA}`, o `null` si excede
  /// el rango doblemente aumentado/disminuido.
  IntervalQuality? get qualityOrNull {
    final unsignedSteps = diatonicSteps.abs();
    final unsignedSemitones = isDescending ? -semitones : semitones;
    final octaves = unsignedSteps ~/ 7;
    final simple = unsignedSteps % 7;
    final expected = octaves * 12 + _baselineSemitones[simple];
    final delta = unsignedSemitones - expected;

    if (_isPerfectSimpleStep(simple)) {
      return switch (delta) {
        -2 => IntervalQuality.doublyDiminished,
        -1 => IntervalQuality.diminished,
        0 => IntervalQuality.perfect,
        1 => IntervalQuality.augmented,
        2 => IntervalQuality.doublyAugmented,
        _ => null,
      };
    }

    return switch (delta) {
      -3 => IntervalQuality.doublyDiminished,
      -2 => IntervalQuality.diminished,
      -1 => IntervalQuality.minor,
      0 => IntervalQuality.major,
      1 => IntervalQuality.augmented,
      2 => IntervalQuality.doublyAugmented,
      _ => null,
    };
  }

  /// Calidad intervalar (`P`, `M`, `m`, `A`, `d`, `AA`, `dd`).
  /// Lanza [RangeError] si la alteracion cromatica excede el rango doblemente alterado.
  IntervalQuality get quality {
    final resolved = qualityOrNull;
    if (resolved == null) {
      throw RangeError(
        'Interval($diatonicSteps, $semitones) exceeds doubly augmented/diminished quality range.',
      );
    }
    return resolved;
  }

  /// Notacion compacta (ej. `'P5'`, `'M3'`, `'-m2'`, `'AA4'`, `'dd7'`).
  String get shortName {
    final prefix = isDescending ? '-' : '';
    return '$prefix${quality.code}$unsignedNumber';
  }

  /// Inversion armonica dentro del menor multiplo de octava envolvente:
  /// $$m = \max\left(1, \left\lceil \frac{|d|}{7} \right\rceil\right), \quad \text{inv}(u_d, u_s) = (7m - u_d, 12m - u_s)$$
  Interval inverted() {
    if (isDescending) {
      return -(-this).inverted();
    }
    final octaves = diatonicSteps == 0 ? 1 : (diatonicSteps + 6) ~/ 7;
    return Interval(octaves * 7 - diatonicSteps, octaves * 12 - semitones);
  }

  /// Alias de [inverted].
  Interval get inverse => inverted();

  /// Suma vectorial de intervalos.
  Interval operator +(Interval other) => Interval(
    diatonicSteps + other.diatonicSteps,
    semitones + other.semitones,
  );

  /// Resta vectorial de intervalos.
  Interval operator -(Interval other) => Interval(
    diatonicSteps - other.diatonicSteps,
    semitones - other.semitones,
  );

  /// Invierte la direccion del intervalo (ascendente <-> descendente).
  Interval operator -() => Interval(-diatonicSteps, -semitones);

  /// Transpone [pitch] conservando la ortografia diatonica exacta:
  /// $$d_{\text{target}} = \text{diatonicStep}(p) + \Delta d, \quad o_{\text{target}} = \left\lfloor \frac{d_{\text{target}}}{7} \right\rfloor$$
  /// $$\text{letter}_{\text{target}} = d_{\text{target}} \bmod 7, \quad \text{alter}_{\text{target}} = (\text{midi}(p) + \Delta s) - ((o_{\text{target}} + 1) \cdot 12 + s(\text{letter}_{\text{target}}))$$
  SpelledPitch transpose(SpelledPitch pitch) {
    final targetDiatonic = pitch.diatonicStep + diatonicSteps;
    final targetOctave = _floorDiv(targetDiatonic, 7);
    final targetStep = PitchStep.fromDiatonicIndex(targetDiatonic);
    final targetMidi = pitch.midi + semitones;
    final naturalMidi = (targetOctave + 1) * 12 + targetStep.naturalSemitone;
    final targetAlter = targetMidi - naturalMidi;
    return SpelledPitch(targetStep, targetAlter, targetOctave);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Interval &&
        other.diatonicSteps == diatonicSteps &&
        other.semitones == semitones;
  }

  @override
  int get hashCode => Object.hash(diatonicSteps, semitones);

  @override
  String toString() => 'Interval($diatonicSteps, $semitones)';
}

/// Extension conveniente para transponer un [SpelledPitch] por un [Interval].
extension SpelledPitchIntervalExtension on SpelledPitch {
  /// Transpone esta altura por [interval] preservando ortografia diatonica.
  SpelledPitch transpose(Interval interval) => interval.transpose(this);
}
