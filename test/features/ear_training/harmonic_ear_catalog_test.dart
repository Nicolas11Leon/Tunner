import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/ear_training/domain/harmonic_ear_catalog.dart';

void main() {
  test('each category generates distinct options and playable notes', () {
    final catalog = HarmonicEarCatalog(random: Random(42));
    for (final kind in HarmonicExerciseKind.values) {
      for (var i = 0; i < 20; i++) {
        final question = catalog.generate(kind);
        expect(question.options, contains(question.target));
        expect(question.options.map((e) => e.label).toSet().length, 4);
        expect(question.options.every((e) => e.kind == kind), isTrue);
        expect(
          question.frequencies.length,
          question.target.chords.fold<int>(
            0,
            (sum, chord) => sum + chord.length,
          ),
        );
        expect(question.frequencies.every((f) => f.isFinite && f > 0), isTrue);
      }
    }
  });

  test('chord formulas distinguish major, minor and seventh qualities', () {
    final major = HarmonicEarCatalog.patterns.first;
    expect(major.chords.single, [0, 4, 7]);
    expect(HarmonicEarCatalog.patterns[1].chords.single, [0, 3, 7]);
    expect(HarmonicEarCatalog.patterns[5].chords.single, [0, 4, 7, 10]);
    expect(HarmonicEarCatalog.patterns.last.chords.length, greaterThan(1));
  });
}
