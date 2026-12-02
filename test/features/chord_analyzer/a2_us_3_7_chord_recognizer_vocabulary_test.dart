import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/chord_analyzer/domain/chord_entity.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';

void main() {
  group(
    'A2-US-3.7 Chord Recognizer Expanded Vocabulary & Inversions Tests',
    () {
      test('Enhanced chord qualities and interval mappings', () {
        expect(ChordQuality.halfDiminished7.symbolSuffix, equals('m7b5'));
        expect(ChordQuality.diminished7.symbolSuffix, equals('dim7'));
        expect(ChordQuality.minorMajor7.symbolSuffix, equals('mMaj7'));
        expect(ChordQuality.sixth.symbolSuffix, equals('6'));
        expect(ChordQuality.ninth.symbolSuffix, equals('9'));
        expect(ChordQuality.eleventh.symbolSuffix, equals('11'));
        expect(ChordQuality.thirteenth.symbolSuffix, equals('13'));
        expect(ChordQuality.add9.symbolSuffix, equals('add9'));
        expect(ChordQuality.dominant7sus4.symbolSuffix, equals('7sus4'));
        expect(ChordQuality.powerChord.symbolSuffix, equals('5'));
      });

      test('Inversions and slash bass note formatting', () {
        final inversion = ChordEntity(
          rootNoteIndex: 0, // C
          quality: ChordQuality.major,
          confidence: 0.95,
          chromaVector: List.filled(12, 0.0),
          notes: const ['C', 'E', 'G'],
          bassNoteIndex: 4, // E
        );

        expect(inversion.symbol, equals('C/E'));
        expect(inversion.displayName, equals('Do Mayor / Mi'));
      });

      test('Enharmonic spelling preference (Eb instead of D#)', () {
        final ebChord = ChordEntity(
          rootNoteIndex: 3, // D# / Eb index 3
          quality: ChordQuality.major,
          confidence: 0.92,
          chromaVector: List.filled(12, 0.0),
          notes: const ['Eb', 'G', 'Bb'],
        );

        expect(ebChord.rootNameInternational, equals('Eb'));
        expect(ebChord.symbol, equals('Eb'));
      });

      test('Recognizes expanded vocabulary via chroma recognition', () {
        final recognizer = PolyphonicChordRecognizer(stateless: true);

        // C half-diminished 7 (C, Eb, Gb, Bb -> pitch classes 0, 3, 6, 10)
        final chromaM7b5 = List<double>.filled(12, 0.0);
        chromaM7b5[0] = 1.0;
        chromaM7b5[3] = 0.9;
        chromaM7b5[6] = 0.9;
        chromaM7b5[10] = 0.9;

        final res = recognizer.identifyFromChroma(chromaM7b5);
        expect(res.isRecognized, isTrue);
        expect(res.quality, equals(ChordQuality.halfDiminished7));
      });
    },
  );
}
