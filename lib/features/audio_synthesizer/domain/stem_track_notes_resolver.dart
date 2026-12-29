import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

/// Una pista del mezclador con las notas que le tocan.
class StemTrackNotes {
  final AudioTrack track;

  /// Posición en el mezclador (desde 0); da el nombre del archivo y el paneo.
  final int position;

  /// Partitura con solo sus notas; `null` si no tiene ninguna.
  final HierarchicalScore? score;

  /// Distancia entre la nota escrita en [score] y la que suena.
  final int transpositionSemitones;

  const StemTrackNotes({
    required this.track,
    required this.position,
    required this.score,
    this.transpositionSemitones = 0,
  });
}

typedef _Placement = ({int? staff, int? voice});

/// Identificadores de la pista de melodía de las canciones de fábrica y de la
/// descomposición (los de `adaptSongPackageToInstrument`).
const _melodyTrackIds = {'melody', 'violins', 'lead_vocal', 'lead_stem'};

/// La toma grabada es audio: nunca lleva notas.
const _recordedTakeId = 'recorded_take';

/// Reparte las notas de una canción entre las pistas del mezclador (ADR-0366).
///
/// Cada nota de la partitura principal va a una sola pista. Las pistas que no
/// reciben de la principal usan su parte de instrumento o su partitura propia.
List<StemTrackNotes> resolveStemTrackNotes({
  required HierarchicalScore score,
  required List<AudioTrack> mixerTracks,
  required String title,
  SongPackage? package,
}) {
  final positions = [
    for (var i = 0; i < mixerTracks.length; i++)
      if (mixerTracks[i].id != _recordedTakeId) i,
  ];

  // Una canción sin pistas se exporta entera en una sola.
  if (positions.isEmpty) {
    return [
      StemTrackNotes(
        track: AudioTrack(
          id: 'partitura',
          title: title,
          instrumentIcon: 'music_note',
        ),
        position: 0,
        score: _hasNotes(score) ? score : null,
      ),
    ];
  }

  final tracks = [for (final i in positions) mixerTracks[i]];
  final placements = _placements(score, tracks, package);
  final mainTrack = _mainTrackIndex(tracks, placements, package);
  final assigned = List.generate(
    tracks.length,
    (_) => <List<HierarchicalNote>>[
      for (var m = 0; m < score.measures.length; m++) <HierarchicalNote>[],
    ],
  );
  for (var m = 0; m < score.measures.length; m++) {
    for (final note in score.measures[m].notes) {
      final owner = _ownerOf(note, placements, mainTrack);
      if (owner >= 0) assigned[owner][m].add(note);
    }
  }

  final result = <StemTrackNotes>[];
  for (var i = 0; i < tracks.length; i++) {
    final track = tracks[i];
    HierarchicalScore? notes;
    var transposition = 0;
    if (i == mainTrack || placements[i].staff != null) {
      notes = score.copyWith(
        measures: [
          for (var m = 0; m < score.measures.length; m++)
            score.measures[m].copyWith(notes: assigned[i][m]),
        ],
      );
    } else {
      final part = package?.findPartById(track.id);
      final own = part?.score ?? package?.stemScores[track.id];
      transposition = part?.transpositionSemitones ?? 0;
      if (own != null) notes = _atTempoOf(own, score);
    }
    result.add(
      StemTrackNotes(
        track: track,
        position: positions[i],
        score: notes != null && _hasNotes(notes) ? notes : null,
        transpositionSemitones: transposition,
      ),
    );
  }
  return result;
}

/// Dónde están las notas de cada pista en la partitura principal. Manda la
/// pista del paquete: el mezclador se guarda aparte y puede ser anterior.
List<_Placement> _placements(
  HierarchicalScore score,
  List<AudioTrack> tracks,
  SongPackage? package,
) {
  final packaged = {
    for (final t in package?.tracks ?? const <AudioTrack>[]) t.id: t,
  };
  final stored = [
    for (final track in tracks)
      () {
        final own = packaged[track.id];
        final source = own?.scoreStaff != null ? own! : track;
        return (staff: source.scoreStaff, voice: source.scoreVoice);
      }(),
  ];
  if (stored.any((p) => p.staff != null) || package == null) return stored;

  final deduced = _deduceMidiPlacements(score, package.tracks);
  return [for (final track in tracks) deduced[track.id] ?? _nowhere];
}

