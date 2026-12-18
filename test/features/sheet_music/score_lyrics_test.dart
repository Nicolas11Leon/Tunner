import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/score_lyrics_entity.dart';
import 'package:tunner/features/sheet_music/presentation/score_lyrics_strip.dart';

void main() {
  group('ScoreLyricSyllable (NOTATION-11)', () {
    test('round-trips MusicXML <lyric> syllables and hyphens', () {
      const s1 = ScoreLyricSyllable(
        noteIndex: 0,
        verseNumber: 1,
        text: 'Hal',
        syllabic: LyricSyllabicType.begin,
      );
      const s2 = ScoreLyricSyllable(
        noteIndex: 1,
        verseNumber: 1,
        text: 'le',
        syllabic: LyricSyllabicType.middle,
      );
      const s3 = ScoreLyricSyllable(
        noteIndex: 2,
        verseNumber: 1,
        text: 'lu',
        syllabic: LyricSyllabicType.end,
        extend: true,
      );

      expect(s1.needsTrailingHyphen, isTrue);
      expect(s2.needsTrailingHyphen, isTrue);
      expect(s3.needsTrailingHyphen, isFalse);

      final xml = s1.toMusicXmlLyric();
      final parsed = ScoreLyricSyllable.parseMusicXmlLyrics(xml, noteIndex: 0);
      expect(parsed.length, 1);
      expect(parsed.first.text, 'Hal');
      expect(parsed.first.syllabic, LyricSyllabicType.begin);
    });
  });

  group('ScoreLyricsStrip (NOTATION-11)', () {
    testWidgets('renders syllables with trailing hyphens under notes', (
      tester,
    ) async {
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: const MaterialApp(
            home: Scaffold(
              body: ScoreLyricsStrip(
                noteXCoordinates: [40.0, 100.0],
                syllables: [
                  ScoreLyricSyllable(
                    noteIndex: 0,
                    text: 'Tun',
                    syllabic: LyricSyllabicType.begin,
                  ),
                  ScoreLyricSyllable(
                    noteIndex: 1,
                    text: 'ner',
                    syllabic: LyricSyllabicType.end,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Tun -'), findsOneWidget);
      expect(find.text('ner'), findsOneWidget);
    });
  });
}
