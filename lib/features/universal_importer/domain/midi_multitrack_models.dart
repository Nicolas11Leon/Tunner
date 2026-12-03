import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Nota importada desde MIDI segmentada por barra de compas sobre PPQ 960.
/// Pure Dart: cero dependencias de Flutter UI.
class MidiImportedNote {
  final int measureIndex;
  final int startTick960;
  final int durationTicks960;
  final int absStartTick960;
  final int midiPitch;
  final int channel;
  final int trackIndex;
  final int velocity;
  final bool isPercussion;
  final theory.SpelledPitch? spelledPitch;
  final String? percussionInstrumentName;
  final theory.MusicalDuration duration;
  final bool tieStart;
  final bool tieStop;
  final String? lyric;

  const MidiImportedNote({
    required this.measureIndex,
    required this.startTick960,
    required this.durationTicks960,
    required this.absStartTick960,
    required this.midiPitch,
    required this.channel,
    required this.trackIndex,
    required this.velocity,
    required this.isPercussion,
    required this.spelledPitch,
    required this.percussionInstrumentName,
    required this.duration,
    required this.tieStart,
    required this.tieStop,
    this.lyric,
  });
}

/// Parte independiente importada por pista y canal MIDI con su partitura PPQ 960.
class MidiImportedPart {
  final theory.Part part;
  final String name;
  final int trackIndex;
  final int channel;
  final int gmProgram;
  final int bank;
  final bool isPercussion;
  final int staff;
  final int voice;
  final List<MidiImportedNote> notes;
  final HierarchicalScore score960;

  const MidiImportedPart({
    required this.part,
    required this.name,
    required this.trackIndex,
    required this.channel,
    required this.gmProgram,
    required this.bank,
    required this.isPercussion,
    required this.staff,
    required this.voice,
    required this.notes,
    required this.score960,
  });
}
