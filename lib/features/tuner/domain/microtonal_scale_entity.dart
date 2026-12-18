import 'dart:convert';
import 'dart:math' as math;

/// A single scale degree inside a custom microtonal scale.
///
/// [centsFromRoot] is measured relative to the scale root (`0.0` cents)
/// within `[0.0, periodCents)`.
class MicrotonalDegree {
  final int index;
  final String label;
  final double centsFromRoot;

  const MicrotonalDegree({
    required this.index,
    required this.label,
    required this.centsFromRoot,
  });

  MicrotonalDegree copyWith({
    int? index,
    String? label,
    double? centsFromRoot,
  }) {
    return MicrotonalDegree(
      index: index ?? this.index,
      label: label ?? this.label,
      centsFromRoot: centsFromRoot ?? this.centsFromRoot,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'index': index,
    'label': label,
    'centsFromRoot': centsFromRoot,
  };

  factory MicrotonalDegree.fromJson(Map<String, dynamic> json) {
    final rawIndex = json['index'];
    final rawCents = json['centsFromRoot'];
    return MicrotonalDegree(
      index: rawIndex is num ? rawIndex.toInt() : 0,
      label: (json['label'] ?? '').toString(),
      centsFromRoot: rawCents is num ? rawCents.toDouble() : 0.0,
    );
  }
}

/// Immutable definition of a custom microtonal tuning scale with `12+`
/// divisions per octave (or arbitrary [periodCents]) and JSON serialization.
class MicrotonalScale {
  static const int minDivisionsPerOctave = 12;
  static const double standardOctaveCents = 1200.0;

  final String id;
  final String name;
  final String description;
  final double periodCents;
  final double a4RefHz;
  final List<MicrotonalDegree> degrees;

  const MicrotonalScale({
    required this.id,
    required this.name,
    this.description = '',
    this.periodCents = standardOctaveCents,
    this.a4RefHz = 440.0,
    required this.degrees,
  });

  int get divisionsPerOctave => degrees.length;

  /// Whether this scale satisfies the minimum 12-division microtonal contract
  /// with monotonic, finite cent offsets in `[0, periodCents)`.
  bool get isValid {
    if (degrees.length < minDivisionsPerOctave) return false;
    if (!periodCents.isFinite || periodCents <= 0.0) return false;
    if (!a4RefHz.isFinite || a4RefHz <= 0.0) return false;
    double prev = -1.0;
    for (final d in degrees) {
      if (!d.centsFromRoot.isFinite) return false;
      if (d.centsFromRoot < 0.0 || d.centsFromRoot >= periodCents) return false;
      if (d.centsFromRoot < prev) return false;
      prev = d.centsFromRoot;
    }
    return true;
  }

  /// Generates an equal-division scale with [divisions] steps (`>= 12`)
  /// across [periodCents] (default 1200.0 cents = 1 octave).
  factory MicrotonalScale.equalDivisions({
    required String id,
    required String name,
    String description = '',
    required int divisions,
    double periodCents = standardOctaveCents,
    double a4RefHz = 440.0,
    List<String>? labels,
  }) {
    final safeDivisions = divisions < minDivisionsPerOctave
        ? minDivisionsPerOctave
        : divisions;
    final stepCents = periodCents / safeDivisions;
    final generated = List<MicrotonalDegree>.generate(safeDivisions, (i) {
      final label = (labels != null && i < labels.length)
          ? labels[i]
          : 'D${i + 1}';
      return MicrotonalDegree(
        index: i,
        label: label,
        centsFromRoot: i * stepCents,
      );
    }, growable: false);

    return MicrotonalScale(
      id: id,
      name: name,
      description: description,
      periodCents: periodCents,
      a4RefHz: a4RefHz,
      degrees: generated,
    );
  }

  /// Returns a copy with [centsFromRoot] updated for [degreeIndex], clamped
  /// to `[0.0, periodCents - 0.01]` and sorted by cent offset.
  MicrotonalScale withDegreeCents(int degreeIndex, double centsFromRoot) {
    if (degreeIndex < 0 || degreeIndex >= degrees.length) return this;
    final safeCents = centsFromRoot.isFinite
        ? centsFromRoot.clamp(0.0, periodCents - 0.01).toDouble()
        : degrees[degreeIndex].centsFromRoot;
    final updated = List<MicrotonalDegree>.from(degrees);
    updated[degreeIndex] = updated[degreeIndex].copyWith(
      centsFromRoot: safeCents,
    );
    updated.sort((a, b) => a.centsFromRoot.compareTo(b.centsFromRoot));
    final reindexed = List<MicrotonalDegree>.generate(
      updated.length,
      (i) => updated[i].copyWith(index: i),
      growable: false,
    );
    return MicrotonalScale(
      id: id,
      name: name,
      description: description,
      periodCents: periodCents,
      a4RefHz: a4RefHz,
      degrees: reindexed,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': 1,
    'id': id,
    'name': name,
    'description': description,
    'periodCents': periodCents,
    'a4RefHz': a4RefHz,
    'divisionsPerOctave': divisionsPerOctave,
    'degrees': degrees.map((d) => d.toJson()).toList(growable: false),
  };

  String toJsonString({bool pretty = true}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  factory MicrotonalScale.fromJson(Map<String, dynamic> json) {
    final rawDegrees = json['degrees'];
    if (rawDegrees is! List || rawDegrees.length < minDivisionsPerOctave) {
      throw FormatException(
        'Microtonal scale requires at least $minDivisionsPerOctave degrees.',
      );
    }
    final period =
        (json['periodCents'] as num?)?.toDouble() ?? standardOctaveCents;
    final a4 = (json['a4RefHz'] as num?)?.toDouble() ?? 440.0;
    final parsed = <MicrotonalDegree>[];
    for (int i = 0; i < rawDegrees.length; i++) {
      final item = rawDegrees[i];
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid microtonal degree entry.');
      }
      final d = MicrotonalDegree.fromJson(item);
      parsed.add(
        d.copyWith(
          index: i,
          centsFromRoot: d.centsFromRoot.clamp(0.0, period - 0.001).toDouble(),
        ),
      );
    }
    parsed.sort((a, b) => a.centsFromRoot.compareTo(b.centsFromRoot));
    final reindexed = List<MicrotonalDegree>.generate(
      parsed.length,
      (i) => parsed[i].copyWith(index: i),
      growable: false,
    );
    return MicrotonalScale(
      id: (json['id'] ?? 'custom_microtonal').toString(),
      name: (json['name'] ?? 'Custom Microtonal').toString(),
      description: (json['description'] ?? '').toString(),
      periodCents: period,
      a4RefHz: a4,
      degrees: reindexed,
    );
  }

  factory MicrotonalScale.fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Microtonal JSON root must be an object.');
    }
    return MicrotonalScale.fromJson(decoded);
  }
}

