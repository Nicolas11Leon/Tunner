class MusicalScaleDefinition {
  const MusicalScaleDefinition({
    required this.id,
    required this.name,
    required this.intervals,
    required this.category,
  });

  final String id;
  final String name;
  final List<int> intervals;
  final String category;

  List<int> midiNotesInOctave(int rootMidi) =>
      intervals.map((i) => rootMidi + i).toList(growable: false);

  /// Returns `(stringIndex, fret)` positions on standard 6-string guitar
  /// (`E2=40, A2=45, D3=50, G3=55, B3=59, E4=64`) up to `maxFret`.
  List<(int stringIdx, int fret)> guitarFingering(
    int rootPitchClass, {
    int maxFret = 12,
  }) {
    const openStrings = <int>[40, 45, 50, 55, 59, 64];
    final pcs = intervals.map((i) => (rootPitchClass + i) % 12).toSet();
    final hits = <(int, int)>[];
    for (var s = 0; s < openStrings.length; s++) {
      for (var f = 0; f <= maxFret; f++) {
        if (pcs.contains((openStrings[s] + f) % 12)) {
          hits.add((s, f));
        }
      }
    }
    return hits;
  }
}

class ExoticModesScaleLibrary {
  const ExoticModesScaleLibrary._();

  static const List<MusicalScaleDefinition> catalog = <MusicalScaleDefinition>[
    MusicalScaleDefinition(
      id: 'ionian',
      name: 'Ionian (Major)',
      intervals: [0, 2, 4, 5, 7, 9, 11],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'dorian',
      name: 'Dorian',
      intervals: [0, 2, 3, 5, 7, 9, 10],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'phrygian',
      name: 'Phrygian',
      intervals: [0, 1, 3, 5, 7, 8, 10],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'lydian',
      name: 'Lydian',
      intervals: [0, 2, 4, 6, 7, 9, 11],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'mixolydian',
      name: 'Mixolydian',
      intervals: [0, 2, 4, 5, 7, 9, 10],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'aeolian',
      name: 'Aeolian (Natural Minor)',
      intervals: [0, 2, 3, 5, 7, 8, 10],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'locrian',
      name: 'Locrian',
      intervals: [0, 1, 3, 5, 6, 8, 10],
      category: 'Greek',
    ),
    MusicalScaleDefinition(
      id: 'phrygian_dominant',
      name: 'Phrygian Dominant',
      intervals: [0, 1, 4, 5, 7, 8, 10],
      category: 'Exotic',
    ),
    MusicalScaleDefinition(
      id: 'double_harmonic',
      name: 'Double Harmonic Major',
      intervals: [0, 1, 4, 5, 7, 8, 11],
      category: 'Exotic',
    ),
    MusicalScaleDefinition(
      id: 'hirajoshi',
      name: 'Hirajoshi',
      intervals: [0, 2, 3, 7, 8],
      category: 'Exotic',
    ),
  ];
}
