import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/features/chord_analyzer/domain/harmonic_salience_table.dart';

void main() {
  test('Harmonic table matches direct calculations after reconfiguration', () {
    final table = HarmonicSalienceTable();
    for (final config in [
      (440.0, 44100.0),
      (432.0, 48000.0),
      (466.0, 22050.0),
      (440.0, 44100.0),
    ]) {
      final (reference, rate) = config;
      table.configure(a4Ref: reference, sampleRate: rate);
      for (var midi = 0; midi < 128; midi++) {
        final fundamental = PitchConverter.midiToFrequency(midi, a4: reference);
        expect(table.frequencies[midi], closeTo(fundamental, 1e-9));
        var audible = 0;
        for (var h = 1; h <= HarmonicSalienceTable.harmonicCount; h++) {
          final frequency = fundamental * h;
          if (frequency < rate / 2) audible++;
          final index = PitchConverter.frequencyToContinuousMidi(
            frequency,
            a4: reference,
          ).round();
          expect(table.index(midi, h), index <= 127 ? index : -1);
        }
        expect(table.audibleCount(midi), audible);
      }
    }
  });
}
