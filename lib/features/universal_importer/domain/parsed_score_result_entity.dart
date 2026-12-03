import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'midi_multitrack_models.dart';

/// Resultado consolidado de la ingesta y decodificación de un archivo musical externo.
/// Totalmente puro: sin dependencias de Flutter UI.
class ParsedScoreResult {
  final SongPackage package;
  final String format; // "MusicXML" o "MIDI"
  final int totalMeasures;
  final int totalNotes;
  final List<String> warnings;
  final theory.FullSongScore? fullSongScore;
  final HierarchicalScore? ppq960Score;
  final List<MidiImportedPart> midiParts;

  const ParsedScoreResult({
    required this.package,
    required this.format,
    required this.totalMeasures,
    required this.totalNotes,
    this.warnings = const [],
    this.fullSongScore,
    this.ppq960Score,
    this.midiParts = const [],
  });

  bool get hasWarnings => warnings.isNotEmpty;
}
