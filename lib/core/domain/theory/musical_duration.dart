import 'timing_constants.dart';

/// Figuras ritmicas base expresadas como fraccion de una redonda ($1/d$).
enum NoteDurationBase {
  whole(1, 'whole'),
  half(2, 'half'),
  quarter(4, 'quarter'),
  eighth(8, 'eighth'),
  sixteenth(16, '16th'),
  thirtySecond(32, '32nd'),
  sixtyFourth(64, '64th'),
  oneHundredTwentyEighth(128, '128th');

  /// Denominador metrico de la figura (1 para redonda, 4 para negra, 32 para fusa, etc.).
  final int denominator;

  /// Denominacion canonica MusicXML del tipo de figura.
  final String musicXmlType;

  const NoteDurationBase(this.denominator, this.musicXmlType);

  /// Ticks base sin puntillo ni tupla en resolucion [ppq]:
  /// $$\text{baseTicks}(d) = \frac{4 \cdot \text{PPQ}}{d}$$
  int get baseTicks => (4 * ppq) ~/ denominator;

  /// Resuelve la figura base correspondiente a un denominador potencia de 2.
  static NoteDurationBase fromDenominator(int denominator) {
    for (final value in values) {
      if (value.denominator == denominator) return value;
    }
    throw ArgumentError.value(
      denominator,
      'denominator',
      'Denominador ritmico no soportado; se esperaba uno de {1, 2, 4, 8, 16, 32, 64, 128}.',
    );
  }
}

/// Razon racional de un grupo irregular (tupla) donde [actualNotes] figuras
/// ocupan el espacio metrico de [normalNotes] figuras del mismo valor nominal.
class TupletRatio {
  final int actualNotes;
  final int normalNotes;

  const TupletRatio.raw(this.actualNotes, this.normalNotes)
    : assert(actualNotes > 0),
      assert(normalNotes > 0);

  factory TupletRatio(int actualNotes, int normalNotes) {
    if (actualNotes <= 0) {
      throw ArgumentError.value(
        actualNotes,
        'actualNotes',
        'actualNotes debe ser mayor que cero.',
      );
    }
    if (normalNotes <= 0) {
      throw ArgumentError.value(
        normalNotes,
        'normalNotes',
        'normalNotes debe ser mayor que cero.',
      );
    }
    return TupletRatio.raw(actualNotes, normalNotes);
  }

  /// Tresillo estandar (3 notas en el tiempo de 2).
  static const TupletRatio triplet = TupletRatio.raw(3, 2);

  /// Dosillo estandar (2 notas en el tiempo de 3 en compas compuesto).
  static const TupletRatio duplet = TupletRatio.raw(2, 3);

  /// Quintillo estandar (5 notas en el tiempo de 4).
  static const TupletRatio quintuplet = TupletRatio.raw(5, 4);

  /// Seisillo estandar (6 notas en el tiempo de 4).
  static const TupletRatio sextuplet = TupletRatio.raw(6, 4);

  /// Septillo estandar (7 notas en el tiempo de 4).
  static const TupletRatio septuplet = TupletRatio.raw(7, 4);

