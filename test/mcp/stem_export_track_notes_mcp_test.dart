import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/mixer/domain/mixer_track_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

import '../features/audio_synthesizer/stem_export_test_support.dart';

void main() {
  late Directory tempDir;
  late TunnerHeadlessFacade facade;
  late McpDispatcher dispatcher;
  var id = 1;

  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> args,
  ) async {
    final resp = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: id++,
        method: 'tools/call',
        params: {'name': name, 'arguments': args},
      ),
    );
    expect(resp!.error, isNull, reason: '$name: ${resp.error?.message}');
    expect(resp.result!['isError'], isFalse, reason: '${resp.result}');
    final content = resp.result!['content'] as List<dynamic>;
    final first = content.first as Map<String, dynamic>;
    return jsonDecode(first['text'] as String) as Map<String, dynamic>;
  }

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('tunner_stems_');
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: tempDir,
      logger: const NoOpStudioLogger(),
    );
    dispatcher = McpDispatcher(
      registry: TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: true,
      ),
      logger: const NoOpStudioLogger(),
    );
    await dispatcher.dispatch(
      const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
    );
  });

  tearDown(() {
    facade.dispose();
    tempDir.deleteSync(recursive: true);
  });

  void activate(SongPackage package) => facade.setActiveScore(
    package.score,
    scoreId: package.id,
    composer: package.composer,
    songPackage: package,
    transitionLabel: 'test',
  );

  Future<Map<String, dynamic>> export([
    Map<String, dynamic> extra = const {},
  ]) => call('tunner_export_stems_and_midi', {
    'bpm': 120,
    'trackTitle': 'T',
    'sampleRate': 8000,
    ...extra,
  });

  List<String> stems(Map<String, dynamic> data) => [
    for (final f in data['files'] as List<dynamic>)
      if (((f as Map<String, dynamic>)['fileName'] as String).startsWith(
        'stem_',
      ))
        f['fileName'] as String,
  ];

  List<AudioTrack> tracks() => facade.scoreSession.activeSongPackage!.tracks;

  test(
    'exporta las pistas de la canción activa y dice cuáles faltan',
    () async {
      activate(SongDecomposerService.getCuratedLibrary().first);
      final data = await export();
      expect(stems(data), [
        'stem_01_violins.wav',
        'stem_04_metronome_click.wav',
      ]);
      expect(data['tracksWithoutNotes'], [
        'Bajo Continuo / Cello',
        'Clave / Armonía',
      ]);
    },
  );

  test('con scoreJson, una sola pista', () async {
    activate(SongDecomposerService.getCuratedLibrary().first);
    final data = await export({
      'scoreJson': SongDecomposerService.getCuratedLibrary()[1].score.toMap(),
    });
    expect(stems(data), [
      'stem_01_partitura.wav',
      'stem_02_metronome_click.wav',
    ]);
    expect(data['tracksWithoutNotes'], isEmpty);
  });

  test('una canción MIDI con percusión se exporta con su MIDI', () async {
    activate(
      await importMidi([
        (channel: 0, notes: line(highLine)),
        (channel: 9, notes: line(const [38])),
      ]),
    );
    final data = await export({'includeMetronomeTrack': false});
    expect(stems(data), hasLength(2));
  });

  test('el generador de ritmo no usa un pentagrama ocupado', () async {
    await call('tunner_project_new', {'title': 'Piano', 'staffCount': 2});
    await call('tunner_part_add', {'name': 'Piano'});
    final data = await call('tunner_groove_generate', {'style': 'root_fifth'});
    expect((data['bassStaff'], data['drumStaff']), (3, 4));
    expect(data['staffCount'], 4);
    expect(tracks().map((t) => t.toMap()['scoreStaff']), [1, 3, 4]);
  });

  test('una parte nueva lleva su pentagrama si está libre', () async {
    await call('tunner_project_new', {'title': 'P'});
    await call('tunner_part_add', {'name': 'Uno'});
    await call('tunner_part_add', {'name': 'Dos'});
    expect(tracks().map((t) => t.toMap()['scoreStaff']), [1, 2]);

    final score = facade.activeScore!;
    facade.updateActiveScore(
      score.copyWith(
        staffCount: 3,
        measures: [
          for (final m in score.measures)
            m.copyWith(
              notes: [
                ...m.notes,
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 960,
                  noteName: 'C3',
                  staff: 3,
                ),
              ],
            ),
        ],
      ),
      transitionLabel: 'test',
    );
    await call('tunner_part_add', {'name': 'Tres'});
    expect(tracks().last.toMap()['scoreStaff'], isNull);
  });

  test('armonizar da a cada pista nueva su pentagrama', () async {
    await call('tunner_project_new', {'title': 'Coral', 'measureCount': 1});
    await call('tunner_harmonize', {'style': 'chorale'});
    expect(tracks().map((t) => t.toMap()['scoreStaff']), [1, 2, 3, 4]);
  });

  test('descomponer con mergeStems da a cada pista su pentagrama', () async {
    await call('tunner_song_decompose', {
      'title': 'D',
      'timeSignature': '4/4',
      'bpm': 100,
      'melodyNotation': 'La4:4 Do5:4 Mi5:4 La4:4',
    });
    expect(tracks().map((t) => t.toMap()['scoreStaff']), [1, 2, 3, 4]);
  });
}
