import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

class _FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _FakePathProviderPlatform(this.tempDir);

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationSupportPath() async => tempDir.path;

  @override
  Future<String?> getLibraryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;

  @override
  Future<String?> getApplicationCachePath() async => tempDir.path;

  @override
  Future<String?> getDownloadsPath() async => tempDir.path;

  @override
  Future<List<String>?> getExternalCachePaths() async => [tempDir.path];

  @override
  Future<String?> getExternalStoragePath() async => tempDir.path;

  @override
  Future<List<String>?> getExternalStoragePaths({dynamic type}) async => [
    tempDir.path,
  ];
}

Map<String, dynamic> _decodeToolJson(McpJsonRpcResponse resp) {
  final content = resp.result!['content'] as List<dynamic>;
  final first = content.first as Map<String, dynamic>;
  return jsonDecode(first['text'] as String) as Map<String, dynamic>;
}

void _assertSchemaPropertiesHaveDescriptionsAndCamelCase(
  Map<String, dynamic> schema,
  String path,
) {
  final properties = schema['properties'] as Map<String, dynamic>?;
  if (properties != null) {
    final camelCaseRegex = RegExp(r'^[a-z][a-zA-Z0-9]*$');
    for (final entry in properties.entries) {
      final key = entry.key;
      expect(
        camelCaseRegex.hasMatch(key),
        isTrue,
        reason: 'Property "$path.$key" must be camelCase',
      );
      final propSchema = entry.value as Map<String, dynamic>;
      final desc = propSchema['description'] as String?;
      expect(
        desc != null && desc.trim().isNotEmpty,
        isTrue,
        reason: 'Property "$path.$key" must have a non-empty description',
      );
      _assertSchemaPropertiesHaveDescriptionsAndCamelCase(
        propSchema,
        '$path.$key',
      );
    }
  }
  final items = schema['items'];
  if (items is Map<String, dynamic>) {
    _assertSchemaPropertiesHaveDescriptionsAndCamelCase(items, '$path[]');
  }
}

