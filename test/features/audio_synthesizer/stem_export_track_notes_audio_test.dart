import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/exercise_generator/domain/algorithmic_exercise_generator.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/mixer/domain/mixer_track_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/ensemble_decomposition_entities.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';

import 'stem_export_test_support.dart';

void main() {
  // Lo que se espera sale del material de cada prueba, nunca del reparto.
  group('Las notas de cada archivo exportado', () {
    test('canciones de fábrica de melodía: un solo archivo', () async {
      final songs = SongDecomposerService.getCuratedLibrary().where(
        (s) => s.instrumentParts.isEmpty,
      );
      expect(songs, hasLength(3));
      for (final song in songs) {
        final package = firstMeasures(song, 1);
        final stems = stemsOf(await exportFromApp(package));
        expect(stems, hasLength(1), reason: song.id);
        // La melodía es la primera pista de todas.
        expect(stems.single.fileName, 'stem_01_${package.tracks.first.id}.wav');
        expectSounds(stems.single, written(package.score));
      }
    });

    test('canciones de fábrica de conjunto: un archivo por parte', () async {
      final songs = SongDecomposerService.getCuratedLibrary().where(
        (s) => s.instrumentParts.isNotEmpty,
      );
      expect(songs, hasLength(3));
      for (final song in songs) {
        final parts = [
          for (final part in song.instrumentParts)
            part.copyWith(
              score: part.score.copyWith(
                measures: part.score.measures.take(1).toList(),
              ),
            ),
        ];
        final stems = stemsOf(
          await exportFromApp(
            firstMeasures(song, 1).copyWith(instrumentParts: parts),
          ),
        );
        expect(stems, hasLength(parts.length), reason: song.id);
        for (final (i, part) in parts.indexed) {
          expectSounds(
            stems[i],
            written(part.score, shift: part.transpositionSemitones),
          );
        }
      }
    });

    test('descomposición: cada pista con lo suyo', () async {
      final base = SongDecomposerService.getCuratedLibrary().first;
      final d = SongDecomposerService.decomposeCustomScore(
        title: 'Descompuesta',
        composer: 'x',
        bpm: testBpm,
        timeSignature: base.score.measures.first.timeSignature,
        measures: base.score.measures.take(1).toList(),
      );
      final stems = stemsOf(await exportFromApp(d));
      expect(stems, hasLength(4));
      expectSounds(stems[0], written(d.score));
      expectSounds(stems[1], written(d.stemScores['harmony_stem']!));
      expectSounds(stems[2], written(d.stemScores['bass_stem']!));
      expectHits(stems[3], {
        for (final n in written(d.stemScores['rhythm_stem']!)) n.start.round(),
      }, 4);
    });

    const threeAndDrums = [
      (channel: 0, notes: [(0, 72), (1, 74), (2, 76), (3, 77)]),
      (channel: 1, notes: [(0, 64), (1, 65), (2, 67), (3, 69)]),
      (channel: 2, notes: [(0, 59), (1, 57), (2, 53), (3, 52)]),
      (channel: 9, notes: [(0, 38), (2, 38)]),
    ];

    Future<void> expectMelodicStems(
      SongPackage package,
      List<List<int>> lines,
    ) async {
      final stems = stemsOf(await exportFromApp(package));
      expect(stems, hasLength(lines.length + 1));
      for (var i = 0; i < lines.length; i++) {
        expectSounds(stems[i], [
          for (var b = 0; b < 4; b++)
            (start: b.toDouble(), length: 1.0, midi: lines[i][b]),
        ]);
      }
      expectHits(stems.last, {0, 2}, 4);
    }

    /// El usuario cambia en la partitura principal el primer Mi4 por un Re4.
    SongPackage edit(SongPackage p) => p.copyWith(
      score: p.score.copyWith(
        measures: [
          for (final m in p.score.measures)
            m.copyWith(
              notes: [
                for (final n in m.notes)
                  !n.isRest && midiOf(n) == 64 ? n.copyWith(noteName: 'D4') : n,
              ],
            ),
        ],
      ),
    );

    /// La canción tal como se guardaba antes de este cambio.
    SongPackage savedBefore(SongPackage p) => p.copyWith(
      tracks: [
        for (final t in p.tracks)
          AudioTrack.fromMap(
            t.toMap()
              ..remove('scoreStaff')
              ..remove('scoreVoice'),
          ),
      ],
    );

    const edited = [62, 65, 67, 69];

    test('MIDI con tres pistas melódicas y percusión', () async {
      final song = await importMidi(threeAndDrums);
      await expectMelodicStems(song, [highLine, middleLine, lowLine]);
      await expectMelodicStems(edit(song), [highLine, edited, lowLine]);
    });

    test('MIDI guardado antes, también después de editar', () async {
      final song = savedBefore(await importMidi(threeAndDrums));
      await expectMelodicStems(song, [highLine, middleLine, lowLine]);
      await expectMelodicStems(edit(song), [highLine, edited, lowLine]);
    });

    test('MIDI con dos pistas en el mismo pentagrama', () async {
      final song = await importMidi(threeAndDrums.sublist(0, 2));
      expect(song.score.staffCount, 1);
      for (final package in [song, savedBefore(song)]) {
        for (final (p, second) in [
          (package, middleLine),
          (edit(package), edited),
        ]) {
          final stems = stemsOf(await exportFromApp(p));
          expect(stems, hasLength(2));
          for (final (i, pitches) in [highLine, second].indexed) {
            expectSounds(stems[i], [
              for (var b = 0; b < 4; b++)
                (start: b.toDouble(), length: 1.0, midi: pitches[b]),
            ]);
          }
        }
      }
    });

    test('una pista más larga que la melodía suena entera', () async {
      HierarchicalScore score(List<String> names) => HierarchicalScore(
        title: 'S',
        baseBpm: testBpm,
        measures: [
          for (final (i, name) in names.indexed)
            MeasureEntity(
              index: i,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 16,
                  noteName: name,
                ),
              ],
            ),
        ],
      );
      final base = SongDecomposerService.getCuratedLibrary().first;
      final song = base.copyWith(
        score: score(['C5']),
        tracks: [
          for (final id in const ['melody', 'bajo'])
            AudioTrack(id: id, title: id, instrumentIcon: 'music_note'),
        ],
        stemScores: {
          'bajo': score(['G3', 'A3']),
        },
      );
      final stems = stemsOf(await exportFromApp(song));
      expectSounds(stems[1], written(song.stemScores['bajo']!));
    });

    test(
      'la mezcla suma las notas de todas las pistas y ninguna más',
      () async {
        final song = await importMidi(threeAndDrums.sublist(0, 3));
        final result = await exportFromApp(song, master: true);
        expectSounds(
          result.files.firstWhere((f) => f.fileName.contains('master')),
          [
            for (final pitches in [highLine, middleLine, lowLine])
              for (var b = 0; b < 4; b++)
                (start: b.toDouble(), length: 1.0, midi: pitches[b]),
          ],
        );
      },
    );

    test('ABC con percusión', () async {
      const abc = '''X: 1
T: Melodia y bateria
M: 4/4
L: 1/4
Q: 1/4=30
K: C
V:1 clef=treble
V:2 clef=perc
[V:1] C D E F |]
[V:2]
%%MIDI channel 10
F z F z |]''';
      final song = (await AbcScoreParser().parseScoreData(
        bytes: Uint8List.fromList(utf8.encode(abc)),
        fileName: 'a.abc',
      )).package;
      final stems = stemsOf(await exportFromApp(song));
      expect(stems, hasLength(2));
      expectSounds(stems[0], [
        for (final (b, midi) in const [60, 62, 64, 65].indexed)
          (start: b.toDouble(), length: 1.0, midi: midi),
      ]);
      expectHits(stems[1], {0, 2}, 4);
    });

    test('un clarinete en Si bemol suena a la altura real', () async {
      final base = SongDecomposerService.getCuratedLibrary().first;
      final song = SongDecomposerService.decomposeForInstruments(
        title: 'Conjunto',
        composer: 'x',
        bpm: testBpm,
        timeSignature: base.score.measures.first.timeSignature,
        measures: base.score.measures.take(1).toList(),
        slots: const [
          EnsembleSlotEntity(
            slotId: 'flauta',
            instrument: InstrumentProfileEntity.flute,
            role: EnsembleVoiceRole.sopranoLead,
          ),
          EnsembleSlotEntity(
            slotId: 'clarinete',
            instrument: InstrumentProfileEntity.bbClarinet,
            role: EnsembleVoiceRole.innerHarmony,
          ),
        ],
      );
      final stems = stemsOf(await exportFromApp(song));
      expect(stems, hasLength(2));
      expectSounds(stems[0], written(song.instrumentParts[0].score));
      // Escrito en Si bemol: suena dos semitonos por debajo.
      expectSounds(stems[1], written(song.instrumentParts[1].score, shift: -2));
    });

    test('ejercicio sin pistas: un archivo y la mezcla se oye', () async {
      final song = firstMeasures(
        AlgorithmicExerciseGenerator().generate(
          rootNote: 'C4',
          type: ExerciseType.values.first,
          bpm: testBpm,
        ),
        1,
      );
      expect(song.tracks, isEmpty);
      final result = await exportFromApp(song, master: true);
      expectSounds(stemsOf(result).single, written(song.score));
      final master = samplesOf(
        result.files.firstWhere((f) => f.fileName.contains('master')),
      );
      expect(master.fold<double>(0, (a, s) => math.max(a, s.abs())), isNonZero);
    });
  });
}
