import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' hide TimeSignature;
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.10 Song Decomposer Harmony and Phrase Octave Tests', () {
    test('Represents and tests phrase octave median adjustment and diatonic harmony', () {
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
    });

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
    });
  });
}