void main() {
  group('A2-US-6.5 (#363): Composition Toolset & Ergonomic Tools', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;
    late McpDispatcher dispatcher;
    late int nextId;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('tunner_comp_toolset_');
      PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir);
      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: tempDir,
        logger: const NoOpStudioLogger(),
      );
      final registry = TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: true,
        toolset: 'composition',
      );
      dispatcher = McpDispatcher(
        registry: registry,
        logger: const NoOpStudioLogger(),
      );
      await dispatcher.dispatch(
        const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
      );
      nextId = 1;
    });

    tearDown(() {
      facade.dispose();
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test(
      'composition toolset drastically reduces tools/list vs all and exposes ergonomic tools',
      () async {
        final fullRegistry = TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: true,
          toolset: 'all',
        );
        final fullDispatcher = McpDispatcher(
          registry: fullRegistry,
          logger: const NoOpStudioLogger(),
        );
        await fullDispatcher.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );
        final fullToolsResp = await fullDispatcher.dispatch(
          const McpJsonRpcRequest(id: 1, method: 'tools/list'),
        );
        final fullTools = (fullToolsResp!.result!['tools'] as List)
            .cast<Map<String, dynamic>>();

        final compToolsResp = await dispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'tools/list'),
        );
        final compTools = (compToolsResp!.result!['tools'] as List)
            .cast<Map<String, dynamic>>();

        // Full profile has 162+ tools; composition profile must be < 25 tools.
        expect(fullTools.length, greaterThanOrEqualTo(162));
        expect(compTools.length, lessThanOrEqualTo(20));

        final compToolNames = compTools.map((t) => t['name'] as String).toSet();
        expect(
          compToolNames,
          containsAll([
            'tunner_project_new',
            'tunner_part_add',
            'tunner_notes_write',
            'tunner_chords_write',
            'tunner_score_validate',
            'tunner_score_undo',
            'tunner_score_redo',
            'tunner_export_musicxml',
          ]),
        );

        // Verify all 4 new ergonomic tools have non-empty descriptions on every
        // schema property and use uniform camelCase.
        const ergonomicToolNames = {
          'tunner_project_new',
          'tunner_part_add',
          'tunner_notes_write',
          'tunner_chords_write',
        };
        for (final tool in compTools) {
          final name = tool['name'] as String;
          if (ergonomicToolNames.contains(name)) {
            final schema = tool['inputSchema'] as Map<String, dynamic>;
            _assertSchemaPropertiesHaveDescriptionsAndCamelCase(schema, name);
          }
        }
      },
    );

    test('rejects unknown toolset without silent fallback', () {
      expect(
        () => TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: true,
          toolset: 'nonexistent_toolset',
        ),
        throwsArgumentError,
      );
    });

    test(
      'enforces strict A2-US-6.4 validation on ergonomic composition tools',
      () async {
        // Create project first
        final createResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_project_new',
              'arguments': {
                'title': 'Strict Validation Song',
                'bpm': 120,
                'timeSignature': '4/4',
                'measureCount': 2,
              },
            },
          ),
        );
        expect(createResp!.result!['isError'], isNot(true));

        // 1. Invalid pitch "XYZ"
        final badPitch = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'notes': [
                  {'pitch': 'XYZ', 'duration': 'quarter'},
                ],
              },
            },
          ),
        );
        expect(badPitch!.result!['isError'], isTrue);

        // 2. Invalid duration "quadruple"
        final badDuration = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'notes': [
                  {'pitch': 'C4', 'duration': 'quadruple'},
                ],
              },
            },
          ),
        );
        expect(badDuration!.result!['isError'], isTrue);

        // 3. Measure overflow (5 quarter notes in 4/4)
        final overflow = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'notes': [
                  {'pitch': 'C4', 'duration': 'quarter'},
                  {'pitch': 'D4', 'duration': 'quarter'},
                  {'pitch': 'E4', 'duration': 'quarter'},
                  {'pitch': 'F4', 'duration': 'quarter'},
                  {'pitch': 'G4', 'duration': 'quarter'},
                ],
              },
            },
          ),
        );
        expect(overflow!.result!['isError'], isTrue);

        // 4. Unknown partId
        final badPart = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'partId': 'unknown_cello',
                'notes': [
                  {'pitch': 'C4', 'duration': 'whole'},
                ],
              },
            },
          ),
        );
        expect(badPart!.result!['isError'], isTrue);

        // 5. Invalid chord symbol
        final badChord = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_chords_write',
              'arguments': {
                'chords': [
                  {'measureIndex': 0, 'symbol': 'H#99'},
                ],
              },
            },
          ),
        );
        expect(badChord!.result!['isError'], isTrue);
      },
    );

    test(
      'composes a complete multi-part song with rhythms, tuplets, dynamics, articulations, lyrics, and chords',
      () async {
        // 1. Create project
        final newResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_project_new',
              'arguments': {
                'title': 'Amanecer en Sol',
                'composer': 'Agente Tunner',
                'bpm': 108,
                'timeSignature': '4/4',
                'keySignatureFifths': 0,
                'measureCount': 4,
              },
            },
          ),
        );
        expect(newResp!.result!['isError'], isNot(true));
        final newPayload = _decodeToolJson(newResp);
        expect(newPayload['ticksPerQuarter'], 960);
        expect(newPayload['totalMeasures'], 4);

        // 2. Add parts (melody + piano accompaniment)
        final part1 = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_part_add',
              'arguments': {
                'partId': 'voice_melody',
                'name': 'Voz Principal',
                'instrument': 'voice',
                'clef': 'treble',
              },
            },
          ),
        );
        expect(part1!.result!['isError'], isNot(true));

        final part2 = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_part_add',
              'arguments': {
                'partId': 'piano_acc',
                'name': 'Piano',
                'instrument': 'piano',
                'clef': 'bass',
              },
            },
          ),
        );
        expect(part2!.result!['isError'], isNot(true));

        // 3. Write melody in measure 0: dotted quarter + eighth + triplet eighths + quarter (total = 1440 + 480 + 3*320 + 960 = 3840)
        final m0Melody = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'partId': 'voice_melody',
                'notes': [
                  {
                    'pitch': 'E5',
                    'duration': 'quarter',
                    'dots': 1,
                    'dynamic': 'mf',
                    'articulation': 'legato',
                    'lyric': 'Sol',
                  },
                  {'pitch': 'D5', 'duration': 'eighth', 'lyric': 'que'},
                  {
                    'pitch': 'C5',
                    'duration': 'eighth',
                    'tuplet': {'actualNotes': 3, 'normalNotes': 2},
                    'articulation': 'staccato',
                    'lyric': 'bri-',
                  },
                  {
                    'pitch': 'D5',
                    'duration': 'eighth',
                    'tuplet': {'actualNotes': 3, 'normalNotes': 2},
                    'lyric': 'lla',
                  },
                  {
                    'pitch': 'E5',
                    'duration': 'eighth',
                    'tuplet': {'actualNotes': 3, 'normalNotes': 2},
                    'lyric': 'en',
                  },
                  {
                    'pitch': 'G5',
                    'duration': 'quarter',
                    'dynamic': 'f',
                    'articulation': 'accent',
                    'lyric': 'paz',
                  },
                ],
              },
            },
          ),
        );
        expect(m0Melody!.result!['isError'], isNot(true));
        final m0Payload = _decodeToolJson(m0Melody);
        expect(m0Payload['occupiedTicks'], 3840);
        expect(m0Payload['isValidMeasure'], isTrue);

        // 4. Write piano chord voicing in measure 0
        final m0Piano = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_notes_write',
              'arguments': {
                'measureIndex': 0,
                'partId': 'piano_acc',
                'notes': [
                  {
                    'pitches': ['C3', 'G3', 'E4'],
                    'duration': 'half',
                    'dynamic': 'mp',
                  },
                  {
                    'pitches': ['C3', 'G3', 'E4'],
                    'duration': 'half',
                  },
                ],
              },
            },
          ),
        );
        expect(m0Piano!.result!['isError'], isNot(true));

        // 5. Write harmonic chord progression across all 4 measures
        final chordsResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_chords_write',
              'arguments': {
                'chords': [
                  {'measureIndex': 0, 'symbol': 'Cmaj7'},
                  {'measureIndex': 1, 'symbol': 'Am7'},
                  {'measureIndex': 2, 'symbol': 'Dm7'},
                  {'measureIndex': 3, 'symbol': 'G7'},
                ],
              },
            },
          ),
        );
        expect(chordsResp!.result!['isError'], isNot(true));

        // 6. Validate score & verify undo/redo + MusicXML export
        final validateResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_validate',
              'arguments': <String, dynamic>{},
            },
          ),
        );
        expect(validateResp!.result!['isError'], isNot(true));

        final xmlResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_export_musicxml',
              'arguments': <String, dynamic>{},
            },
          ),
        );
        expect(xmlResp!.result!['isError'], isNot(true));
        final xmlPayload = _decodeToolJson(xmlResp);
        expect(xmlPayload['xml'], contains('<score-partwise'));

        // Verify undo/redo works on ScoreSession
        final undoResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_undo',
              'arguments': <String, dynamic>{},
            },
          ),
        );
        expect(undoResp!.result!['isError'], isNot(true));
      },
    );
  });
}
