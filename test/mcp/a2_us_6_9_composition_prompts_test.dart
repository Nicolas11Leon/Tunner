import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

class _RecordingLogger implements IStudioLogger {
  final List<String> warnings = <String>[];
  final List<String> errors = <String>[];

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    warnings.add('[$tag] $message');
  }

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    errors.add('[$tag] $message');
  }
}

void main() {
  late Directory tempWorkspace;
  late TunnerHeadlessFacade facade;
  late McpRegistry registry;
  late McpDispatcher dispatcher;
  int nextId = 1;

  setUp(() {
    tempWorkspace = Directory.systemTemp.createTempSync('tunner_mcp_prompts_');
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: tempWorkspace,
      logger: _RecordingLogger(),
    );
    registry = TunnerMcpBootstrap.createRegistry(
      facade: facade,
      headlessOnly: true,
    );
    dispatcher = McpDispatcher(registry: registry, logger: _RecordingLogger());
  });

  tearDown(() {
    if (tempWorkspace.existsSync()) {
      tempWorkspace.deleteSync(recursive: true);
    }
  });

  group('A2-US-6.9 Composition Workflow MCP Prompts E2E', () {
    test(
      'registers 44 prompts in total and exposes the 3 composition prompts',
      () async {
        await dispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'initialize', params: {}),
        );

        expect(registry.promptCount, equals(44));

        final listResp = await dispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'prompts/list', params: {}),
        );
        expect(listResp, isNotNull);
        final prompts = (listResp!.result!['prompts'] as List<dynamic>);
        expect(prompts.length, equals(44));

        final promptNames = prompts
            .map((p) => ((p as Map<String, dynamic>)['name'] as String))
            .toList();
        expect(promptNames, contains('tunner_compose_song'));
        expect(promptNames, contains('tunner_harmonize_melody'));
        expect(promptNames, contains('tunner_hum_to_arrangement'));
      },
    );

    test('resolves prompts/get for composition workflows', () async {
      await dispatcher.dispatch(
        McpJsonRpcRequest(id: nextId++, method: 'initialize', params: {}),
      );

      final p1 = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'prompts/get',
          params: {
            'name': 'tunner_compose_song',
            'arguments': {
              'title': 'Sinfonia Test',
              'key': 'D Minor',
              'style': 'waltz',
              'measures': '8',
              'bpm': '120',
            },
          },
        ),
      );
      expect(p1, isNotNull);
      expect(p1!.result, isNotNull);
      final messages1 = (p1.result!['messages'] as List<dynamic>);
      expect(messages1.isNotEmpty, isTrue);
      final content1 = messages1.first as Map<String, dynamic>;
      final text1 =
          (content1['content'] as Map<String, dynamic>)['text'] as String;
      expect(text1, contains('Sinfonia Test'));

      final p2 = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'prompts/get',
          params: {
            'name': 'tunner_harmonize_melody',
            'arguments': {
              'harmonyStyle': 'triads',
              'targetInstrument': 'violin',
            },
          },
        ),
      );
      expect(p2, isNotNull);
      expect(p2!.result, isNotNull);
      final messages2 = (p2.result!['messages'] as List<dynamic>);
      expect(messages2.isNotEmpty, isTrue);
      final content2 = messages2.first as Map<String, dynamic>;
      final text2 =
          (content2['content'] as Map<String, dynamic>)['text'] as String;
      expect(text2, contains('violin'));

      final p3 = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'prompts/get',
          params: {
            'name': 'tunner_hum_to_arrangement',
            'arguments': {
              'grooveStyle': 'bossa',
              'includeBass': 'true',
              'includeDrums': 'true',
            },
          },
        ),
      );
      expect(p3, isNotNull);
      expect(p3!.result, isNotNull);
      final messages3 = (p3.result!['messages'] as List<dynamic>);
      expect(messages3.isNotEmpty, isTrue);
      final content3 = messages3.first as Map<String, dynamic>;
      final text3 =
          (content3['content'] as Map<String, dynamic>)['text'] as String;
      expect(text3, contains('bossa'));
    });

    test(
      'supports composition toolset profile with composition prompts',
      () async {
        final compRegistry = TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: true,
          toolset: 'composition',
        );
        final compDispatcher = McpDispatcher(
          registry: compRegistry,
          logger: _RecordingLogger(),
        );
        await compDispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'initialize', params: {}),
        );

        final listResp = await compDispatcher.dispatch(
          McpJsonRpcRequest(id: nextId++, method: 'prompts/list', params: {}),
        );
        expect(listResp, isNotNull);
        final prompts = (listResp!.result!['prompts'] as List<dynamic>);
        final names = prompts
            .map((p) => ((p as Map<String, dynamic>)['name'] as String))
            .toList();
        expect(names, contains('tunner_compose_song'));
        expect(names, contains('tunner_harmonize_melody'));
        expect(names, contains('tunner_hum_to_arrangement'));
      },
    );
  });
}
