import 'chord_track.dart';
import 'part.dart';
import 'song_form.dart';
import 'song_metadata.dart';
import 'theory_measure.dart';

class FullSongScore {
  final SongMetadata metadata;
  final List<Part> parts;
  final List<TheoryMeasure> measures;
  final SongForm form;
  final ChordTrack chordTrack;

  const FullSongScore({
    required this.metadata,
    required this.parts,
    required this.measures,
    required this.form,
    required this.chordTrack,
  });

  /// Retorna la secuencia de compases asociada a [part].
  ///
  /// Prioriza `part.measures` si no esta vacia; en caso contrario proyecta los
  /// compases compartidos [measures] extrayendo `partVoices[part.id]` o `voices`.
  List<TheoryMeasure> measuresForPart(Part part) {
    if (part.measures.isNotEmpty) {
      return part.measures;
    }
    if (measures.isEmpty) {
      return const [];
    }
    return measures
        .map(
          (m) => TheoryMeasure(
            measureNumber: m.measureNumber,
            timeSignature: m.timeSignature,
            voices: m.voicesForPart(part.id),
          ),
        )
        .toList(growable: false);
  }

  Map<String, dynamic> toJson() => {
    'metadata': metadata.toJson(),
    'parts': parts.map((p) => p.toJson()).toList(),
    'measures': measures.map((m) => m.toJson()).toList(),
    'form': form.toJson(),
    'chordTrack': chordTrack.toJson(),
  };

  factory FullSongScore.fromJson(Map<String, dynamic> json) {
    return FullSongScore(
      metadata: json['metadata'] != null
          ? SongMetadata.fromJson(json['metadata'] as Map<String, dynamic>)
          : const SongMetadata(),
      parts:
          (json['parts'] as List<dynamic>?)
              ?.map((p) => Part.fromJson(p as Map<String, dynamic>))
              .toList() ??
          [],
      measures:
          (json['measures'] as List<dynamic>?)
              ?.map((m) => TheoryMeasure.fromJson(m as Map<String, dynamic>))
              .toList() ??
          [],
      form: json['form'] != null
          ? SongForm.fromJson(json['form'] as Map<String, dynamic>)
          : const SongForm(sections: []),
      chordTrack: json['chordTrack'] != null
          ? ChordTrack.fromJson(json['chordTrack'] as Map<String, dynamic>)
          : const ChordTrack(entries: {}),
    );
  }
}
