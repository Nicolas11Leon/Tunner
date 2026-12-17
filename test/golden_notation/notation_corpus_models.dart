import 'dart:typed_data';

/// Expected semantic properties of a single note or rest within a corpus piece.
///
/// For transposing parts (`P24`–`P26`):
/// - [spelledNoteName] and [midiPitch] represent the **concert (sounding)** pitch
///   stored in [HierarchicalScore] and MIDI.
/// - [writtenNoteName] (when present) represents the **written** pitch
///   notated in MusicXML before applying `<transpose>`.
class CorpusNoteSpec {
  final int measureIndex;
  final double startQuarter;
  final double durationQuarters;

  /// Concert (sounding) spelled note name stored in [HierarchicalScore].
  final String? spelledNoteName;

  /// Written spelled note name for transposing parts (e.g. `Do4` for Bb Clarinet).
  final String? writtenNoteName;

  /// Concert (sounding) MIDI pitch.
  final int? midiPitch;
  final bool isRest;
  final bool isTiedStart;
  final bool isTiedStop;
  final int voice;
  final int staff;
  final bool isPercussion;
  final int? velocity;

  const CorpusNoteSpec({
    required this.measureIndex,
    required this.startQuarter,
    required this.durationQuarters,
    this.spelledNoteName,
    this.writtenNoteName,
    this.midiPitch,
    this.isRest = false,
    this.isTiedStart = false,
    this.isTiedStop = false,
    this.voice = 1,
    this.staff = 1,
    this.isPercussion = false,
    this.velocity,
  });
}

/// Expected tempo event at a specific measure index.
class CorpusTempoSpec {
  final int measureIndex;
  final int bpm;

  const CorpusTempoSpec({required this.measureIndex, required this.bpm});
}

/// Expected dynamic marking at a specific measure and beat offset.
class CorpusDynamicSpec {
  final int measureIndex;
  final double startQuarter;
  final String marking;
  final int midiVelocity;

  const CorpusDynamicSpec({
    required this.measureIndex,
    required this.startQuarter,
    required this.marking,
    required this.midiVelocity,
  });
}

/// Expected measure metadata and contents for semantic validation.
///
/// For transposing parts (`P24`–`P26`):
/// - [keyFifths] represents the **concert (sounding)** key signature stored in
///   `MeasureEntity.keySignatureFifths` and MIDI.
/// - [writtenKeyFifths] (when present) represents the **written** key signature
///   in MusicXML `<attributes><key><fifths>`.
class CorpusMeasureSpec {
  final int index;
  final int beats;
  final int beatType;

  /// Concert (sounding) key signature in fifths (`-7..7`).
  final int keyFifths;

  /// Written key signature in fifths (`-7..7`) for transposing MusicXML parts.
  final int? writtenKeyFifths;

  const CorpusMeasureSpec({
    required this.index,
    required this.beats,
    required this.beatType,
    required this.keyFifths,
    this.writtenKeyFifths,
  });
}

/// Complete semantic expectation for a minimal corpus piece.
class CorpusExpectation {
  final int initialBpm;
  final List<CorpusTempoSpec> tempoMap;
  final List<CorpusMeasureSpec> measures;
  final List<CorpusNoteSpec> notes;
  final List<CorpusDynamicSpec> dynamics;
  final int staffCount;
  final bool hasTuplets;
  final bool hasTies;
  final bool isTransposing;

  /// MusicXML `<transpose><diatonic>` step offset (written -> sounding).
  final int transposeDiatonic;

  /// MusicXML `<transpose><chromatic>` semitone offset (written -> sounding).
  final int transposeChromatic;
  final bool isPercussion;
  final int? expectedMidiChannel;

  const CorpusExpectation({
    required this.initialBpm,
    required this.tempoMap,
    required this.measures,
    required this.notes,
    this.dynamics = const [],
    this.staffCount = 1,
    this.hasTuplets = false,
    this.hasTies = false,
    this.isTransposing = false,
    this.transposeDiatonic = 0,
    this.transposeChromatic = 0,
    this.isPercussion = false,
    this.expectedMidiChannel,
  });
}

/// A single canonical minimal musical piece in the roundtrip corpus (`P01`..`P30`).
class CorpusPiece {
  final String id;
  final String title;
  final String category;
  final String musicXmlInput;
  final Uint8List midiInput;
  final String abcInput;
  final CorpusExpectation expected;

  const CorpusPiece({
    required this.id,
    required this.title,
    required this.category,
    required this.musicXmlInput,
    required this.midiInput,
    required this.abcInput,
    required this.expected,
  });
}
