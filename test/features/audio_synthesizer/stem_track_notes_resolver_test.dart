import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_track_notes_resolver.dart';
import 'package:tunner/features/mixer/domain/mixer_track_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/ensemble_decomposition_entities.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';

import 'stem_export_test_support.dart';

HierarchicalNote _note(String name, {int staff = 1, int voice = 1}) =>
    HierarchicalNote.note(
      startTick: 0,
      durationTicks: 4,
      noteName: name,
      staff: staff,
      voice: voice,
    );

HierarchicalScore _score(
  List<HierarchicalNote> notes, {
  int staffCount = 1,
  int baseBpm = testBpm,
}) => HierarchicalScore(
  title: 'S',
  baseBpm: baseBpm,
  staffCount: staffCount,
  measures: [
    MeasureEntity(
      index: 0,
      timeSignature: TimeSignature.commonTime44,
      notes: notes,
    ),
  ],
);

AudioTrack _track(String id, {int? staff, int? voice}) => AudioTrack(
  id: id,
  title: id,
  instrumentIcon: 'music_note',
  scoreStaff: staff,
  scoreVoice: voice,
);

SongPackage _package(
  HierarchicalScore score,
  List<AudioTrack> tracks, {
  Map<String, HierarchicalScore> stemScores = const {},
  List<InstrumentPartEntity> parts = const [],
}) => SongPackage(
  id: 'p',
  title: 'S',
  composer: 'x',
  genre: MusicGenre.classical,
  difficulty: SongDifficulty.beginner,
  defaultBpm: testBpm,
  score: score,
  tracks: tracks,
  stemScores: stemScores,
  instrumentParts: parts,
);

/// Nombres de las notas de cada pista; `null` si no tiene ninguna.
Map<String, List<String>?> _resolve(
  HierarchicalScore score,
  List<AudioTrack> tracks, {
  SongPackage? package,
}) => {
  for (final r in resolveStemTrackNotes(
    score: score,
    mixerTracks: tracks,
    package: package,
    title: 'Canción',
  ))
    r.track.id: r.score?.measures
        .expand((m) => m.notes)
        .map((n) => n.noteName)
        .toList(),
};

