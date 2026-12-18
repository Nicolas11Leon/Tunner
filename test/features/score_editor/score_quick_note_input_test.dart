import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/score_editor/domain/score_quick_note_input_mapper.dart';
import 'package:tunner/features/score_editor/presentation/score_quick_input_bar.dart';

void main() {
  group('ScoreQuickNoteInputSession (NOTATION-14)', () {
    test('enters notes via QWERTY duration + pitch and MIDI noteOn', () {
      final session = ScoreQuickNoteInputSession();

      // Switch to eighth note ('4'), then enter C4, D4, Rest
      expect(session.handleQwertyKey('4'), isNull);
      final c4 = session.handleQwertyKey('c');
      expect(c4, isNotNull);
      expect(c4!.noteName, 'C4');
      expect(c4.startTick, 0);
      expect(c4.durationTicks, 2);

      // Sharp + D4 -> D#4
      expect(session.handleQwertyKey('#'), isNull);
      final dSharp4 = session.handleQwertyKey('d');
      expect(dSharp4!.noteName, 'D#4');
      expect(dSharp4.startTick, 2);

      // Rest
      final rest = session.handleQwertyKey('r');
      expect(rest!.isRest, isTrue);
      expect(rest.startTick, 4);

      // MIDI input A4 (69) with dotted quarter ('3' + '.')
      session.handleQwertyKey('n');
      session.handleQwertyKey('3');
      session.handleQwertyKey('.');
      final midiA4 = session.handleMidiNoteOn(69, velocity: 110);
      expect(midiA4.noteName, 'A4');
      expect(midiA4.durationTicks, 6);
      expect(midiA4.velocity, 110);
    });
  });

  group('ScoreQuickInputBar (NOTATION-14)', () {
    testWidgets('inserts note on pitch button tap', (tester) async {
      final session = ScoreQuickNoteInputSession();
      HierarchicalNote? inserted;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: StudioThemeController(),
          child: MaterialApp(
            home: Scaffold(
              body: ScoreQuickInputBar(
                session: session,
                onNoteInserted: (n) => inserted = n,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('qwerty_G')));
      await tester.pump();
      expect(inserted, isNotNull);
      expect(inserted!.noteName, 'G4');
    });
  });
}
