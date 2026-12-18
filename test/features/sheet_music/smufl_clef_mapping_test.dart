import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/features/sheet_music/domain/smufl_clef_mapping.dart';

void main() {
  group('SmuflClefRegistry (NOTATION-17)', () {
    test(
      'maps Alto, Tenor, and Percussion clefs to canonical SMuFL codepoints',
      () {
        expect(
          SmuflClefRegistry.specFor(InstrumentClef.alto).smuflCodepoint,
          0xE05C,
        );
        expect(SmuflClefRegistry.specFor(InstrumentClef.alto).anchorLine, 3);
        expect(
          SmuflClefRegistry.specFor(InstrumentClef.tenor).smuflCodepoint,
          0xE05C,
        );
        expect(SmuflClefRegistry.specFor(InstrumentClef.tenor).anchorLine, 4);
        expect(
          SmuflClefRegistry.specFor(InstrumentClef.percussion).smuflCodepoint,
          0xE069,
        );
        expect(
          SmuflClefRegistry.specFor(
            InstrumentClef.percussion,
          ).isUnpitchedPercussion,
          isTrue,
        );

        // Middle C (C4, diatonic step 28):
        // In Alto clef (line 1 = F3 = 24), C4 is step +4 (Line 3).
        expect(
          SmuflClefRegistry.staffStepFromLine1(
            clef: InstrumentClef.alto,
            absoluteDiatonicStep: 28,
          ),
          4,
        );
        // In Tenor clef (line 1 = D3 = 22), C4 is step +6 (Line 4).
        expect(
          SmuflClefRegistry.staffStepFromLine1(
            clef: InstrumentClef.tenor,
            absoluteDiatonicStep: 28,
          ),
          6,
        );
      },
    );

    test(
      'maps GM drum kit MIDI pitches to standard staff slots and X-noteheads',
      () {
        final kick = SmuflClefRegistry.percussionSlotForMidi(36);
        final snare = SmuflClefRegistry.percussionSlotForMidi(38);
        final hiHat = SmuflClefRegistry.percussionSlotForMidi(42);

        expect(kick.staffStepFromLine1, 1);
        expect(
          kick.noteheadCodepoint,
          SmuflClefRegistry.noteheadBlackCodepoint,
        );
        expect(snare.staffStepFromLine1, 5);
        expect(hiHat.staffStepFromLine1, 9);
        expect(
          hiHat.noteheadCodepoint,
          SmuflClefRegistry.noteheadXBlackCodepoint,
        );
      },
    );
  });
}