const _Placement _nowhere = (staff: null, voice: null);

/// Canciones MIDI guardadas sin pentagrama: repite la regla del importador.
/// Si las cuentas no salen, no deduce nada.
Map<String, _Placement> _deduceMidiPlacements(
  HierarchicalScore score,
  List<AudioTrack> tracks,
) {
  final melodic = <String>[];
  final percussion = <String>[];
  for (final track in tracks) {
    if (track.id.startsWith('midi_part_t')) {
      melodic.add(track.id);
    } else if (track.id.startsWith('midi_perc_t')) {
      percussion.add(track.id);
    } else {
      return const {};
    }
  }
  final melodicStaves = score.staffCount - percussion.length;
  // Dos pistas del mismo registro comparten pentagrama con voces 1 y 2.
  final shared = melodicStaves == 1 && melodic.length == 2;
  if (melodicStaves != melodic.length && !shared) return const {};
  return {
    for (var i = 0; i < melodic.length; i++)
      melodic[i]: shared
          ? (staff: 1, voice: i + 1)
          : (staff: i + 1, voice: null),
    for (var j = 0; j < percussion.length; j++)
      percussion[j]: (staff: melodicStaves + j + 1, voice: null),
  };
}

/// La pista que recibe lo que ningún pentagrama reclama; -1 si no hay.
int _mainTrackIndex(
  List<AudioTrack> tracks,
  List<_Placement> placements,
  SongPackage? package,
) {
  bool free(int i) =>
      placements[i].staff == null &&
      package?.findPartById(tracks[i].id) == null;
  for (var i = 0; i < tracks.length; i++) {
    if (_melodyTrackIds.contains(tracks[i].id) && free(i)) return i;
  }
  for (var i = 0; i < tracks.length; i++) {
    if (free(i) && package?.stemScores[tracks[i].id] == null) return i;
  }
  return -1;
}

/// Orden del ADR-0366, punto 2; -1 si ninguna pista puede recibir la nota.
int _ownerOf(HierarchicalNote note, List<_Placement> placements, int main) {
  // 1. Su pentagrama y su voz; una pista sin voz ocupa todo el pentagrama.
  var owner = placements.indexWhere(
    (p) => p.staff == note.staff && p.voice == note.voice,
  );
  if (owner < 0) {
    owner = placements.indexWhere(
      (p) => p.staff == note.staff && p.voice == null,
    );
  }
  // 2. La principal.
  if (owner < 0) owner = main;
  // 3 y 4. La primera de su pentagrama o, si no, la primera con pentagrama.
  if (owner < 0) owner = placements.indexWhere((p) => p.staff == note.staff);
  if (owner < 0) owner = placements.indexWhere((p) => p.staff != null);
  return owner;
}

/// [own] suena con el tempo de [main]. `copyWith` no sirve: no puede dejar
/// `tempoMap` a nulo.
HierarchicalScore _atTempoOf(HierarchicalScore own, HierarchicalScore main) =>
    HierarchicalScore(
      title: own.title,
      measures: own.measures,
      ticksPerQuarter: own.ticksPerQuarter,
      schemaVersion: own.schemaVersion,
      baseBpm: main.baseBpm,
      tempoMap: main.tempoMap,
    );

/// Mismo criterio de silencio que `extractScoreEvents`.
bool _hasNotes(HierarchicalScore score) => score.measures.any(
  (m) => m.notes.any(
    (n) =>
        !n.isRest &&
        n.noteName.isNotEmpty &&
        n.noteName != '--' &&
        n.noteName.toLowerCase() != 'rest',
  ),
);
