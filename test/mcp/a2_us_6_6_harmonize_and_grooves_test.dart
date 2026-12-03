import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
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

/// Scans an SMF byte buffer for NoteOn (0x90..0x9F) channel events with velocity > 0.
Set<int> _extractActiveMidiChannels(Uint8List midiBytes) {
  final channels = <int>{};
  int i = 14; // Skip MThd header (14 bytes)
  while (i + 8 <= midiBytes.length) {
    final isTrack =
        midiBytes[i] == 0x4D &&
        midiBytes[i + 1] == 0x54 &&
        midiBytes[i + 2] == 0x72 &&
        midiBytes[i + 3] == 0x6B;
    if (!isTrack) break;
    final len =
        (midiBytes[i + 4] << 24) |
        (midiBytes[i + 5] << 16) |
        (midiBytes[i + 6] << 8) |
        midiBytes[i + 7];
    final trackStart = i + 8;
    final trackEnd = (trackStart + len).clamp(trackStart, midiBytes.length);
    int pos = trackStart;
    int runningStatus = 0;
    while (pos < trackEnd) {
      // Read VLQ delta time
      while (pos < trackEnd && (midiBytes[pos] & 0x80) != 0) {
        pos++;
      }
      pos++;
      if (pos >= trackEnd) break;

      int status = midiBytes[pos];
      if ((status & 0x80) != 0) {
        pos++;
        if (status < 0xF0) {
          runningStatus = status;
        }
      } else {
        status = runningStatus;
      }

      if (status == 0xFF) {
        if (pos >= trackEnd) break;
        pos++; // meta type
        int metaLen = 0;
        while (pos < trackEnd) {
          final b = midiBytes[pos++];
          metaLen = (metaLen << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        pos += metaLen;
      } else if (status == 0xF0 || status == 0xF7) {
        int syxLen = 0;
        while (pos < trackEnd) {
          final b = midiBytes[pos++];
          syxLen = (syxLen << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        pos += syxLen;
      } else {
        final high = status & 0xF0;
        final ch = status & 0x0F;
        if (high == 0xC0 || high == 0xD0) {
          pos += 1;
        } else {
          if (pos + 1 < trackEnd) {
            final vel = midiBytes[pos + 1];
            if (high == 0x90 && vel > 0) {
              channels.add(ch);
            }
          }
          pos += 2;
        }
      }
    }
    i = trackEnd;
  }
  return channels;
}

void main() {
  group('A2-US-6.6 (#364): Harmonization, Grooves & Exportable Stems', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;
    late McpDispatcher dispatcher;
    late int nextId;

    Future<McpJsonRpcResponse> callTool(
      String name,
      Map<String, dynamic> args,
    ) async {
      final resp = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'tools/call',
          params: {'name': name, 'arguments': args},
        ),
      );
      expect(resp, isNotNull);
      expect(resp!.error, isNull, reason: 'JSON-RPC error calling $name');
      return resp;
    }

    Future<void> setupCompositionDispatcher() async {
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
    }

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('tunner_a2_us_6_6_');
      PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir);
      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: tempDir,
        logger: const NoOpStudioLogger(),
      );
      await setupCompositionDispatcher();
      nextId = 1;
    });

    tearDown(() {
      facade.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'registers tunner_harmonize and tunner_groove_generate in both all and composition toolsets',
      () async {
        final compList = await dispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'tools/list'),
        );
        final compNames = (compList!.result!['tools'] as List<dynamic>)
            .map((t) => (t as Map<String, dynamic>)['name'] as String)
            .toSet();
        expect(
          compNames,
          containsAll(['tunner_harmonize', 'tunner_groove_generate']),
        );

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
        final fullList = await fullDispatcher.dispatch(
          const McpJsonRpcRequest(id: 1, method: 'tools/list'),
        );
        final fullNames = (fullList!.result!['tools'] as List<dynamic>)
            .map((t) => (t as Map<String, dynamic>)['name'] as String)
            .toSet();
        expect(
          fullNames,
          containsAll(['tunner_harmonize', 'tunner_groove_generate']),
        );
      },
    );

    test(
      'tunner_harmonize chorale (SATB) obeys voice-leading rules, ranges, and leading-tone resolution',
      () async {
        await callTool('tunner_project_new', {
          'title': 'Chorale Test',
          'bpm': 90,
          'timeSignature': '4/4',
          'measureCount': 4,
        });
        final pitches = ['E5', 'F5', 'D5', 'C5'];
        for (int m = 0; m < pitches.length; m++) {
          await callTool('tunner_notes_write', {
            'measureIndex': m,
            'notes': [
              {'pitch': pitches[m], 'duration': 'whole'},
            ],
          });
        }

        final harmResp = await callTool('tunner_harmonize', {
          'style': 'chorale',
          'chords': ['C', 'F', 'G7', 'C'],
        });
        expect(harmResp.result!['isError'], isNot(true));
        final payload = _decodeToolJson(harmResp);
        expect(payload['style'], equals('chorale'));
        expect(payload['parallelFifthsCount'], equals(0));
        expect(
          payload['parallelOctavesCount'],
          equals(0),
          reason:
              'Measures: ${facade.activeScore!.measures.map((m) => m.notes.map((n) => '${n.staff}:${n.noteName}').toList()).toList()}',
        );
        expect(payload['rangeViolations'], equals(0));
        expect(payload['voiceCrossings'], equals(0));
        expect(facade.activeScore!.staffCount, equals(4));

        // Verify exact SATB vocal ranges in ScoreSession
        for (final measure in facade.activeScore!.measures) {
          final byStaff = <int, int>{};
          for (final note in measure.notes) {
            if (note.isRest) continue;
            final midi = theory.PitchConverter.noteNameToMidi(note.noteName);
            byStaff[note.staff] = midi;
          }
          expect(byStaff.keys, containsAll([1, 2, 3, 4]));
          final s = byStaff[1]!;
          final a = byStaff[2]!;
          final t = byStaff[3]!;
          final b = byStaff[4]!;
          expect(s, inInclusiveRange(60, 81));
          expect(a, inInclusiveRange(53, 76));
          expect(t, inInclusiveRange(48, 69));
          expect(b, inInclusiveRange(40, 64));
          expect(b <= t && t <= a && a <= s, isTrue);
        }
      },
    );

    test(
      'tunner_harmonize supports block, alberti, waltz, arpeggio, and bass styles and rejects invalid style',
      () async {
        for (final style in ['block', 'alberti', 'waltz', 'arpeggio', 'bass']) {
          await callTool('tunner_project_new', {
            'title': 'Harm $style',
            'bpm': 110,
            'timeSignature': style == 'waltz' ? '3/4' : '4/4',
            'measureCount': 2,
          });
          final dur = style == 'waltz' ? 'dotted_half' : 'whole';
          await callTool('tunner_notes_write', {
            'measureIndex': 0,
            'notes': [
              {'pitch': 'G4', 'duration': dur},
            ],
          });
          await callTool('tunner_notes_write', {
            'measureIndex': 1,
            'notes': [
              {'pitch': 'E4', 'duration': dur},
            ],
          });

          final resp = await callTool('tunner_harmonize', {'style': style});
          expect(
            resp.result!['isError'],
            isNot(true),
            reason: 'Style $style should succeed',
          );
          final data = _decodeToolJson(resp);
          expect(data['style'], equals(style));
          expect(facade.activeScore!.staffCount, greaterThanOrEqualTo(2));
        }

        final badResp = await callTool('tunner_harmonize', {
          'style': 'dubstep_wobble',
        });
        expect(badResp.result!['isError'], isTrue);
      },
    );

    test(
      'tunner_groove_generate supports all 5 styles and exports drums on MIDI channel 10',
      () async {
        for (final style in [
          'root_fifth',
          'walking',
          'rock_8',
          'bossa',
          'waltz',
        ]) {
          await callTool('tunner_project_new', {
            'title': 'Groove $style',
            'bpm': 120,
            'timeSignature': style == 'waltz' ? '3/4' : '4/4',
            'measureCount': 2,
          });
          final grooveResp = await callTool('tunner_groove_generate', {
            'style': style,
            'chords': ['C', 'G7'],
          });
          expect(
            grooveResp.result!['isError'],
            isNot(true),
            reason: 'Groove $style should succeed',
          );
          final data = _decodeToolJson(grooveResp);
          expect(data['style'], equals(style));
          expect(data['drumMidiChannel'], equals(10));

          final midiResp = await callTool('tunner_export_midi', {'format': 1});
          expect(midiResp.result!['isError'], isNot(true));
          final midiData = _decodeToolJson(midiResp);
          final bytes = base64Decode(midiData['base64'] as String);
          final channels = _extractActiveMidiChannels(bytes);
          expect(
            channels,
            contains(9), // 0-indexed channel 9 == MIDI Channel 10
            reason: 'Style $style must emit drum NoteOn events on MIDI ch 10',
          );
        }

        final badResp = await callTool('tunner_groove_generate', {
          'style': 'invalid_groove',
        });
        expect(badResp.result!['isError'], isTrue);
      },
    );

    test(
      'tunner_song_decompose produces mergeable/exportable stems as real ScoreSession parts',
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

        final decompResp = await fullDispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 1,
            method: 'tools/call',
            params: {
              'name': 'tunner_song_decompose',
              'arguments': {
                'title': 'Decompose Exportable',
                'bpm': 100,
                'timeSignature': '4/4',
                'melodyNotation': 'C5:4 D5:4 E5:4 F5:4 | G5:8 C5:8',
                'includeLead': true,
                'includePiano': true,
                'includeBass': true,
                'includeRhythm': true,
              },
            },
          ),
        );
        expect(decompResp!.result!['isError'], isNot(true));
        expect(facade.activeScore!.staffCount, equals(4));

        final xmlResp = await fullDispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 2,
            method: 'tools/call',
            params: {
              'name': 'tunner_export_musicxml',
              'arguments': <String, dynamic>{},
            },
          ),
        );
        final xmlData = _decodeToolJson(xmlResp!);
        final xml = xmlData['xml'] as String;
        expect(xml, contains('<staves>4</staves>'));

        final midiResp = await fullDispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 3,
            method: 'tools/call',
            params: {
              'name': 'tunner_export_midi',
              'arguments': <String, dynamic>{'format': 1},
            },
          ),
        );
        expect(midiResp!.error, isNull, reason: '${midiResp.error?.message}');
        final midiData = _decodeToolJson(midiResp);
        expect(midiData['trackCount'], greaterThanOrEqualTo(5));
        final midiBytes = base64Decode(midiData['base64'] as String);
        expect(_extractActiveMidiChannels(midiBytes), contains(9));

        // Direct domain helper check
        final pkg = SongDecomposerService.decomposeCustomScore(
          title: 'Direct Merge',
          composer: 'Tester',
          bpm: 100,
          timeSignature: facade.activeScore!.measures.first.timeSignature,
          measures: facade.activeScore!.measures
              .map(
                (m) => m.copyWith(
                  notes: m.notes.where((n) => n.staff == 1).toList(),
                ),
              )
              .toList(),
        );
        final merged = SongDecomposerService.mergeStemsIntoScore(pkg);
        expect(merged.staffCount, equals(4));
      },
    );
  });
}
