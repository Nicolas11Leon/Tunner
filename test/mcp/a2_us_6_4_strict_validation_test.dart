import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  FakePathProviderPlatform(this.tempDir);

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

void main() {
  group('A2-US-6.4 (#362): Strict Validation & No Silent Fallbacks', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;
    late McpDispatcher dispatcher;
    late int nextId;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('tunner_strict_val_test_');
      PathProviderPlatform.instance = FakePathProviderPlatform(tempDir);
      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: tempDir,
        logger: const NoOpStudioLogger(),
      );
      final registry = TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: true,
      );
      dispatcher = McpDispatcher(
        registry: registry,
        logger: const NoOpStudioLogger(),
      );

      // Send initialize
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
      'rejects invalid pitches like "XYZ" without silent fallback to C4',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {
                'title': 'Test Score',
                'timeSignature': '4/4',
                'bpm': 120,
                'staffCount': 1,
              },
            },
          ),
        );

        final resp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_insert_note',
              'arguments': {
                'measureIndex': 0,
                'staff': 1,
                'voice': 1,
                'startTick': 0,
                'durationTicks': 960,
                'noteName': 'XYZ',
              },
            },
          ),
        );

        final result = resp?.result ?? {};
        final isError = result['isError'] == true || (resp?.error != null);
        expect(
          isError,
          isTrue,
          reason: 'Should reject invalid pitch "XYZ" with error',
        );
      },
    );

    test(
      'rejects out-of-range pitch "C9" (above C8) without silent fallback to C8',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {
                'title': 'Test Score',
                'timeSignature': '4/4',
                'bpm': 120,
                'staffCount': 1,
              },
            },
          ),
        );

        final resp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_insert_note',
              'arguments': {
                'measureIndex': 0,
                'staff': 1,
                'voice': 1,
                'startTick': 0,
                'durationTicks': 960,
                'noteName': 'C9',
              },
            },
          ),
        );

        final result = resp?.result ?? {};
        final isError = result['isError'] == true || (resp?.error != null);
        expect(
          isError,
          isTrue,
          reason: 'Should reject pitch "C9" exceeding C8',
        );
      },
    );

    test(
      'rejects invalid alteration "Fx4" without silent fallback to F4',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {
                'title': 'Test Score',
                'timeSignature': '4/4',
                'bpm': 120,
                'staffCount': 1,
              },
            },
          ),
        );

        final resp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_insert_note',
              'arguments': {
                'measureIndex': 0,
                'staff': 1,
                'voice': 1,
                'startTick': 0,
                'durationTicks': 960,
                'noteName': 'Fx4',
              },
            },
          ),
        );

        final result = resp?.result ?? {};
        final isError = result['isError'] == true || (resp?.error != null);
        expect(
          isError,
          isTrue,
          reason: 'Should reject invalid alteration "Fx4"',
        );
      },
    );

    test('rejects extreme BPM 999 without clamping to 300', () async {
      final resp = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'tools/call',
          params: {
            'name': 'tunner_score_create',
            'arguments': {
              'title': 'Extreme BPM Score',
              'timeSignature': '4/4',
              'bpm': 999,
              'staffCount': 1,
            },
          },
        ),
      );

      final result = resp?.result ?? {};
      final isError = result['isError'] == true || (resp?.error != null);
      expect(isError, isTrue, reason: 'Should reject invalid BPM 999 strictly');
    });

    test(
      'rejects measure overflow / truncated durations instead of silent clipping',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {
                'title': 'Test Score',
                'timeSignature': '4/4',
                'bpm': 120,
                'staffCount': 1,
              },
            },
          ),
        );

        final resp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_insert_note',
              'arguments': {
                'measureIndex': 0,
                'staff': 1,
                'voice': 1,
                'startTick': 0,
                'durationTicks': 5000,
                'noteName': 'C4',
              },
            },
          ),
        );

        final result = resp?.result ?? {};
        final isError = result['isError'] == true || (resp?.error != null);
        expect(
          isError,
          isTrue,
          reason: 'Should reject note duration overflowing measure bounds',
        );
      },
    );
  });
}
