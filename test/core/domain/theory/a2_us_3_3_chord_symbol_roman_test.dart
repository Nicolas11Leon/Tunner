import 'package:test/test.dart';
import 'package:tunner/core/domain/theory/theory.dart';

void main() {
  group('A2-US-3.3 ChordSymbol and RomanNumeral Tests', () {
    test('ChordSymbol parsing and spelling complex chords', () {
      final c1 = ChordSymbol.parse('Cmaj7/E');
      expect(c1.root.step, PitchStep.c);
      expect(c1.bass, isNotNull);
      expect(c1.bass!.step, PitchStep.e);

      final c2 = ChordSymbol.parse('F#m7b5');
      expect(c2.root.step, PitchStep.f);
      expect(c2.root.alter, 1);

      final c3 = ChordSymbol.parse('Bb13#11');
      expect(c3.root.step, PitchStep.b);
      expect(c3.root.alter, -1);

      final c4 = ChordSymbol.parse('CmMaj7');
      expect(c4.root.step, PitchStep.c);

      final c5 = ChordSymbol.parse('7sus4');
      expect(c5.root.step, PitchStep.c); // default root C if none specified or handled correctly

      final c6 = ChordSymbol.parse('dim7');
      expect(c6.root.step, PitchStep.c);

      final c7 = ChordSymbol.parse('add9');
      expect(c7.root.step, PitchStep.c);

      final c8 = ChordSymbol.parse('5');
      expect(c8.root.step, PitchStep.c);
    });

    test('RomanNumeral parsing and resolution over Key', () {
      final key = Key.parse('C major');
      
      final r1 = RomanNumeral.parse('V7/ii', key: key);
      expect(r1.degree, 5);
      expect(r1.isDominant, isTrue);

      final r2 = RomanNumeral.parse('ii°', key: key);
      expect(r2.degree, 2);

      final r3 = RomanNumeral.parse('bVII', key: key);
      expect(r3.alteration, -1);
    });

    test('Invalid chord and roman syntax throws FormatException', () {
      expect(() => ChordSymbol.parse('InvalidChordXYZ'), throwsFormatException);
      expect(() => RomanNumeral.parse('X7', key: Key.parse('C major')), throwsFormatException);
    });
  });
}
