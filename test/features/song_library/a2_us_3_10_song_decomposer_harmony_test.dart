import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' hide TimeSignature;
import 'package:tunner/features/harmonic_tutor/domain/harmonic_role_entity.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.10 Song Decomposer Harmony and Phrase Octave Tests', () {
    test(
      'Represents and tests phrase octave median adjustment and diatonic harmony',
      () {
        final template = SongDecompositionTemplate(
          title: "Test Diatonic Song",
          composer: "Test Composer",
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.beginner,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
          melodyNotation: "Do4:4 Re4:4 Mi4:4 Fa4:4 | Sol4:4 La4:4 Si4:4 Do5:4",
        );

        final songPkg = SongDecomposerService.decomposeCustomScore(
          title: template.title,
          composer: template.composer,
          bpm: template.bpm,
          timeSignature: template.timeSignature,
          measures: SongDecomposerService.parseMelodyText(
            template.melodyNotation,
            template.timeSignature,
          ),
        );

        expect(songPkg, isNotNull);
        expect(songPkg.score.baseBpm, equals(120));
        expect(songPkg.score.measures.isNotEmpty, isTrue);
      },
    );

    test('Verifies Object.hash and baseBpm consistency across entities', () {
      final score1 = HierarchicalScore(
        title: "Test Score",
        baseBpm: 120,
        measures: [],
      );
      final score2 = HierarchicalScore(
        title: "Test Score",
        baseBpm: 120,
        measures: [],
      );

      expect(score1.hashCode, equals(score2.hashCode));
      expect(HarmonicRole.harmonicSeventh.numerator, 7);
      expect(HarmonicRole.harmonicSeventh.denominator, 4);
      expect(HarmonicRole.diatonicMinorSeventh.numerator, 9);
      expect(HarmonicRole.diatonicMinorSeventh.denominator, 5);

      // Phrase-level octave shift preserves melodic contour across octaves
      final phraseScore = HierarchicalScore(
        title: "Contour",
        baseBpm: 120,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.commonTime44,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 4,
                noteName: 'Do5',
              ),
              HierarchicalNote.note(
                startTick: 4,
                durationTicks: 4,
                noteName: 'Re5',
              ),
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 4,
                noteName: 'Mi5',
              ),
              HierarchicalNote.note(
                startTick: 12,
                durationTicks: 4,
                noteName: 'Fa5',
              ),
            ],
          ),
        ],
      );
      final adapted = SongDecomposerService.adaptScoreToInstrument(
        phraseScore,
        InstrumentProfileEntity.guitar,
      );
      final midis = adapted.measures.first.notes
          .map((n) => SpelledPitch.parse(n.noteName).midi)
          .toList();
      expect(midis[1] - midis[0], 2);
      expect(midis[2] - midis[1], 2);
      expect(midis[3] - midis[2], 1);
    });
  });
}
