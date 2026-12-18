import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/sheet_music/domain/tablature_ergonomic_engine.dart';
import 'package:tunner/features/sheet_music/presentation/synchronized_tablature_strip.dart';

void main() {
  group('TablatureErgonomicEngine (NOTATION-09)', () {
    test(
      'computes open-position ergonomic fingering for guitar C major scale',
      () {
        const notes = [
          TabNoteInput(noteId: 'n0', midiNote: 48), // C3
          TabNoteInput(noteId: 'n1', midiNote: 50), // D3
          TabNoteInput(noteId: 'n2', midiNote: 52), // E3
          TabNoteInput(noteId: 'n3', midiNote: 53), // F3
          TabNoteInput(noteId: 'n4', midiNote: 55), // G3
        ];

        final tab = TablatureErgonomicEngine.computeErgonomicTab(
          notes,
          TabInstrumentProfile.guitarStandard,
        );
        expect(tab.length, 5);
        for (final pos in tab) {
          expect(pos.fret, lessThanOrEqualTo(3));
        }
      },
    );

    test('computes 4-string bass tab and supports manual string edits', () {
      const notes = [
        TabNoteInput(noteId: 'b0', midiNote: 28), // E1
        TabNoteInput(noteId: 'b1', midiNote: 33), // A1
        TabNoteInput(noteId: 'b2', midiNote: 38), // D2
      ];
      final tab = TablatureErgonomicEngine.computeErgonomicTab(
        notes,
        TabInstrumentProfile.bass4Standard,
      );
      expect(tab.map((e) => e.fret).toList(), [0, 0, 0]);

      // Move A1 (33) from open A string (string 1, fret 0) to E string (string 0, fret 5).
      final edited = TablatureErgonomicEngine.moveNoteToString(
        tab,
        noteIndex: 1,
        targetStringIndex: 0,
        profile: TabInstrumentProfile.bass4Standard,
      );
      expect(edited, isNotNull);
      expect(edited![1].stringIndex, 0);
      expect(edited[1].fret, 5);
      expect(edited[1].isManuallyEdited, isTrue);

      // Invalid move (E1 cannot be played on A1 string).
      final invalid = TablatureErgonomicEngine.moveNoteToString(
        tab,
        noteIndex: 0,
        targetStringIndex: 1,
        profile: TabInstrumentProfile.bass4Standard,
      );
      expect(invalid, isNull);
    });
  });

  group('SynchronizedTablatureStrip (NOTATION-09)', () {
    testWidgets('renders fret badges and cycles string on tap', (tester) async {
      final tab = TablatureErgonomicEngine.computeErgonomicTab(const [
        TabNoteInput(noteId: 'n0', midiNote: 55), // G3 (open G or D fret 5)
      ], TabInstrumentProfile.guitarStandard);

      int? tappedIndex;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: SynchronizedTablatureStrip(
                profile: TabInstrumentProfile.guitarStandard,
                positions: tab,
                noteXCoordinates: const [100.0],
                activeNoteIndex: 0,
                onNoteCycleString: (i) => tappedIndex = i,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('tab_note_0')));
      await tester.pump();
      expect(tappedIndex, 0);
    });
  });
}
