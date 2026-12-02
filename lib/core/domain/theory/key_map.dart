/// Modos diatonicos y variantes menores canonicas para [KeyChange].
enum KeyMode {
  major,
  minor,
  dorian,
  phrygian,
  lydian,
  mixolydian,
  locrian,
  harmonicMinor,
  melodicMinor,
}

/// Cambio de armadura de clave y modo en un [tick] absoluto PPQ 960.
class KeyChange {
  final int tick;
  final int fifths;
  final KeyMode mode;

  const KeyChange.raw({
    required this.tick,
    required this.fifths,
    this.mode = KeyMode.major,
  }) : assert(tick >= 0),
       assert(fifths >= -7 && fifths <= 7);

  factory KeyChange({
    required int tick,
    required int fifths,
    KeyMode mode = KeyMode.major,
  }) {
    if (tick < 0) {
      throw ArgumentError.value(tick, 'tick', 'tick debe ser >= 0.');
    }
    if (fifths < -7 || fifths > 7) {
      throw RangeError.range(
        fifths,
        -7,
        7,
        'fifths',
        'fifths debe estar en el rango [-7..7].',
      );
    }
    return KeyChange.raw(tick: tick, fifths: fifths, mode: mode);
  }

  static const Map<int, String> _majorTonicsByFifths = <int, String>{
    -7: 'Cb',
    -6: 'Gb',
    -5: 'Db',
    -4: 'Ab',
    -3: 'Eb',
    -2: 'Bb',
    -1: 'F',
    0: 'C',
    1: 'G',
    2: 'D',
    3: 'A',
    4: 'E',
    5: 'B',
    6: 'F#',
    7: 'C#',
  };

  static const Map<int, String> _minorTonicsByFifths = <int, String>{
    -7: 'Ab',
    -6: 'Eb',
    -5: 'Bb',
    -4: 'F',
    -3: 'C',
    -2: 'G',
    -1: 'D',
    0: 'A',
    1: 'E',
    2: 'B',
    3: 'F#',
    4: 'C#',
    5: 'G#',
    6: 'D#',
    7: 'A#',
  };

  /// Nombre teorico de la tonica segun [fifths] y [mode].
  String get tonicName {
    final isMinorLike =
        mode == KeyMode.minor ||
        mode == KeyMode.harmonicMinor ||
        mode == KeyMode.melodicMinor;
    if (isMinorLike) {
      return _minorTonicsByFifths[fifths] ?? 'A';
    }
    return _majorTonicsByFifths[fifths] ?? 'C';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tick': tick,
    'fifths': fifths,
    'mode': mode.name,
  };

  factory KeyChange.fromJson(Map<String, dynamic> json) {
    final modeStr = json['mode'] as String? ?? 'major';
    final mode = KeyMode.values.firstWhere(
      (m) => m.name == modeStr,
      orElse: () => KeyMode.major,
    );
    return KeyChange(
      tick: (json['tick'] as num?)?.toInt() ?? 0,
      fifths: ((json['fifths'] as num?)?.toInt() ?? 0).clamp(-7, 7),
      mode: mode,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyChange &&
          runtimeType == other.runtimeType &&
          tick == other.tick &&
          fifths == other.fifths &&
          mode == other.mode;

  @override
  int get hashCode => Object.hash(tick, fifths, mode);
}

/// Mapa inmutable de cambios de tonalidad a lo largo de la linea temporal PPQ 960.
class KeyMap {
  final List<KeyChange> changes;

  const KeyMap._(this.changes);

  factory KeyMap.constant({int fifths = 0, KeyMode mode = KeyMode.major}) {
    return KeyMap._(
      List<KeyChange>.unmodifiable(<KeyChange>[
        KeyChange(tick: 0, fifths: fifths, mode: mode),
      ]),
    );
  }

  factory KeyMap.fromChanges(
    List<KeyChange> rawChanges, {
    int defaultFifths = 0,
    KeyMode defaultMode = KeyMode.major,
  }) {
    if (rawChanges.isEmpty) {
      return KeyMap.constant(fifths: defaultFifths, mode: defaultMode);
    }

    final byTick = <int, KeyChange>{};
    for (final change in rawChanges) {
      byTick[change.tick] = change;
    }

    if (!byTick.containsKey(0)) {
      byTick[0] = KeyChange(tick: 0, fifths: defaultFifths, mode: defaultMode);
    }

    final sorted = byTick.values.toList()
      ..sort((a, b) => a.tick.compareTo(b.tick));
    return KeyMap._(List<KeyChange>.unmodifiable(sorted));
  }

  /// Armadura vigente en un [tick] dado.
  KeyChange keyAtTick(int tick) {
    if (tick <= 0 || changes.length == 1) return changes.first;
    var low = 0;
    var high = changes.length - 1;
    var result = changes.first;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (changes[mid].tick <= tick) {
        result = changes[mid];
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  int fifthsAtTick(int tick) => keyAtTick(tick).fifths;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'changes': changes.map((c) => c.toJson()).toList(),
  };

  factory KeyMap.fromJson(Map<String, dynamic> json) {
    final raw = json['changes'] as List<dynamic>? ?? const [];
    final parsed = raw
        .whereType<Map<String, dynamic>>()
        .map(KeyChange.fromJson)
        .toList();
    return KeyMap.fromChanges(parsed);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! KeyMap || runtimeType != other.runtimeType) return false;
    if (changes.length != other.changes.length) return false;
    for (int i = 0; i < changes.length; i++) {
      if (changes[i] != other.changes[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(changes);
}
