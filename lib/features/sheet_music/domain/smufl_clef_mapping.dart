import 'package:tunner/core/music_domain/instrument_clef.dart';

/// Canonical SMuFL clef descriptor (glyph codepoint, anchor line, and diatonic reference).
class SmuflClefSpec {
  final InstrumentClef clef;
  final int smuflCodepoint;
  final String smuflGlyphName;
  final int anchorLine; // 1-based from bottom staff line
  final int line1AbsoluteDiatonicStep; // C0 = 0
  final bool isUnpitchedPercussion;

  const SmuflClefSpec({
    required this.clef,
    required this.smuflCodepoint,
    required this.smuflGlyphName,
    required this.anchorLine,
    required this.line1AbsoluteDiatonicStep,
    this.isUnpitchedPercussion = false,
  });
}

/// Drum-kit staff slot mapping for unpitched percussion notation.
class PercussionStaffSlot {
  final int midiPitch;
  final String instrumentName;
  final int staffStepFromLine1;
  final int
  noteheadCodepoint; // SMuFL noteheadBlack (U+E0A4) or noteheadXBlack (U+E0A9)

  const PercussionStaffSlot({
    required this.midiPitch,
    required this.instrumentName,
    required this.staffStepFromLine1,
    required this.noteheadCodepoint,
  });
}

/// Pure SMuFL registry supporting Treble, Bass, Alto (viola), Tenor (cello/bassoon),
/// and Percussion (drum kit) clefs.
abstract final class SmuflClefRegistry {
  static const int noteheadBlackCodepoint = 0xE0A4;
  static const int noteheadXBlackCodepoint = 0xE0A9;

  static const SmuflClefSpec treble = SmuflClefSpec(
    clef: InstrumentClef.treble,
    smuflCodepoint: 0xE050,
    smuflGlyphName: 'gClef',
    anchorLine: 2,
    line1AbsoluteDiatonicStep: 30, // E4
  );

  static const SmuflClefSpec bass = SmuflClefSpec(
    clef: InstrumentClef.bass,
    smuflCodepoint: 0xE062,
    smuflGlyphName: 'fClef',
    anchorLine: 4,
    line1AbsoluteDiatonicStep: 18, // G2
  );

  static const SmuflClefSpec alto = SmuflClefSpec(
    clef: InstrumentClef.alto,
    smuflCodepoint: 0xE05C,
    smuflGlyphName: 'cClef',
    anchorLine: 3,
    line1AbsoluteDiatonicStep: 24, // F3 (line 3 = C4 = 28)
  );

  static const SmuflClefSpec tenor = SmuflClefSpec(
    clef: InstrumentClef.tenor,
    smuflCodepoint: 0xE05C,
    smuflGlyphName: 'cClef',
    anchorLine: 4,
    line1AbsoluteDiatonicStep: 22, // D3 (line 4 = C4 = 28)
  );

  static const SmuflClefSpec percussion = SmuflClefSpec(
    clef: InstrumentClef.percussion,
    smuflCodepoint: 0xE069,
    smuflGlyphName: 'unpitchedPercussionClef1',
    anchorLine: 3,
    line1AbsoluteDiatonicStep: 0,
    isUnpitchedPercussion: true,
  );

  static SmuflClefSpec specFor(InstrumentClef clef) => switch (clef) {
    InstrumentClef.treble ||
    InstrumentClef.treble8va ||
    InstrumentClef.grandStaff => treble,
    InstrumentClef.bass => bass,
    InstrumentClef.alto => alto,
    InstrumentClef.tenor => tenor,
    InstrumentClef.percussion => percussion,
  };

  /// Computes staff half-space steps relative to Line 1 (`0` = bottom line).
  static int staffStepFromLine1({
    required InstrumentClef clef,
    required int absoluteDiatonicStep,
  }) {
    final spec = specFor(clef);
    return absoluteDiatonicStep - spec.line1AbsoluteDiatonicStep;
  }

  /// Resolves GM percussion MIDI note (`36` kick, `38` snare, `42` closed HH, etc.)
  /// to standard drum-kit staff slot & SMuFL notehead glyph.
  static PercussionStaffSlot percussionSlotForMidi(int midiPitch) {
    return switch (midiPitch) {
      35 || 36 => const PercussionStaffSlot(
        midiPitch: 36,
        instrumentName: 'Bass Drum',
        staffStepFromLine1: 1, // bottom space
        noteheadCodepoint: noteheadBlackCodepoint,
      ),
      38 || 40 => const PercussionStaffSlot(
        midiPitch: 38,
        instrumentName: 'Snare Drum',
        staffStepFromLine1: 5, // 3rd space
        noteheadCodepoint: noteheadBlackCodepoint,
      ),
      42 || 44 => const PercussionStaffSlot(
        midiPitch: 42,
        instrumentName: 'Hi-Hat Closed',
        staffStepFromLine1: 9, // space above top line
        noteheadCodepoint: noteheadXBlackCodepoint,
      ),
      46 => const PercussionStaffSlot(
        midiPitch: 46,
        instrumentName: 'Hi-Hat Open',
        staffStepFromLine1: 9,
        noteheadCodepoint: noteheadXBlackCodepoint,
      ),
      49 || 51 => const PercussionStaffSlot(
        midiPitch: 49,
        instrumentName: 'Crash / Ride Cymbal',
        staffStepFromLine1: 10, // ledger above staff
        noteheadCodepoint: noteheadXBlackCodepoint,
      ),
      _ => PercussionStaffSlot(
        midiPitch: midiPitch,
        instrumentName: 'Percussion $midiPitch',
        staffStepFromLine1: 4, // middle line
        noteheadCodepoint: noteheadBlackCodepoint,
      ),
    };
  }
}
