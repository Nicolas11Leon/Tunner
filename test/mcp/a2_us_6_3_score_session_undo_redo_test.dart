import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/mcp/facade/score_session.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/importers_omr_mcp_module.dart';
import 'package:tunner/mcp/modules/notation_editor_mcp_module.dart';
import 'package:tunner/mcp/modules/project_library_mcp_module.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';

HierarchicalScore _makeTestScore({
  required String title,
  int bpm = 120,
  String noteName = 'Do4',
  int staffCount = 1,
}) {
  return HierarchicalScore(
    title: title,
    baseBpm: bpm,
    staffCount: staffCount,
    measures: [
      MeasureEntity(
        index: 0,
        timeSignature: TimeSignature.commonTime44,
        notes: [
          for (int s = 1; s <= staffCount; s++)
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: 16,
              noteName: noteName,
              staff: s,
              voice: 1,
            ),
        ],
      ),
    ],
  );
}

void main() {
  late Directory tempWorkspace;
  late TunnerHeadlessFacade facade;
  late McpRegistry registry;
  late McpDispatcher dispatcher;
  final List<(String, Map<String, dynamic>)> ipcEvents = [];
  int nextId = 1;

  Future<Map<String, dynamic>> callTool(
    String name, [
    Map<String, dynamic> arguments = const {},
  ]) async {
    final response = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: nextId++,
        method: 'tools/call',
        params: {'name': name, 'arguments': arguments},
      ),
    );
    expect(response, isNotNull);
    expect(
      response!.error,
      isNull,
      reason: 'Tool $name returned RPC error: ${response.error?.toJson()}',
    );
    final result = response.result!;
    expect(
      result['isError'],
      isFalse,
      reason: 'Tool $name returned tool error: ${result['content']}',
    );
    return (result['structuredData'] as Map<String, dynamic>?) ?? const {};
  }

  Future<Map<String, dynamic>> readResourceJson(String uri) async {
    final response = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: nextId++,
        method: 'resources/read',
        params: {'uri': uri},
      ),
    );
    expect(response, isNotNull);
    expect(response!.error, isNull);
    final contents = response.result!['contents'] as List<dynamic>;
    final first = contents.first as Map<String, dynamic>;
    return jsonDecode(first['text'] as String) as Map<String, dynamic>;
  }

  setUp(() async {
    ipcEvents.clear();
    nextId = 1;
    tempWorkspace = await Directory.systemTemp.createTemp(
      'tunner_a2_us_6_3_test_',
    );
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: tempWorkspace,
      logger: const NoOpStudioLogger(),
      onIpcEvent: (event, payload) => ipcEvents.add((event, payload)),
    );
    registry = McpRegistry();
    registry.registerModule(NotationEditorMcpModule(facade: facade));
    registry.registerModule(ImportersOmrMcpModule(facade: facade));
    registry.registerModule(ProjectLibraryMcpModule(facade: facade));
    dispatcher = McpDispatcher(
      registry: registry,
      logger: const NoOpStudioLogger(),
    );
    await dispatcher.dispatch(
      const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
    );
  });

  tearDown(() async {
    facade.dispose();
    if (await tempWorkspace.exists()) {
      await tempWorkspace.delete(recursive: true);
    }
  });

  group('A2-US-6.3 (#361) Central ScoreSession Multi-Score & Unified Undo/Redo', () {
    test(
      'manages multiple scores indexed by scoreId and records setActiveScore transitions in unified undo/redo',
      () {
        final session = facade.scoreSession;
        expect(session, isA<ScoreSession>());
        expect(facade.activeScore, isNull);
        expect(facade.activeScoreId, isNull);
        expect(session.canUndo, isFalse);
        expect(session.canRedo, isFalse);

        final scoreA0 = _makeTestScore(title: 'Partitura A', noteName: 'Do4');
        final scoreA1 = _makeTestScore(title: 'Partitura A', noteName: 'Re4');
        final scoreB0 = _makeTestScore(
          title: 'Partitura B',
          bpm: 96,
          noteName: 'Sol4',
        );

        // 1. Activate Score A
        facade.setActiveScore(
          scoreA0,
          scoreId: 'score_a',
          composer: 'J.S. Bach',
        );
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA0);
        expect(facade.activeComposer, 'J.S. Bach');
        expect(session.scoreCount, 1);
        expect(session.undoCount, 1);

        // 2. Mutate Score A in place
        facade.updateActiveScore(scoreA1);
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA1);
        expect(facade.activeComposer, 'J.S. Bach');
        expect(session.undoCount, 2);

        // 3. Activate Score B under distinct scoreId without losing Score A
        facade.setActiveScore(
          scoreB0,
          scoreId: 'score_b',
          composer: 'W.A. Mozart',
        );
        expect(facade.activeScoreId, 'score_b');
        expect(facade.activeScore, scoreB0);
        expect(facade.activeComposer, 'W.A. Mozart');
        expect(session.scoreCount, 2);
        expect(session.scoreIds, ['score_a', 'score_b']);
        expect(session.getScore('score_a'), scoreA1);
        expect(session.undoCount, 3);

        // 4. Switch back to Score A via selectActiveScore without losing Score B
        expect(facade.selectActiveScore('score_a'), isTrue);
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA1);
        expect(facade.activeComposer, 'J.S. Bach');
        expect(session.getScore('score_b'), scoreB0);
        expect(session.undoCount, 4);

        // Selecting unknown scoreId must be a safe no-op
        expect(facade.selectActiveScore('unknown_id'), isFalse);
        expect(session.undoCount, 4);

        // 5. Clear active score while preserving indexed entries
        facade.setActiveScore(null);
        expect(facade.activeScore, isNull);
        expect(facade.activeScoreId, isNull);
        expect(session.scoreCount, 2);
        expect(session.undoCount, 5);

        // 6. Deterministic undo all the way back to initial empty state
        expect(facade.undoScore(), isTrue); // -> score_a (A1)
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA1);
        expect(facade.activeComposer, 'J.S. Bach');

        expect(facade.undoScore(), isTrue); // -> score_b (B0)
        expect(facade.activeScoreId, 'score_b');
        expect(facade.activeScore, scoreB0);
        expect(facade.activeComposer, 'W.A. Mozart');

        expect(facade.undoScore(), isTrue); // -> score_a (A1)
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA1);

        expect(facade.undoScore(), isTrue); // -> score_a (A0)
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA0);

        expect(facade.undoScore(), isTrue); // -> null
        expect(facade.activeScoreId, isNull);
        expect(facade.activeScore, isNull);
        expect(session.canUndo, isFalse);
        expect(session.redoCount, 5);

        // 7. Deterministic redo all the way forward
        expect(facade.redoScore(), isTrue); // -> score_a (A0)
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA0);

        expect(facade.redoScore(), isTrue); // -> score_a (A1)
        expect(facade.activeScore, scoreA1);

        expect(facade.redoScore(), isTrue); // -> score_b (B0)
        expect(facade.activeScoreId, 'score_b');
        expect(facade.activeScore, scoreB0);
        expect(facade.activeComposer, 'W.A. Mozart');

        expect(facade.redoScore(), isTrue); // -> score_a (A1)
        expect(facade.activeScoreId, 'score_a');
        expect(facade.activeScore, scoreA1);

        expect(facade.redoScore(), isTrue); // -> null
        expect(facade.activeScoreId, isNull);
        expect(session.canRedo, isFalse);

        // Verify IPC notifications carried scoreId metadata
        final scoreEvents = ipcEvents
            .where((e) => e.$1 == 'ui.score.updated')
            .toList();
        expect(scoreEvents, isNotEmpty);
        expect(scoreEvents.first.$2['scoreId'], 'score_a');
      },
    );

    test(
      'NotationEditorMcpModule, ProjectLibraryMcpModule and ImportersOmrMcpModule share unified ScoreSession undo/redo without leaking id or composer',
      () async {
        // 1. Create Score A via NotationEditorMcpModule
        final createdA = await callTool('tunner_score_create', {
          'scoreId': 'estudio_a',
          'title': 'Estudio A',
          'composer': 'Compositor A',
          'bpm': 100,
          'timeSignature': '4/4',
          'measureCount': 1,
        });
        expect(createdA['scoreId'], 'estudio_a');
        expect(createdA['composer'], 'Compositor A');

        await callTool('tunner_score_insert_note', {
          'measureIndex': 0,
          'startTick': 0,
          'durationTicks': 4,
          'noteName': 'Sol4',
          'staff': 1,
          'voice': 1,
        });

        // 2. Import Score B via ImportersOmrMcpModule (ABC) - must NOT leak id/composer from Score A
        const abcSample = '''
X: 1
T: Melodia Importada
M: 4/4
L: 1/4
Q: 1/4=112
K: C
C D E F |]
''';
        await callTool('tunner_import_score', {
          'fileName': 'melodia.abc',
          'textContent': abcSample,
          'loadAsActive': true,
        });

        final activeAfterImport = await readResourceJson(
          'tunner://score/active',
        );
        expect(activeAfterImport['id'], isNot('estudio_a'));
        expect(activeAfterImport['composer'], isNot('Compositor A'));
        expect(activeAfterImport['title'], 'Melodia Importada');
        final importedId = activeAfterImport['id'] as String;

        // Score A must still be preserved inside ScoreSession
        expect(facade.scoreSession.containsScore('estudio_a'), isTrue);
        expect(facade.scoreSession.scoreCount, 2);

        // 3. Load curated song C via ProjectLibraryMcpModule
        await callTool('tunner_library_load_song', {
          'songId': 'pachelbel_canon',
        });
        final activeAfterLibrary = await readResourceJson(
          'tunner://score/active',
        );
        expect(activeAfterLibrary['id'], 'pachelbel_canon');
        expect(facade.scoreSession.scoreCount, 3);

        // 4. Unified MCP undo reverts cleanly from pachelbel_canon -> imported ABC -> estudio_a (with Sol4)
        final undo1 = await callTool('tunner_score_undo');
        expect(undo1['applied'], isTrue);
        expect(undo1['activeScoreId'], importedId);
        expect(facade.activeScore!.title, 'Melodia Importada');

        final undo2 = await callTool('tunner_score_undo');
        expect(undo2['applied'], isTrue);
        expect(undo2['activeScoreId'], 'estudio_a');
        expect(facade.activeScore!.title, 'Estudio A');
        expect(facade.activeComposer, 'Compositor A');
        expect(facade.activeScore!.measures.first.notes.first.noteName, 'Sol4');

        // 5. Redo deterministically restores imported ABC and pachelbel_canon
        final redo1 = await callTool('tunner_score_redo');
        expect(redo1['applied'], isTrue);
        expect(redo1['activeScoreId'], importedId);

        final redo2 = await callTool('tunner_score_redo');
        expect(redo2['applied'], isTrue);
        expect(redo2['activeScoreId'], 'pachelbel_canon');

        // 6. Switch back to estudio_a via ScoreSession and verify history resource
        expect(facade.selectActiveScore('estudio_a'), isTrue);
        final historyStatus = await readResourceJson(
          'tunner://score/history/status',
        );
        expect(historyStatus['activeScoreId'], 'estudio_a');
        expect(historyStatus['scoreCount'], 3);
        expect(historyStatus['canUndo'], isTrue);
        expect(
          historyStatus['scoreIds'],
          containsAll(['estudio_a', importedId, 'pachelbel_canon']),
        );
      },
    );

    test(
      'supports and preserves independent numbered voices per staff across edits, exports, and undo/redo',
      () async {
        // 1. Create a 2-staff score: each staff must initialize with voice 1 (no ghost voice 2 on staff 2)
        await callTool('tunner_score_create', {
          'scoreId': 'poly_staves',
          'title': 'Duetos por Pentagrama',
          'timeSignature': '4/4',
          'measureCount': 1,
          'staffCount': 2,
        });

        final initialM0 = await callTool('tunner_score_get_measure', {
          'measureIndex': 0,
        });
        final initialNotes = (initialM0['notes'] as List)
            .cast<Map<String, dynamic>>();
        expect(initialNotes.length, 2);
        expect(
          initialNotes.map((n) => (n['staff'], n['voice'])).toList(),
          equals([(1, 1), (2, 1)]),
        );

        // 2. Insert note in (staff: 2, voice: 1) -> replaces staff 2 voice 1 rest cleanly (no orphan voice)
        await callTool('tunner_score_insert_note', {
          'measureIndex': 0,
          'startTick': 0,
          'durationTicks': 16,
          'noteName': 'Do3',
          'staff': 2,
          'voice': 1,
        });
        final afterStaff2V1 = await callTool('tunner_score_get_measure', {
          'measureIndex': 0,
        });
        final staff2NotesAfterV1 = (afterStaff2V1['notes'] as List)
            .cast<Map<String, dynamic>>()
            .where((n) => n['staff'] == 2)
            .toList();
        expect(staff2NotesAfterV1.length, 1);
        expect(staff2NotesAfterV1.first['voice'], 1);
        expect(staff2NotesAfterV1.first['noteName'], 'Do3');

        // 3. Add independent voice 2 on staff 1 AND independent voice 2 on staff 2
        await callTool('tunner_score_insert_note', {
          'measureIndex': 0,
          'startTick': 0,
          'durationTicks': 16,
          'noteName': 'Sol4',
          'staff': 1,
          'voice': 1,
        });
        await callTool('tunner_score_insert_note', {
          'measureIndex': 0,
          'startTick': 0,
          'durationTicks': 16,
          'noteName': 'Mi4',
          'staff': 1,
          'voice': 2,
        });
        await callTool('tunner_score_insert_note', {
          'measureIndex': 0,
          'startTick': 0,
          'durationTicks': 16,
          'noteName': 'Sol2',
          'staff': 2,
          'voice': 2,
        });

        // Verify all 4 (staff, voice) streams coexist cleanly
        final polyMeasure = await callTool('tunner_score_get_measure', {
          'measureIndex': 0,
        });
        final polyNotes = (polyMeasure['notes'] as List)
            .cast<Map<String, dynamic>>();
        expect(
          polyNotes.map((n) => (n['staff'], n['voice'], n['noteName'])).toSet(),
          equals({
            (1, 1, 'Sol4'),
            (1, 2, 'Mi4'),
            (2, 1, 'Do3'),
            (2, 2, 'Sol2'),
          }),
        );

        // 4. Add a second measure and verify both staves initialize with voice 1
        await callTool('tunner_score_add_measure');
        final m1 = await callTool('tunner_score_get_measure', {
          'measureIndex': 1,
        });
        final m1Notes = (m1['notes'] as List).cast<Map<String, dynamic>>();
        expect(
          m1Notes.map((n) => (n['staff'], n['voice'])).toList(),
          equals([(1, 1), (2, 1)]),
        );

        // 5. Switch to another score and back, then undo/redo and verify (staff, voice) preservation
        await callTool('tunner_score_create', {
          'scoreId': 'temp_other',
          'title': 'Otra Partitura',
          'measureCount': 1,
        });
        expect(facade.selectActiveScore('poly_staves'), isTrue);
        expect(facade.activeScore!.totalMeasures, 2);

        // Undo selectActiveScore -> back to temp_other; undo create -> back to poly_staves
        await callTool('tunner_score_undo');
        expect(facade.activeScoreId, 'temp_other');
        await callTool('tunner_score_undo');
        expect(facade.activeScoreId, 'poly_staves');

        // Export MusicXML and ABC to verify independent per-staff voices survive export
        final xmlRes = await callTool('tunner_export_musicxml');
        final xml = xmlRes['xml'] as String;
        expect(xml, contains('<staves>2</staves>'));
        expect(xml, contains('<voice>1</voice>'));
        expect(xml, contains('<voice>2</voice>'));

        final abcRes = await callTool('tunner_export_abc');
        final abc = abcRes['abc'] as String;
        expect(abc, contains('V:S1V1'));
        expect(abc, contains('V:S1V2'));
        expect(abc, contains('V:S2V1'));
        expect(abc, contains('V:S2V2'));
      },
    );
  });
}
