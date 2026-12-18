import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/score_chord_symbol_entity.dart';
import 'package:tunner/features/sheet_music/presentation/score_chord_symbol_strip.dart';

void main() {
  group('ScoreChordSymbol (NOTATION-10)', () {
    test('parses chord symbols and round-trips MusicXML <harmony>', () {
      final chord = ScoreChordSymbol.tryParse(
        'F#m7/C#',
        id: 'c1',
        measureIndex: 2,
        subTick: 0,
      );
      expect(chord, isNotNull);
      expect(chord!.displayText, 'F#m7/C#');
      expect(chord.rootStep, 'F');
      expect(chord.rootAlter, 1);
      expect(chord.kind, 'minor-seventh');
      expect(chord.bassStep, 'C');
      expect(chord.bassAlter, 1);

      final xml = chord.toMusicXmlHarmony();
      final parsed = ScoreChordSymbol.parseMusicXmlHarmonies(
        xml,
        measureIndex: 2,
      );
      expect(parsed.length, 1);
      expect(parsed.first.displayText, 'F#m7/C#');
    });
  });

  group('ScoreChordSymbolStrip (NOTATION-10)', () {
    testWidgets('edits chord symbol via dialog', (tester) async {
      ScoreChordSymbol? updated;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: ScoreChordSymbolStrip(
                chords: const [
                  ScoreChordSymbol(
                    id: 'c0',
                    measureIndex: 0,
                    subTick: 0,
                    rootStep: 'C',
                    kind: 'major',
                  ),
                ],
                onChordUpdated: (c) => updated = c,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('chord_c0')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'G7');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(updated, isNotNull);
      expect(updated!.displayText, 'G7');
    });
  });
}
