import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/music_domain.dart';

void main() {
  group('defensive musical collection snapshots', () {
    test('SongPackage snapshots all exposed collection inputs', () {
      final tracks = <AudioTrack>[];
      final scores = <String, HierarchicalScore>{};
      final parts = <InstrumentPartEntity>[];
      final score = HierarchicalScore(title: 'Study', measures: []);
      final package = SongPackage(
        id: 'study',
        title: 'Study',
        composer: 'Composer',
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        defaultBpm: 80,
        score: score,
        tracks: tracks,
        stemScores: scores,
        instrumentParts: parts,
      );

      tracks.add(
        const AudioTrack(id: 'piano', title: 'Piano', instrumentIcon: 'piano'),
      );
      scores['lead'] = score;
      parts.add(
        InstrumentPartEntity(
          partId: 'lead',
          instrumentId: 'piano',
          instrumentName: 'Piano',
          clef: InstrumentClef.treble,
          transpositionSemitones: 0,
          role: EnsembleVoiceRole.sopranoLead,
          score: score,
        ),
      );

      expect(package.tracks, isEmpty);
      expect(package.stemScores, isEmpty);
      expect(package.instrumentParts, isEmpty);
      expect(() => package.tracks.add(tracks.single), throwsUnsupportedError);
      expect(() => package.stemScores['new'] = score, throwsUnsupportedError);
      expect(
        () => package.instrumentParts.add(parts.single),
        throwsUnsupportedError,
      );
      expect(package.copyWith().tracks, isEmpty);
      final copiedTracks = <AudioTrack>[];
      final copiedPackage = package.copyWith(tracks: copiedTracks);
      copiedTracks.add(tracks.single);
      expect(copiedPackage.tracks, isEmpty);

      final serialized = package.toMap();
      final restored = SongPackage.fromMap(serialized);
      final tracksMap = serialized['tracks'] as List<dynamic>;
      final scoreMap = serialized['score'] as Map<String, dynamic>;
      tracksMap.clear();
      (scoreMap['measures'] as List<dynamic>).clear();
      expect(restored.tracks, isEmpty);
      expect(restored.score.measures, isEmpty);
      expect(SongPackage.fromMap(package.toMap()).toMap(), package.toMap());
    });

    test('score and measure snapshots isolate nested collections', () {
      final notes = <HierarchicalNote>[];
      final clefs = <int, theory.ClefType>{};
      final groups = <int>[3, 2, 2];
      final measure = MeasureEntity(
        index: 0,
        timeSignature: TimeSignature.withAdditiveGroups(7, 8, groups),
        notes: notes,
        staffClefs: clefs,
      );
      final measures = <MeasureEntity>[measure];
      final score = HierarchicalScore(title: '7/8', measures: measures);
      final copiedMeasures = <MeasureEntity>[measure];
      final copiedScore = score.copyWith(measures: copiedMeasures);
      copiedMeasures.clear();

      notes.add(
        const HierarchicalNote(startTick: 0, durationTicks: 1, noteName: 'C4'),
      );
      clefs[1] = theory.ClefType.bass;
      groups.add(1);
      measures.clear();

      expect(score.measures, hasLength(1));
      expect(measure.notes, isEmpty);
      expect(measure.staffClefs, isEmpty);
      expect(measure.timeSignature.additiveGroups, [3, 2, 2]);
      expect(() => measure.notes.add(notes.single), throwsUnsupportedError);
      expect(
        () => measure.staffClefs[2] = theory.ClefType.bass,
        throwsUnsupportedError,
      );
      expect(
        () => measure.timeSignature.additiveGroups!.add(1),
        throwsUnsupportedError,
      );
      expect(() => score.measures.clear(), throwsUnsupportedError);
      expect(HierarchicalScore.fromMap(score.toMap()).toMap(), score.toMap());
      final scoreMap = score.toMap();
      final expectedScoreMap = score.toMap();
      final restoredScore = HierarchicalScore.fromMap(scoreMap);
      (scoreMap['measures'] as List<dynamic>).clear();
      expect(restoredScore.measures, hasLength(1));
      expect(restoredScore.toMap(), expectedScoreMap);
      expect(score.copyWith().measures, hasLength(1));
      expect(copiedScore.measures, hasLength(1));
    });

    test('chord track and chord symbol freeze nested collection inputs', () {
      final parsed = theory.ChordSymbol.parse('Cmaj7');
      final extensions = [...parsed.extensions];
      final spelledNotes = [...parsed.spelledNotes];
      final symbol = theory.ChordSymbol(
        root: parsed.root,
        quality: parsed.quality,
        extensions: extensions,
        spelledNotes: spelledNotes,
        bass: parsed.bass,
        rawSymbol: parsed.rawSymbol,
      );
      final entries = <int, theory.ChordSymbol>{1: symbol};
      final track = theory.ChordTrack(entries: entries);

      extensions.clear();
      spelledNotes.clear();
      entries.clear();

      expect(symbol.extensions, parsed.extensions);
      expect(symbol.spelledNotes, parsed.spelledNotes);
      expect(track.entries, contains(1));
      expect(() => symbol.extensions.clear(), throwsUnsupportedError);
      expect(() => symbol.spelledNotes.clear(), throwsUnsupportedError);
      expect(() => track.entries.clear(), throwsUnsupportedError);
      final restoredTrack = theory.ChordTrack.fromJson(track.toJson());
      final trackJson = track.toJson();
      (trackJson['entries'] as Map<String, dynamic>).clear();
      expect(restoredTrack.entries, contains(1));
    });
  });
}
