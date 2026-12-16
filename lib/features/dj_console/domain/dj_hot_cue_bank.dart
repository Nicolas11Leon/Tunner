/// Visual attributes of a hot cue. Colors are ARGB values.
class DjHotCueStyle {
  final String label;
  final int color;

  const DjHotCueStyle({required this.label, required this.color});

  static const colors = <int>[
    0xffef5350,
    0xffffa726,
    0xffffee58,
    0xff66bb6a,
    0xff26c6da,
    0xff42a5f5,
    0xff7e57c2,
    0xffec407a,
  ];

  static DjHotCueStyle forSlot(int slot) => DjHotCueStyle(
    label: 'Cue $slot',
    color: colors[(slot - 1).clamp(0, colors.length - 1)],
  );
}

/// A serializable collection of cue positions and their visual attributes.
class DjHotCueBank {
  static const slotCount = 8;
  final Map<int, int> positions;
  final Map<int, DjHotCueStyle> styles;

  DjHotCueBank({
    Map<int, int> positions = const {},
    Map<int, DjHotCueStyle> styles = const {},
  }) : positions = Map.unmodifiable(positions),
       styles = Map.unmodifiable(styles);

  Map<String, Object?> toJson() => {
    'version': 1,
    'cues': {
      for (final entry in positions.entries)
        if (entry.key >= 1 && entry.key <= slotCount)
          '${entry.key}': {
            'positionMs': entry.value,
            'label':
                (styles[entry.key] ?? DjHotCueStyle.forSlot(entry.key)).label,
            'color':
                (styles[entry.key] ?? DjHotCueStyle.forSlot(entry.key)).color,
          },
    },
  };

  factory DjHotCueBank.fromJson(Object? json) {
    if (json is! Map || json['version'] != 1 || json['cues'] is! Map) {
      return DjHotCueBank();
    }
    final positions = <int, int>{};
    final styles = <int, DjHotCueStyle>{};
    for (final entry in (json['cues'] as Map).entries) {
      final slot = int.tryParse(entry.key.toString());
      final value = entry.value;
      if (slot == null || slot < 1 || slot > slotCount || value is! Map) {
        continue;
      }
      final position = value['positionMs'];
      if (position is! int || position < 0) continue;
      final fallback = DjHotCueStyle.forSlot(slot);
      final label = value['label'];
      final color = value['color'];
      positions[slot] = position;
      styles[slot] = DjHotCueStyle(
        label: label is String && label.trim().isNotEmpty
            ? label.trim().substring(0, label.trim().length.clamp(0, 40))
            : fallback.label,
        color: color is int && color >= 0 && color <= 0xffffffff
            ? color
            : fallback.color,
      );
    }
    return DjHotCueBank(positions: positions, styles: styles);
  }
}

/// Local storage for the cue bank of a track with a stable path.
abstract interface class IDjHotCueStore {
  Future<DjHotCueBank?> load(String trackPath);
  Future<void> save(String trackPath, DjHotCueBank bank);
}

class NoOpDjHotCueStore implements IDjHotCueStore {
  const NoOpDjHotCueStore();
  @override
  Future<DjHotCueBank?> load(String trackPath) async => null;
  @override
  Future<void> save(String trackPath, DjHotCueBank bank) async {}
}
