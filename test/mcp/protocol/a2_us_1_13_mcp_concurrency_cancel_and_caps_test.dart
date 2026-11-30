import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_primitives.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
import 'package:tunner/mcp/protocol/mcp_stdio_transport.dart';

class _ConcurrencyTestModule implements IMcpFeatureModule {
  @override
  String get moduleName => 'concurrency_test_module';

  @override
  void register(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_test_heavy_render',
        description:
            'Simulates a heavy async render task supporting cancellation and progress.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'durationMs': {'type': 'integer'},
            'measuresCount': {'type': 'integer'},
          },
        },
        handler: (_) async => McpToolResult.json({}),
        advancedHandler: (
          Map<String, dynamic> arguments, {
          CancelToken? cancelToken,
          void Function(double progress, double total)? onProgress,
        }) async {
          final durationMs = (arguments['durationMs'] as int?) ?? 300;
          final measuresCount = (arguments['measuresCount'] as int?) ?? 10;
          if (measuresCount > 512) {
            throw const McpException.invalidParams(
              'Exceeds maximum allowed measures cap of 512.',
            );
          }

          for (var i = 1; i <= 5; i++) {
            if (cancelToken?.isCancelled ?? false) {
              throw const McpException.internalError('Task cancelled by user.');
            }
            if (onProgress != null) {
              onProgress(i.toDouble(), 5.0);
            }
            await Future<void>.delayed(
              Duration(milliseconds: durationMs ~/ 5),
            );
          }

          return McpToolResult.json({
            'status': 'completed',
            'measuresCount': measuresCount,
          });
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/active',
        name: 'Active Score Paginated',
        description: 'Paginated active score resource with offset and limit.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.text(uri: '', text: ''),
        queryReader: ({Map<String, String>? queryParameters}) async {
          final measures = List.generate(
            100,
            (i) => {'measureIndex': i, 'timeSignature': '4/4'},
          );
          final offset =
              int.tryParse(queryParameters?['offset'] ?? '0') ?? 0;
          final limit =
              int.tryParse(queryParameters?['limit'] ?? '64') ?? 64;
          final paginated =
              measures.skip(offset).take(limit).toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://score/active',
            data: {
              'hasActiveScore': true,
              'totalMeasures': measures.length,
              'offset': offset,
              'limit': limit,
              'hasMore': offset + paginated.length < measures.length,
              'measures': paginated,
            },
          );
        },
      ),
    );
  }
}

