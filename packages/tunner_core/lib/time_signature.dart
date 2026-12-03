import 'musical_duration.dart';
import 'timing_constants.dart';

/// Signatura de compas musical inmutable en resolucion canonica [ppq] = 960.
///
/// Soporta:
/// - Compases simples (`2/4`, `3/4`, `4/4`, `5/4`, `2/2`, `4/32`).
/// - Compases compuestos con pulso explicito de negra con puntillo (`6/8`, `9/8`, `12/8`).
/// - Compases aditivos o irregulares (`3+2+2/8`, `2+2+3/8`, etc.).
///
/// Derivacion matematica de duracion total en ticks (AGENTS §5.3):
/// $$\text{totalTicks} = \frac{\left(\sum_i g_i\right) \cdot 4 \cdot \text{PPQ}}{D}$$
class TimeSignature {
  final int _simpleNumerator;
  final List<int>? _additiveGroups;
  final int denominator;
  final MusicalDuration? _explicitBeatDuration;

  const TimeSignature.raw(
    int numerator,
    this.denominator, {
    MusicalDuration? beatDuration,
  }) : _simpleNumerator = numerator,
       _additiveGroups = null,
       _explicitBeatDuration = beatDuration,
       assert(numerator > 0),
       assert(denominator > 0);

  const TimeSignature(
    int numerator,
    int denominator, {
    MusicalDuration? beatDuration,
  }) : this.raw(numerator, denominator, beatDuration: beatDuration);

  /// Construye un compas aditivo a partir de sus grupos de subdivisiones
  /// (ejemplo: `[3, 2, 2], 8` representa `3+2+2/8`).
  factory TimeSignature.additive(
    List<int> groups,
    int denominator, {
    MusicalDuration? beatDuration,
  }) {
    if (groups.isEmpty) {
      throw ArgumentError.value(
        groups,
        'groups',
        'Un compas aditivo requiere al menos un grupo positivo.',
      );
    }
    for (final g in groups) {
      if (g <= 0) {
        throw ArgumentError.value(
          g,
          'groups',
          'Cada grupo aditivo debe ser mayor que cero.',
        );
      }
    }
    _validateDenominator(denominator);
    if (groups.length == 1) {
      return TimeSignature.validated(
        groups.first,
        denominator,
        beatDuration: beatDuration,
      );
    }
    final sum = groups.fold<int>(0, (acc, v) => acc + v);
    return TimeSignature._additiveInternal(
      sum,
      List<int>.unmodifiable(groups),
      denominator,
      beatDuration,
    );
  }

  /// Constructor con validacion estricta en tiempo de ejecucion.
  factory TimeSignature.validated(
    int numerator,
    int denominator, {
    MusicalDuration? beatDuration,
  }) {
    if (numerator <= 0) {
      throw ArgumentError.value(
        numerator,
        'numerator',
        'El numerador debe ser mayor que cero.',
      );
    }
    _validateDenominator(denominator);
    return TimeSignature.raw(
      numerator,
      denominator,
      beatDuration: beatDuration,
    );
  }

  const TimeSignature._additiveInternal(
    this._simpleNumerator,
    this._additiveGroups,
    this.denominator,
    this._explicitBeatDuration,
  );

  /// Parsea representaciones textuales como `'4/4'`, `'6/8'`, `'4/32'` o `'3+2+2/8'`.
  factory TimeSignature.parse(String raw) {
    final trimmed = raw.trim();
    final slashIdx = trimmed.indexOf('/');
    if (slashIdx <= 0 || slashIdx >= trimmed.length - 1) {
      throw FormatException('Signatura de compas invalida: "$raw"');
    }
    final numPart = trimmed.substring(0, slashIdx).trim();
    final denPart = trimmed.substring(slashIdx + 1).trim();
    final den = int.tryParse(denPart);
    if (den == null || den <= 0) {
      throw FormatException('Denominador invalido en compas: "$raw"');
    }

    if (numPart.contains('+')) {
      final rawGroups = numPart.split('+');
      final groups = <int>[];
      for (final gStr in rawGroups) {
        final g = int.tryParse(gStr.trim());
        if (g == null || g <= 0) {
          throw FormatException('Grupo aditivo invalido en compas: "$raw"');
        }
        groups.add(g);
      }
      return TimeSignature.additive(groups, den);
    }

    final numVal = int.tryParse(numPart);
    if (numVal == null || numVal <= 0) {
      throw FormatException('Numerador invalido en compas: "$raw"');
    }
    return TimeSignature.validated(numVal, den);
  }

  static void _validateDenominator(int denominator) {
    final isPowerOfTwo =
        denominator > 0 && (denominator & (denominator - 1)) == 0;
    if (!isPowerOfTwo || denominator > 128) {
      throw ArgumentError.value(
        denominator,
        'denominator',
        'El denominador debe ser potencia de 2 en [1..128].',
      );
    }
  }

  static const TimeSignature commonTime44 = TimeSignature.raw(4, 4);
  static const TimeSignature waltzTime34 = TimeSignature.raw(3, 4);
  static const TimeSignature marchTime24 = TimeSignature.raw(2, 4);
  static const TimeSignature allaBreve22 = TimeSignature.raw(
    2,
    2,
    beatDuration: MusicalDuration.half,
  );
  static const TimeSignature compoundTime68 = TimeSignature.raw(
    6,
    8,
    beatDuration: MusicalDuration.dottedQuarter,
  );
  static const TimeSignature compoundTime98 = TimeSignature.raw(
    9,
    8,
    beatDuration: MusicalDuration.dottedQuarter,
  );
  static const TimeSignature compoundTime128 = TimeSignature.raw(
    12,
    8,
    beatDuration: MusicalDuration.dottedQuarter,
  );
  static const TimeSignature complexTime54 = TimeSignature.raw(5, 4);

