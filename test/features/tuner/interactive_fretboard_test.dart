import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/tuner/domain/interactive_fretboard_entity.dart';
import 'package:tunner/features/tuner/presentation/widgets/interactive_fretboard_widget.dart';

void main() {
  group('InteractiveFretboardModel (TUNER-12)', () {
    test('computes exact open and fretted frequencies relative to A4', () {
      final model = InteractiveFretboardModel.standardGuitar();
      final lowE = model.noteAt(0, 0);
      expect(lowE.noteName, 'E2');
      expect(lowE.midiNote, 40);
      expect(lowE.frequencyHz, closeTo(82.4069, 1e-3));

      final e3Octave = model.noteAt(0, 12);
      expect(e3Octave.noteName, 'E3');
      expect(e3Octave.frequencyHz, closeTo(164.8138, 1e-3));

      final a4Positions = model.findPositionsForMidi(69);
      expect(a4Positions, isNotEmpty);
      expect(a4Positions.first.frequencyHz, closeTo(440.0, 1e-6));
    });
  });

  group('InteractiveFretboardWidget (TUNER-12)', () {
    testWidgets('tapping a string/fret triggers reference note callback', (
      tester,
    ) async {
      FretboardNotePosition? played;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: InteractiveFretboardWidget(
                model: InteractiveFretboardModel.standardGuitar(),
                highlightedMidi: 69,
                onPlayReferenceNote: (pos) => played = pos,
              ),
            ),
          ),
        ),
      );

      // High E string (index 5), 5th fret = A4 (MIDI 69, 440 Hz)
      await tester.tap(find.byKey(const ValueKey('fret_s5_f5')));
      await tester.pump();

      expect(played, isNotNull);
      expect(played!.midiNote, 69);
      expect(played!.noteName, 'A4');
      expect(played!.frequencyHz, closeTo(440.0, 1e-6));
      expect(find.textContaining('A4 · 440.0 Hz'), findsOneWidget);
    });
  });
}
