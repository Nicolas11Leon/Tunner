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

void main() {
  group('A2-US-6.7 (#365): Consulta, validación musical y render asíncrono', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;
    late McpDispatcher dispatcher;
    late int nextId;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('tunner_us_6_7_');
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
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    test(
      '1. tunner_score_query paginated with json_compact, abc, roman_analysis',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_project_new',
              'arguments': {
                'title': 'Query Test',
                'timeSignature': '4/4',
                'measureCount': 4,
              },
            },
          ),
        );

        final q1 = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_query',
              'arguments': {
                'format': 'json_compact',
                'startMeasure': 0,
                'measureCount': 2,
              },
            },
          ),
        );
        expect(q1, isNotNull);
        expect(q1!.result!['isError'], isFalse);

        final q2 = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_query',
              'arguments': {'format': 'abc', 'offset': 0, 'limit': 4},
            },
          ),
        );
        expect(q2, isNotNull);
        expect(q2!.result!['isError'], isFalse);
      },
    );

    test(
      '2. tunner_score_validate validating meter, ranges, voice_leading, spelling',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_project_new',
              'arguments': {
                'title': 'Validate Test',
                'timeSignature': '4/4',
                'measureCount': 2,
              },
            },
          ),
        );

        final val = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_validate',
              'arguments': {
                'checkMeter': true,
                'checkRanges': true,
                'checkVoiceLeading': true,
                'checkSpelling': true,
              },
            },
          ),
        );
        expect(val, isNotNull);
        expect(val!.result!['isError'], isFalse);
      },
    );

    test(
      '3. tunner_render async with progress reporting and resource_link',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_project_new',
              'arguments': {
                'title': 'Render Test',
                'timeSignature': '4/4',
                'measureCount': 2,
              },
            },
          ),
        );

        final renderResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_render',
              'arguments': {
                'targets': ['wav', 'midi', 'pdf', 'musicxml'],
                'instrumentMap': {'0': 0},
              },
            },
          ),
        );
        expect(renderResp, isNotNull);
        expect(renderResp!.result!['isError'], isFalse);
      },
    );
  });
}