  static const List<TimeSignature> standardSignatures = <TimeSignature>[
    commonTime44,
    waltzTime34,
    marchTime24,
    compoundTime68,
    compoundTime98,
    compoundTime128,
    complexTime54,
  ];

  /// Numerador total (para `3+2+2/8`, retorna `7`).
  int get numerator {
    final groups = _additiveGroups;
    if (groups == null) return _simpleNumerator;
    var sum = 0;
    for (final g in groups) {
      sum += g;
    }
    return sum;
  }

  /// Grupos metricos del compas (e.g. `[3, 2, 2]` en `3+2+2/8`, `[4]` en `4/4`).
  List<int> get numeratorGroups =>
      List<int>.unmodifiable(_additiveGroups ?? <int>[_simpleNumerator]);

  bool get isAdditive => _additiveGroups != null && _additiveGroups.length > 1;

  bool get isCompound =>
      !isAdditive && denominator == 8 && numerator >= 6 && numerator % 3 == 0;

  /// Duracion canonica de un pulso principal del compas.
  /// En compases compuestos (`6/8`, `9/8`, `12/8`) corresponde a negra con puntillo (`1440` ticks).
  MusicalDuration get beatDuration {
    if (_explicitBeatDuration != null) return _explicitBeatDuration;
    if (isCompound) return MusicalDuration.dottedQuarter;
    if (isAdditive) {
      return MusicalDuration.fromDenominator(denominator);
    }
    return MusicalDuration.fromDenominator(denominator);
  }

  /// Duracion total del compas en ticks [ppq] = 960.
  int get totalTicks => (numerator * 4 * ppq) ~/ denominator;

  /// Equivalente en la rejilla legacy de semicorcheas (`1/16`) sin truncar `16 ~/ den`.
  int get legacyTotalTicks16 => (numerator * 16) ~/ denominator;

  /// Duracion en ticks PPQ 960 de cada pulso o agrupacion del compas.
  ///
  /// - `4/4` -> `[960, 960, 960, 960]`
  /// - `6/8` -> `[1440, 1440]`
  /// - `3+2+2/8` -> `[1440, 960, 960]`
  List<int> get beatDurationsInTicks {
    final groups = _additiveGroups;
    if (groups != null && groups.length > 1) {
      return List<int>.unmodifiable(<int>[
        for (final g in groups) (g * 4 * ppq) ~/ denominator,
      ]);
    }
    final beatTicks = beatDuration.ticks;
    final total = totalTicks;
    if (beatTicks <= 0) return <int>[total];
    final count = total ~/ beatTicks;
    final remainder = total % beatTicks;
    if (remainder == 0 && count > 0) {
      return List<int>.unmodifiable(List<int>.filled(count, beatTicks));
    }
    final unitTicks = (4 * ppq) ~/ denominator;
    return List<int>.unmodifiable(List<int>.filled(numerator, unitTicks));
  }

  /// Offsets acumulados (en ticks PPQ 960 desde el inicio del compas) de cada pulso.
  List<int> get beatStartTicks {
    final durations = beatDurationsInTicks;
    final offsets = <int>[];
    var cursor = 0;
    for (final d in durations) {
      offsets.add(cursor);
      cursor += d;
    }
    return List<int>.unmodifiable(offsets);
  }

  /// Cantidad de pulsos principales por compas.
  int get beatCount => beatDurationsInTicks.length;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'signature': toString(),
    'numerator': numerator,
    'denominator': denominator,
    if (isAdditive) 'groups': numeratorGroups,
    if (_explicitBeatDuration != null)
      'beatDuration': _explicitBeatDuration.toJson(),
  };

  factory TimeSignature.fromJson(Map<String, dynamic> json) {
    final rawSig = json['signature'] as String?;
    final rawBeat = json['beatDuration'];
    final beatDur = rawBeat is Map<String, dynamic>
        ? MusicalDuration.fromJson(rawBeat)
        : null;
    final rawGroups = json['groups'];
    final den = (json['denominator'] as num?)?.toInt();
    if (rawGroups is List && rawGroups.isNotEmpty && den != null) {
      return TimeSignature.additive(
        rawGroups.map((e) => (e as num).toInt()).toList(),
        den,
        beatDuration: beatDur,
      );
    }
    if (rawSig != null && rawSig.isNotEmpty) {
      final parsed = TimeSignature.parse(rawSig);
      if (beatDur != null) {
        return parsed.isAdditive
            ? TimeSignature.additive(
                parsed.numeratorGroups,
                parsed.denominator,
                beatDuration: beatDur,
              )
            : TimeSignature.validated(
                parsed.numerator,
                parsed.denominator,
                beatDuration: beatDur,
              );
      }
      return parsed;
    }
    final numVal = (json['numerator'] as num?)?.toInt() ?? 4;
    return TimeSignature.validated(numVal, den ?? 4, beatDuration: beatDur);
  }

  @override
  String toString() {
    if (isAdditive) {
      return '${_additiveGroups!.join('+')}/$denominator';
    }
    return '$numerator/$denominator';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TimeSignature || runtimeType != other.runtimeType) {
      return false;
    }
    if (denominator != other.denominator ||
        numerator != other.numerator ||
        beatDuration != other.beatDuration) {
      return false;
    }
    final a = numeratorGroups;
    final b = other.numeratorGroups;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(denominator, beatDuration, Object.hashAll(numeratorGroups));
}