/// Result of matching a measured frequency against a [MicrotonalScale].
class MicrotonalMatchResult {
  final MicrotonalDegree degree;
  final int octaveOffset;
  final double targetHz;
  final double centsDeviation;

  const MicrotonalMatchResult({
    required this.degree,
    required this.octaveOffset,
    required this.targetHz,
    required this.centsDeviation,
  });
}

/// Pure pitch-matching math for custom microtonal scales.
abstract final class MicrotonalPitchMatcher {
  /// Reference C4 frequency derived from `A4 = a4RefHz` in 12-EDO:
  /// `C4 = a4RefHz * 2^(-9/12)`.
  static double c4FromA4(double a4RefHz) =>
      a4RefHz * math.pow(2.0, -9.0 / 12.0);

  /// Computes exact target frequency in Hz for [degree] at [octaveOffset]
  /// above [rootHz]: `rootHz * 2^((cents + octaveOffset * periodCents) / 1200)`.
  static double frequencyForCents({
    required double centsFromRoot,
    required int octaveOffset,
    required double periodCents,
    required double rootHz,
  }) {
    final totalCents = centsFromRoot + (octaveOffset * periodCents);
    return rootHz * math.pow(2.0, totalCents / 1200.0);
  }

  /// Finds the closest scale degree in [scale] for [measuredHz].
  static MicrotonalMatchResult matchFrequency({
    required double measuredHz,
    required MicrotonalScale scale,
    double? rootHz,
  }) {
    final baseHz = rootHz ?? c4FromA4(scale.a4RefHz);
    if (!measuredHz.isFinite || measuredHz <= 0.0 || scale.degrees.isEmpty) {
      return MicrotonalMatchResult(
        degree: scale.degrees.first,
        octaveOffset: 0,
        targetHz: baseHz,
        centsDeviation: 0.0,
      );
    }

    final totalCentsFromRoot =
        1200.0 * (math.log(measuredHz / baseHz) / math.ln2);
    final period = scale.periodCents;
    final baseOctave = (totalCentsFromRoot / period).floor();

    MicrotonalDegree bestDegree = scale.degrees.first;
    int bestOctave = baseOctave;
    double bestError = double.infinity;

    for (final octOffset in <int>[baseOctave - 1, baseOctave, baseOctave + 1]) {
      for (final d in scale.degrees) {
        final degreeTotalCents = d.centsFromRoot + (octOffset * period);
        final diff = totalCentsFromRoot - degreeTotalCents;
        if (diff.abs() < bestError.abs()) {
          bestError = diff;
          bestDegree = d;
          bestOctave = octOffset;
        }
      }
    }

    final targetHz = frequencyForCents(
      centsFromRoot: bestDegree.centsFromRoot,
      octaveOffset: bestOctave,
      periodCents: period,
      rootHz: baseHz,
    );

    return MicrotonalMatchResult(
      degree: bestDegree,
      octaveOffset: bestOctave,
      targetHz: targetHz,
      centsDeviation: bestError,
    );
  }
}

/// Built-in microtonal scale presets (`12+` divisions per octave).
abstract final class MicrotonalScaleCatalog {
  static final MicrotonalScale edo19 = MicrotonalScale.equalDivisions(
    id: '19_edo',
    name: '19-EDO (Renacimiento / Microtonal)',
    description: '19 divisiones iguales de 63.16 cents por octava.',
    divisions: 19,
  );

  static final MicrotonalScale edo24 = MicrotonalScale.equalDivisions(
    id: '24_edo',
    name: '24-EDO (Cuartos de Tono / Maqam)',
    description: '24 divisiones iguales de 50.00 cents por octava.',
    divisions: 24,
  );

  static final MicrotonalScale edo31 = MicrotonalScale.equalDivisions(
    id: '31_edo',
    name: '31-EDO (Huygens-Fokker)',
    description: '31 divisiones iguales de 38.71 cents por octava.',
    divisions: 31,
  );

  static final List<MicrotonalScale> presets = <MicrotonalScale>[
    edo19,
    edo24,
    edo31,
  ];
}