  double get factor => normalNotes / actualNotes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'actualNotes': actualNotes,
    'normalNotes': normalNotes,
  };

  factory TupletRatio.fromJson(Map<String, dynamic> json) {
    return TupletRatio(
      (json['actualNotes'] as num?)?.toInt() ?? 3,
      (json['normalNotes'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  String toString() => '$actualNotes:$normalNotes';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TupletRatio &&
          runtimeType == other.runtimeType &&
          actualNotes == other.actualNotes &&
          normalNotes == other.normalNotes;

  @override
  int get hashCode => Object.hash(actualNotes, normalNotes);
}

/// Valor de duracion musical inmutable con figura base, puntillos `[0..2]` y tupla opcional.
///
/// Formula canonica en ticks (AGENTS §5.3):
/// $$\text{dottedTicks} = \text{baseTicks} \cdot \frac{2^{\text{dots}+1} - 1}{2^{\text{dots}}}$$
/// $$\text{ticks} = \text{dottedTicks} \cdot \frac{n_{\text{normal}}}{n_{\text{actual}}}$$
class MusicalDuration {
  static const int maxDots = 2;

  final NoteDurationBase base;
  final int dots;
  final TupletRatio? tuplet;

  const MusicalDuration.raw({required this.base, this.dots = 0, this.tuplet})
    : assert(dots >= 0 && dots <= maxDots);

  factory MusicalDuration({
    required NoteDurationBase base,
    int dots = 0,
    TupletRatio? tuplet,
  }) {
    if (dots < 0 || dots > maxDots) {
      throw RangeError.range(
        dots,
        0,
        maxDots,
        'dots',
        'El numero de puntillos debe estar en [0..2].',
      );
    }
    return MusicalDuration.raw(base: base, dots: dots, tuplet: tuplet);
  }

  factory MusicalDuration.fromDenominator(
    int denominator, {
    int dots = 0,
    TupletRatio? tuplet,
  }) {
    return MusicalDuration(
      base: NoteDurationBase.fromDenominator(denominator),
      dots: dots,
      tuplet: tuplet,
    );
  }

  static const MusicalDuration whole = MusicalDuration.raw(
    base: NoteDurationBase.whole,
  );
  static const MusicalDuration half = MusicalDuration.raw(
    base: NoteDurationBase.half,
  );
  static const MusicalDuration dottedHalf = MusicalDuration.raw(
    base: NoteDurationBase.half,
    dots: 1,
  );
  static const MusicalDuration quarter = MusicalDuration.raw(
    base: NoteDurationBase.quarter,
  );
  static const MusicalDuration dottedQuarter = MusicalDuration.raw(
    base: NoteDurationBase.quarter,
    dots: 1,
  );
  static const MusicalDuration eighth = MusicalDuration.raw(
    base: NoteDurationBase.eighth,
  );
  static const MusicalDuration sixteenth = MusicalDuration.raw(
    base: NoteDurationBase.sixteenth,
  );
  static const MusicalDuration thirtySecond = MusicalDuration.raw(
    base: NoteDurationBase.thirtySecond,
  );
  static const MusicalDuration sixtyFourth = MusicalDuration.raw(
    base: NoteDurationBase.sixtyFourth,
  );
  static const MusicalDuration oneHundredTwentyEighth = MusicalDuration.raw(
    base: NoteDurationBase.oneHundredTwentyEighth,
  );

  /// Ticks tras aplicar los puntillos `[0..2]` antes de la tupla.
  int get dottedTicks {
    final baseVal = base.baseTicks;
    switch (dots) {
      case 0:
        return baseVal;
      case 1:
        return baseVal + (baseVal ~/ 2);
      case 2:
        return baseVal + (baseVal ~/ 2) + (baseVal ~/ 4);
      default:
        throw StateError('Valor de dots fuera de rango: $dots');
    }
  }

  /// True si la duracion en ticks [ppq] es un entero exacto sin redondeo.
  bool get isExactTicks {
    final t = tuplet;
    if (t == null) return true;
    return (dottedTicks * t.normalNotes) % t.actualNotes == 0;
  }

  /// Duracion en ticks canonicos a [ppq] = 960.
  int get ticks {
    final t = tuplet;
    if (t == null) return dottedTicks;
    final num = dottedTicks * t.normalNotes;
    if (num % t.actualNotes == 0) {
      return num ~/ t.actualNotes;
    }
    return (num / t.actualNotes).round();
  }

  /// Fraccion racional exacta expresada en unidades de negra, irreducible por MCD.
  ({int numerator, int denominator}) get exactQuarterFraction {
    final t = tuplet;
    final rawNum = dottedTicks * (t?.normalNotes ?? 1);
    final rawDen = ppq * (t?.actualNotes ?? 1);
    final g = _gcd(rawNum, rawDen);
    return (numerator: rawNum ~/ g, denominator: rawDen ~/ g);
  }

  static int _gcd(int a, int b) {
    var x = a.abs();
    var y = b.abs();
    while (y != 0) {
      final t = x % y;
      x = y;
      y = t;
    }
    return x == 0 ? 1 : x;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'base': base.denominator,
    'dots': dots,
    if (tuplet != null) 'tuplet': tuplet!.toJson(),
  };

  factory MusicalDuration.fromJson(Map<String, dynamic> json) {
    final rawBase = (json['base'] as num?)?.toInt() ?? 4;
    final rawDots = (json['dots'] as num?)?.toInt() ?? 0;
    final rawTuplet = json['tuplet'];
    return MusicalDuration(
      base: NoteDurationBase.fromDenominator(rawBase),
      dots: rawDots,
      tuplet: rawTuplet is Map<String, dynamic>
          ? TupletRatio.fromJson(rawTuplet)
          : null,
    );
  }

  @override
  String toString() {
    final dotStr = '.' * dots;
    final tupletStr = tuplet == null ? '' : '($tuplet)';
    return '${base.musicXmlType}$dotStr$tupletStr[$ticks]';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MusicalDuration &&
          runtimeType == other.runtimeType &&
          base == other.base &&
          dots == other.dots &&
          tuplet == other.tuplet;

  @override
  int get hashCode => Object.hash(base, dots, tuplet);
}
