import 'instrument_tuning_catalog.dart';

/// Immutable representation of a single string/fret coordinate on an interactive fretboard.
class FretboardNotePosition {
  final int stringIndex;
  final int fret;
  final int midiNote;
  final String noteName;
  final double frequencyHz;

  const FretboardNotePosition({
    required this.stringIndex,
    required this.fret,
    required this.midiNote,
    required this.noteName,
    required this.frequencyHz,
  });

  @override
  bool operator ==(Object other) =>
      other is FretboardNotePosition &&
      other.stringIndex == stringIndex &&
      other.fret == fret &&
      other.midiNote == midiNote;

  @override
  int get hashCode => Object.hash(stringIndex, fret, midiNote);
}

/// Pure domain model for a multi-string interactive fretboard with exact
/// equal-tempered (or A4-referenced) pitch synthesis coordinates.
class InteractiveFretboardModel {
  final InstrumentTuning tuning;
  final int fretCount;
  final double a4RefHz;

  const InteractiveFretboardModel({
    required this.tuning,
    this.fretCount = 12,
    this.a4RefHz = 440.0,
  });

  int get stringCount => tuning.midiNotes.length;

  /// Standard acoustic/electric guitar fretboard starting from [InstrumentTuningCatalog].
  factory InteractiveFretboardModel.standardGuitar({
    int fretCount = 12,
    double a4RefHz = 440.0,
  }) {
    return InteractiveFretboardModel(
      tuning: const InstrumentTuning('Standard', [40, 45, 50, 55, 59, 64]),
      fretCount: fretCount,
      a4RefHz: a4RefHz,
    );
  }

  FretboardNotePosition noteAt(int stringIndex, int fret) {
    final safeString = stringIndex.clamp(0, stringCount - 1);
    final safeFret = fret.clamp(0, fretCount);
    final midi = tuning.midiNotes[safeString] + safeFret;
    return FretboardNotePosition(
      stringIndex: safeString,
      fret: safeFret,
      midiNote: midi,
      noteName: InstrumentTuning.noteName(midi),
      frequencyHz: InstrumentTuning.frequency(midi, a4RefHz),
    );
  }

  /// Returns every `(stringIndex, fret)` cell on the fretboard producing [midiNote].
  List<FretboardNotePosition> findPositionsForMidi(int midiNote) {
    final matches = <FretboardNotePosition>[];
    for (int s = 0; s < stringCount; s++) {
      final openMidi = tuning.midiNotes[s];
      final fret = midiNote - openMidi;
      if (fret >= 0 && fret <= fretCount) {
        matches.add(noteAt(s, fret));
      }
    }
    return matches;
  }
}
