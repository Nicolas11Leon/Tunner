import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';

void main() {
  group('A2-US-3.5 Full Song Model Tests', () {
    test('Part construction and validation', () {
      final part = Part(
        id: 'p1',
        instrumentId: 'piano',
        gmProgram: 0,
        bank: 0,
        channel: 0,
        staves: [StaveConfig(clef: ClefType.treble, lineCount: 5)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.parse('C2'),
          maxPitch: SpelledPitch.parse('C7'),
        ),
      );

      expect(part.id, 'p1');
      expect(part.gmProgram, 0);
      expect(part.staves.length, 1);
    });

    test('ExpressiveNote attributes', () {
      final note = ExpressiveNote(
        pitch: SpelledPitch.parse('C4'),
        duration: MusicalDuration.quarter,
        voice: 1,
        tie: const NoteTie(start: true, stop: false),
        velocity: 80,
        dynamic: 'mf',
        articulations: ['staccato'],
        slur: true,
        lyric: 'Do',
        grace: false,
      );

      expect(note.pitch?.spn, 'C4');
      expect(note.velocity, 80);
      expect(note.dynamic, 'mf');
      expect(note.lyric, 'Do');
    });

    test('TheoryMeasure validation by voice', () {
      final timeSig = TimeSignature(4, 4);
      final measure = TheoryMeasure(
        measureNumber: 1,
        timeSignature: timeSig,
        voices: {
          1: [
            ExpressiveNote(
              pitch: SpelledPitch.parse('C4'),
              duration: MusicalDuration.whole,
              voice: 1,
            ),
          ],
        },
      );

      expect(measure.measureNumber, 1);
      expect(measure.isValidByVoice, isTrue);

      // Invalid measure duration by voice
      final invalidMeasure = TheoryMeasure(
        measureNumber: 2,
        timeSignature: timeSig,
        voices: {
          1: [
            ExpressiveNote(
              pitch: SpelledPitch.parse('C4'),
              duration: MusicalDuration.quarter,
              voice: 1,
            ),
          ],
        },
      );
      expect(invalidMeasure.isValidByVoice, isFalse);
    });

    test('SongForm and Section with repetitions, voltas, and navigation', () {
      final form = SongForm(
        sections: [
          Section(
            name: 'Verse 1',
            startMeasure: 1,
            endMeasure: 8,
            repetitionCount: 2,
            voltas: [
              VoltaRule(voltaNumbers: [1], startMeasure: 7, endMeasure: 8),
              VoltaRule(voltaNumbers: [2], startMeasure: 8, endMeasure: 8),
            ],
          ),
        ],
        navigationCommand: NavigationCommand.dalSegno,
      );

      expect(form.sections.length, 1);
      expect(form.navigationCommand, NavigationCommand.dalSegno);
    });

    test('ChordTrack and SongMetadata', () {
      final chordTrack = ChordTrack(
        entries: {1: ChordSymbol.parse('Cmaj7'), 5: ChordSymbol.parse('Am7')},
      );

      final metadata = SongMetadata(
        title: 'Canon in C',
        composer: 'Pachelbel',
        lyricist: 'Traditional',
        copyright: 'Public Domain',
        initialTempo: 120.0,
      );

      expect(chordTrack.entries.length, 2);
      expect(metadata.title, 'Canon in C');
    });

    test('GmPercussionMap validation', () {
      expect(GmPercussionMap.isValidNote(35), isTrue); // Acoustic Bass Drum
      expect(GmPercussionMap.isValidNote(99), isFalse);
      expect(GmPercussionMap.getName(38), 'Acoustic Snare');
    });

    test('FullSongScore JSON serialization roundtrip', () {
      final score = FullSongScore(
        metadata: SongMetadata(title: 'Test Song'),
        parts: [
          Part(
            id: 'part1',
            instrumentId: 'piano',
            gmProgram: 0,
            bank: 0,
            channel: 0,
            staves: [StaveConfig(clef: ClefType.treble, lineCount: 5)],
            transposition: Interval.unison,
            range: Range(
              minPitch: SpelledPitch.parse('C2'),
              maxPitch: SpelledPitch.parse('C7'),
            ),
          ),
        ],
        measures: [
          TheoryMeasure(
            measureNumber: 1,
            timeSignature: TimeSignature(4, 4),
            voices: {
              1: [
                ExpressiveNote(
                  pitch: SpelledPitch.parse('C4'),
                  duration: MusicalDuration.whole,
                  voice: 1,
                ),
              ],
            },
          ),
        ],
        form: SongForm(sections: []),
        chordTrack: ChordTrack(entries: {}),
      );

      final jsonMap = score.toJson();
      final restored = FullSongScore.fromJson(jsonMap);

      expect(restored.metadata.title, 'Test Song');
      expect(restored.parts.length, 1);
      expect(restored.measures.length, 1);
    });
  });
}