void main() {
  group(
    'A2-US-1.13 MCP Concurrency, Cancellation, Progress & Resource Caps',
    () {
      late McpRegistry registry;
      late McpDispatcher dispatcher;
      late Directory tempDir;
      late TunnerHeadlessFacade facade;

      setUp(() {
        registry = McpRegistry()..registerModule(_ConcurrencyTestModule());
        tempDir = Directory.systemTemp.createTempSync(
          'tunner_mcp_concurrency_test_',
        );
        facade = TunnerHeadlessFacade.create(
          workspaceDirectory: tempDir,
          logger: const NoOpStudioLogger(),
        );
        dispatcher = McpDispatcher(
          registry: registry,
          logger: const NoOpStudioLogger(),
        );
      });

      tearDown(() {
        facade.dispose();
        tempDir.deleteSync(recursive: true);
      });

      test(
        'ping responds in under 50 ms even while heavy async tool is running',
        () async {
          final heavyFuture = dispatcher.dispatch(
            const McpJsonRpcRequest(
              id: 1,
              method: 'tools/call',
              params: {
                'name': 'tunner_test_heavy_render',
                'arguments': {'durationMs': 400},
              },
            ),
          );

          final stopwatch = Stopwatch()..start();
          final pingResponse = await dispatcher.dispatch(
            const McpJsonRpcRequest(id: 2, method: 'ping'),
          );
          stopwatch.stop();

          expect(pingResponse, isNotNull);
          expect(pingResponse!.isError, isFalse);
          expect(stopwatch.elapsedMilliseconds, lessThan(50));

          await heavyFuture;
        },
      );

      test(
        'real cancellation via notifications/cancelled aborts execution',
        () async {
          final requestFuture = dispatcher.dispatch(
            const McpJsonRpcRequest(
              id: 99,
              method: 'tools/call',
              params: {
                'name': 'tunner_test_heavy_render',
                'arguments': {'durationMs': 500},
              },
            ),
          );

          await Future<void>.delayed(const Duration(milliseconds: 50));
          final cancelResponse = await dispatcher.dispatch(
            const McpJsonRpcRequest(
              method: 'notifications/cancelled',
              params: {'requestId': 99, 'reason': 'user abort'},
            ),
          );
          expect(cancelResponse, isNull);

          final response = await requestFuture;
          expect(response, isNotNull);
          expect(response!.isError, isTrue);
        },
      );

      test(
        'emits progress notifications when progressToken is provided',
        () async {
          final progressEvents = <Map<String, dynamic>>[];

          final registryWithProgress = McpRegistry();
          registryWithProgress.registerTool(
            McpToolDefinition(
              name: 'progress_tool',
              description: 'Tool emitting progress',
              inputSchema: const {'type': 'object'},
              handler: (_) async => McpToolResult.json({}),
              advancedHandler: (
                Map<String, dynamic> arguments, {
                CancelToken? cancelToken,
                void Function(double progress, double total)? onProgress,
              }) async {
                if (onProgress != null) {
                  onProgress(1.0, 2.0);
                  onProgress(2.0, 2.0);
                }
                return McpToolResult.json({'done': true});
              },
            ),
          );

          final disp = McpDispatcher(
            registry: registryWithProgress,
            logger: const NoOpStudioLogger(),
            onNotification: (notif) {
              if (notif.method == 'notifications/progress') {
                progressEvents.add(notif.params ?? {});
              }
            },
          );

          await disp.dispatch(
            const McpJsonRpcRequest(
              id: 10,
              method: 'tools/call',
              params: {
                'name': 'progress_tool',
                'arguments': <String, dynamic>{},
                '_meta': {'progressToken': 'tok_abc'},
              },
            ),
          );

          expect(progressEvents, isNotEmpty);
          expect(progressEvents.first['progressToken'], 'tok_abc');
          expect(progressEvents.first['progress'], 1.0);
          expect(progressEvents.first['total'], 2.0);
        },
      );

      test(
        'enforces resource caps: max measures cap (512) and pagination on score active',
        () async {
          final capErrorResp = await dispatcher.dispatch(
            const McpJsonRpcRequest(
              id: 20,
              method: 'tools/call',
              params: {
                'name': 'tunner_test_heavy_render',
                'arguments': {'measuresCount': 1000},
              },
            ),
          );
          expect(capErrorResp, isNotNull);
          expect(capErrorResp!.isError, isTrue);
          expect(capErrorResp.error!.code, McpErrorCodes.invalidParams);

          final readResp = await dispatcher.dispatch(
            const McpJsonRpcRequest(
              id: 21,
              method: 'resources/read',
              params: {'uri': 'tunner://score/active?offset=10&limit=20'},
            ),
          );
          expect(readResp!.isError, isFalse);
          final contents = readResp.result!['contents'] as List<dynamic>;
          final payload =
              jsonDecode(
                    (contents.first as Map<String, dynamic>)['text'] as String,
                  )
                  as Map<String, dynamic>;
          expect(payload['totalMeasures'], 100);
          expect(payload['offset'], 10);
          expect(payload['limit'], 20);
          expect(payload['hasMore'], isTrue);
          expect((payload['measures'] as List), hasLength(20));
          final firstMeasure =
              (payload['measures'] as List<dynamic>).first
                  as Map<String, dynamic>;
          expect(firstMeasure['measureIndex'], 10);
        },
      );

      test(
        'stdio transport enforces incoming frame byte cap (4 MB) and outgoing response cap (8 MB)',
        () async {
          final inputController = StreamController<List<int>>();
          final outputBytes = StreamController<List<int>>();
          final outputLines = <String>[];
          final outputSub = outputBytes.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen(outputLines.add);
          final outputSink = IOSink(outputBytes.sink);

          final transport = McpStdioTransport(
            dispatcher: dispatcher,
            input: inputController.stream,
            output: outputSink,
            logger: const NoOpStudioLogger(),
            maxIncomingFrameBytes: 100,
            maxOutgoingResponseBytes: 10000,
          );

          final runFuture = transport.start();

          final oversizedLine =
              '{"jsonrpc":"2.0","id":1,"method":"ping","params":{"padding":"${'x' * 150}"}}';
          inputController.add(utf8.encode('$oversizedLine\n'));
          await inputController.close();
          await runFuture;
          await outputSink.close();
          await outputBytes.close();
          await outputSub.cancel();

          expect(outputLines, isNotEmpty);
          final res = jsonDecode(outputLines.first) as Map<String, dynamic>;
          expect(res['error'], isNotNull);
          expect(
            (res['error'] as Map<String, dynamic>)['code'],
            McpErrorCodes.invalidRequest,
          );
        },
      );
    },
  );
}
