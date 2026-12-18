import 'dart:math' as math;

enum SightReadingLevel { beginner, intermediate, advanced }

class SightReadingNote {
  const SightReadingNote({required this.midiNote, required this.durationBeats});

  final int midiNote;
  final double durationBeats;
}

/// Procedural sight-reading exercise generator constrained by tessitura,
/// diatonic key intervals, and level-appropriate rhythmic figures.
class SightReadingExerciseGenerator {
  const SightReadingExerciseGenerator._();

  static const List<int> _majorIntervals = <int>[0, 2, 4, 5, 7, 9, 11];

  static List<SightReadingNote> generate({
    required SightReadingLevel level,
    int rootMidi = 60,
    int minMidi = 55,
    int maxMidi = 79,
    int noteCount = 16,
    int seed = 42,
  }) {
    final rng = math.Random(seed);
    final allowedDurations = switch (level) {
      SightReadingLevel.beginner => const <double>[1.0, 2.0],
      SightReadingLevel.intermediate => const <double>[0.5, 1.0, 2.0],
      SightReadingLevel.advanced => const <double>[0.25, 0.5, 1.0, 1.5],
    };

    final scalePool = <int>[];
    for (var m = minMidi; m <= maxMidi; m++) {
      final pc = ((m - rootMidi) % 12 + 12) % 12;
      if (_majorIntervals.contains(pc)) {
        scalePool.add(m);
      }
    }
    if (scalePool.isEmpty) scalePool.add(rootMidi.clamp(minMidi, maxMidi));

    final maxLeap = switch (level) {
      SightReadingLevel.beginner => 2,
      SightReadingLevel.intermediate => 4,
      SightReadingLevel.advanced => 7,
    };

    var currentIdx = scalePool.length ~/ 2;
    final notes = <SightReadingNote>[];
    for (var i = 0; i < noteCount; i++) {
      final step = rng.nextInt(maxLeap * 2 + 1) - maxLeap;
      currentIdx = (currentIdx + step).clamp(0, scalePool.length - 1);
      final dur = allowedDurations[rng.nextInt(allowedDurations.length)];
      notes.add(
        SightReadingNote(midiNote: scalePool[currentIdx], durationBeats: dur),
      );
    }
    return notes;
  }
}