void main() {
  group('Reparto de notas', () {
    test('primero, la pista de su pentagrama y su voz', () {
      final score = _score([_note('C4'), _note('D4', voice: 2)]);
      expect(
        _resolve(score, [
          _track('a', staff: 1, voice: 1),
          _track('b', staff: 1, voice: 2),
        ]),
        {
          'a': ['C4'],
          'b': ['D4'],
        },
      );
    });

    test('después, la principal: también lo de un pentagrama sin pista', () {
      final score = _score([_note('C4'), _note('E4', staff: 3)]);
      expect(_resolve(score, [_track('bass', staff: 2), _track('melody')]), {
        'bass': null,
        'melody': ['C4', 'E4'],
      });
    });

    test('sin principal, la primera de su pentagrama o con pentagrama', () {
      final score = _score([
        _note('C4', voice: 3),
        _note('D4', staff: 2),
        _note('E4', staff: 9),
      ]);
      expect(
        _resolve(score, [
          _track('a', staff: 2, voice: 1),
          _track('b', staff: 1, voice: 1),
        ]),
        {
          'a': ['D4', 'E4'],
          'b': ['C4'],
        },
      );
    });

    test('la principal es la de melodía y, si no, la primera libre', () {
      final score = _score([_note('C4')]);
      expect(_resolve(score, [_track('a'), _track('violins')]), {
        'a': null,
        'violins': ['C4'],
      });
      final own = _score([_note('G2')]);
      final package = _package(
        score,
        [_track('bajo'), _track('voz')],
        stemScores: {'bajo': own},
      );
      expect(_resolve(score, package.tracks, package: package), {
        'bajo': ['G2'],
        'voz': ['C4'],
      });
    });

    test('la parte manda sobre la partitura propia y dice cuánto baja', () {
      final score = _score([_note('C4')]);
      final package = _package(
        score,
        [_track('melody')],
        stemScores: {
          'melody': _score([_note('A4')]),
        },
        parts: [
          InstrumentPartEntity(
            partId: 'melody',
            instrumentId: 'bb_clarinet',
            instrumentName: 'Clarinete',
            clef: InstrumentClef.treble,
            transpositionSemitones: -2,
            role: EnsembleVoiceRole.sopranoLead,
            score: _score([_note('D4')]),
          ),
        ],
      );
      final track = resolveStemTrackNotes(
        score: score,
        mixerTracks: package.tracks,
        package: package,
        title: 'S',
      ).single;
      expect(track.score!.measures.single.notes.single.noteName, 'D4');
      expect(track.transpositionSemitones, -2);
    });

    test('la partitura propia suena con el tempo de la principal', () {
      final score = _score([_note('C4')], baseBpm: 90);
      final package = _package(
        score,
        [_track('melody'), _track('bajo')],
        stemScores: {
          'bajo': _score([_note('G2')], baseBpm: 60),
        },
      );
      final bass = resolveStemTrackNotes(
        score: score,
        mixerTracks: package.tracks,
        package: package,
        title: 'S',
      ).last;
      expect(bass.score!.baseBpm, 90);
      expect(bass.score!.tempoMap, isNull);
    });

    test('el pentagrama del paquete manda sobre el del mezclador', () {
      final score = _score([_note('C4'), _note('D4', staff: 2)]);
      final package = _package(score, [
        _track('a', staff: 2),
        _track('b', staff: 1),
      ]);
      // El mezclador se guardó antes: sin pentagrama en una y viejo en otra.
      expect(
        _resolve(score, [_track('a'), _track('b', staff: 7)], package: package),
        {
          'a': ['D4'],
          'b': ['C4'],
        },
      );
    });

    test('la toma grabada no es una pista de notas', () {
      final score = _score([_note('C4')]);
      expect(_resolve(score, [_track('recorded_take'), _track('a')]), {
        'a': ['C4'],
      });
      expect(_resolve(score, [_track('recorded_take')]), {
        'partitura': ['C4'],
      });
    });

    test('sin pistas, una sola con el título y toda la partitura', () {
      final score = _score([_note('C4'), _note('D4', staff: 2)]);
      final track = resolveStemTrackNotes(
        score: score,
        mixerTracks: const [],
        title: 'Canción',
      ).single;
      expect(track.track.id, 'partitura');
      expect(track.track.title, 'Canción');
      expect(track.score!.measures.single.notes, hasLength(2));
      expect(_resolve(_score([]), const []), {'partitura': null});
    });
  });

  test('la transposición no cambia el instrumento de percusión', () {
    final score = _score([
      HierarchicalNote.percussion(
        startTick: 0,
        durationTicks: 4,
        noteName: 'Acoustic Snare',
        midiPitch: 38,
      ),
    ]);
    final events = OfflineScoreWavRenderer.extractScoreEvents(
      score: score,
      bpm: testBpm,
      bank: 128,
      transpositionSemitones: -2,
    );
    expect(events.single.midiPitch, 38);
  });

  group('Canciones MIDI guardadas antes', () {
    final notes = [_note('C5'), _note('E4', staff: 2), _note('G3', staff: 3)];

    SongPackage saved(List<String> ids, int staffCount) => _package(
      _score(notes, staffCount: staffCount),
      [for (final id in ids) _track(id)],
      stemScores: {
        for (final id in ids) id: _score([_note('A1')]),
      },
    );

    test('deduce los pentagramas de melodía y percusión', () {
      final p = saved([
        'midi_part_t1_c0',
        'midi_part_t2_c1',
        'midi_perc_t3_c9',
      ], 3);
      expect(_resolve(p.score, p.tracks, package: p), {
        'midi_part_t1_c0': ['C5'],
        'midi_part_t2_c1': ['E4'],
        'midi_perc_t3_c9': ['G3'],
      });
    });

    test('deduce dos pistas en un pentagrama, con voces 1 y 2', () {
      final score = _score([_note('C5'), _note('E4', voice: 2)]);
      final p = _package(score, [
        _track('midi_part_t1_c0'),
        _track('midi_part_t2_c1'),
      ]);
      expect(_resolve(score, p.tracks, package: p), {
        'midi_part_t1_c0': ['C5'],
        'midi_part_t2_c1': ['E4'],
      });
    });

    test('no deduce si las cuentas no salen o hay otra pista', () {
      for (final p in [
        saved(['midi_part_t1_c0', 'midi_part_t2_c1'], 3),
        saved(['midi_part_t1_c0', 'midi_part_t2_c1', 'extra'], 3),
      ]) {
        final resolved = _resolve(p.score, p.tracks, package: p);
        expect(resolved['midi_part_t1_c0'], ['A1']);
        expect(resolved['midi_part_t2_c1'], ['A1']);
      }
    });
  });

  group('AudioTrack', () {
    test('guarda el pentagrama y la voz', () {
      final track = _track('a', staff: 2, voice: 3);
      final read = AudioTrack.fromMap(
        jsonDecode(jsonEncode(track.toMap())) as Map<String, dynamic>,
      );
      expect(read, track);
      expect(read.hashCode, track.hashCode);
      expect((read.scoreStaff, read.scoreVoice), (2, 3));
      expect(track.copyWith(volume: 0.5).scoreStaff, 2);
      expect(track, isNot(_track('a', staff: 2)));
      expect(track, isNot(_track('a', voice: 3)));
    });

    test('sin ellos no escribe las claves y se lee igual', () {
      final track = _track('a');
      expect(track.toMap().keys, isNot(contains('scoreStaff')));
      expect(track.toMap().keys, isNot(contains('scoreVoice')));
      final read = AudioTrack.fromMap(track.toMap());
      expect(read, track);
      expect(read.scoreStaff, isNull);
    });
  });

  group('Importadores', () {
    List<(int?, int?)> placements(SongPackage p) => [
      for (final t in p.tracks) (t.scoreStaff, t.scoreVoice),
    ];

    test('MIDI: un pentagrama por pista, la percusión detrás', () async {
      final song = await importMidi([
        (channel: 9, notes: line([38])),
        (channel: 0, notes: line(highLine)),
        (channel: 1, notes: line(middleLine)),
        (channel: 2, notes: line(lowLine)),
      ]);
      expect(
        {for (final t in song.tracks) t.midiChannel: t.scoreStaff},
        {10: 4, 1: 1, 2: 2, 3: 3},
      );
      expect(song.tracks.map((t) => t.scoreVoice), everyElement(isNull));
    });

    test('MIDI: la voz solo si comparten pentagrama', () async {
      final shared = await importMidi([
        (channel: 0, notes: line(highLine)),
        (channel: 1, notes: line(middleLine)),
      ]);
      expect(placements(shared), [(1, 1), (1, 2)]);
      final apart = await importMidi([
        (channel: 0, notes: line(highLine)),
        (channel: 1, notes: line(const [40, 41])),
      ]);
      expect(placements(apart), [(1, null), (2, null)]);
    });

    test('ABC con percusión: cada pista, su pentagrama', () async {
      const abc =
          'X: 1\nM: 4/4\nL: 1/4\nK: C\nV:1 clef=treble\nV:2 clef=perc\n'
          '[V:1] C D E F |]\n[V:2]\n%%MIDI channel 10\nF c F c |]';
      final song = (await AbcScoreParser().parseScoreData(
        bytes: Uint8List.fromList(utf8.encode(abc)),
        fileName: 'a.abc',
      )).package;
      expect(placements(song), [(1, null), (2, null)]);
    });
  });
}
