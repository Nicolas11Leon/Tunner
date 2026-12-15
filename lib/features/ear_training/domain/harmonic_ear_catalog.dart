import 'dart:math';

/// Harmonic exercises use equal tempered semitones relative to a root.
enum HarmonicExerciseKind { triad, seventh, progression }

class HarmonicPattern {
  final String label;
  final HarmonicExerciseKind kind;
  final List<List<int>> chords;

  const HarmonicPattern(this.label, this.kind, this.chords);
}

class HarmonicQuestion {
  final HarmonicPattern target;
  final List<HarmonicPattern> options;
  final List<double> frequencies;

  const HarmonicQuestion(this.target, this.options, this.frequencies);
}

class HarmonicEarCatalog {
  static const patterns = <HarmonicPattern>[
    HarmonicPattern('Mayor', HarmonicExerciseKind.triad, [
      [0, 4, 7],
    ]),
    HarmonicPattern('Menor', HarmonicExerciseKind.triad, [
      [0, 3, 7],
    ]),
    HarmonicPattern('Disminuida', HarmonicExerciseKind.triad, [
      [0, 3, 6],
    ]),
    HarmonicPattern('Aumentada', HarmonicExerciseKind.triad, [
      [0, 4, 8],
    ]),
    HarmonicPattern('Mayor séptima', HarmonicExerciseKind.seventh, [
      [0, 4, 7, 11],
    ]),
    HarmonicPattern('Dominante séptima', HarmonicExerciseKind.seventh, [
      [0, 4, 7, 10],
    ]),
    HarmonicPattern('Menor séptima', HarmonicExerciseKind.seventh, [
      [0, 3, 7, 10],
    ]),
    HarmonicPattern('Semidisminuida', HarmonicExerciseKind.seventh, [
      [0, 3, 6, 10],
    ]),
    HarmonicPattern('I–IV–V–I', HarmonicExerciseKind.progression, [
      [0, 4, 7],
      [5, 9, 12],
      [7, 11, 14],
      [0, 4, 7],
    ]),
    HarmonicPattern('I–V–vi–IV', HarmonicExerciseKind.progression, [
      [0, 4, 7],
      [7, 11, 14],
      [9, 12, 16],
      [5, 9, 12],
    ]),
    HarmonicPattern('ii–V–I', HarmonicExerciseKind.progression, [
      [2, 5, 9],
      [7, 11, 14],
      [0, 4, 7],
    ]),
    HarmonicPattern('I–vi–IV–V', HarmonicExerciseKind.progression, [
      [0, 4, 7],
      [9, 12, 16],
      [5, 9, 12],
      [7, 11, 14],
    ]),
  ];

  final Random random;
  HarmonicEarCatalog({Random? random}) : random = random ?? Random();

  HarmonicQuestion generate(HarmonicExerciseKind kind) {
    final options = patterns.where((p) => p.kind == kind).toList()
      ..shuffle(random);
    final target = options.first;
    final rootMidi = 60 + random.nextInt(12);
    // A4 is MIDI 69 at 440 Hz; twelve semitones double the frequency.
    final frequencies = [
      for (final chord in target.chords)
        for (final semitone in chord)
          440.0 * pow(2.0, (rootMidi + semitone - 69) / 12),
    ];
    return HarmonicQuestion(
      target,
      List.unmodifiable(options),
      List.unmodifiable(frequencies),
    );
  }
}
