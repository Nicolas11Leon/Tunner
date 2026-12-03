import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/ipc/tunner_ipc_bridge.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_primitives.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
import 'package:tunner/mcp/protocol/mcp_stdio_transport.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

class _SlowCancelableToolModule implements IMcpFeatureModule {
  int completedRuns = 0;
  CancelToken? lastCapturedToken;

  @override
  String get moduleName => 'slow_cancelable_tool_module';

  @override
  void register(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_test_slow_job',
        description: 'Slow cooperative job for concurrency and cancel tests.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'durationMs': {'type': 'integer'},
            'payloadSizeBytes': {'type': 'integer'},
          },
        },
        handler: (_) async => McpToolResult.json(const {}),
        advancedHandler:
            (
              Map<String, dynamic> arguments, {
              CancelToken? cancelToken,
              void Function(double progress, double total)? onProgress,
            }) async {
              lastCapturedToken = cancelToken;
              final durationMs = (arguments['durationMs'] as int?) ?? 400;
              final payloadSize = (arguments['payloadSizeBytes'] as int?) ?? 0;

              for (var step = 1; step <= 8; step++) {
                if (cancelToken?.isCancelled ?? false) {
                  throw const McpException.internalError('Task cancelled.');
                }
                onProgress?.call(step.toDouble(), 8.0);
                await Future<void>.delayed(
                  Duration(milliseconds: durationMs ~/ 8),
                );
              }
              if (cancelToken?.isCancelled ?? false) {
                throw const McpException.internalError('Task cancelled.');
              }
              completedRuns++;
              return McpToolResult.json({
                'status': 'completed',
                if (payloadSize > 0) 'blob': 'x' * payloadSize,
              });
            },
      ),
    );
  }
}

void main() {
  group('A2-US-1.13 MCP Concurrency, Cancellation, Progress & Resource Caps', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;
    late McpRegistry registry;
    late _SlowCancelableToolModule slowModule;
    late McpDispatcher dispatcher;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync(
        'tunner_mcp_concurrency_test_',
      );
      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: tempDir,
        logger: const NoOpStudioLogger(),
      );
      registry = TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: true,
      );
      slowModule = _SlowCancelableToolModule();
      registry.registerModule(slowModule);
      dispatcher = McpDispatcher(
        registry: registry,
        logger: const NoOpStudioLogger(),
      );
      await dispatcher.dispatch(
        const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
      );
    });

    tearDown(() {
      facade.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'MCP-03: McpStdioTransport dispatches concurrently so ping responds in < 50 ms while heavy Isolate WAV synthesis or slow job is in flight',
      () async {
        final inputController = StreamController<List<int>>();
        final outputBytes = StreamController<List<int>>();
        final receivedResponses = <Map<String, dynamic>>[];
        final pingCompleter = Completer<Map<String, dynamic>>();
        final heavyCompleter = Completer<Map<String, dynamic>>();

        final outputSub = outputBytes.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              final decoded = jsonDecode(line) as Map<String, dynamic>;
              receivedResponses.add(decoded);
              if (decoded['id'] == 2 && !pingCompleter.isCompleted) {
                pingCompleter.complete(decoded);
              } else if (decoded['id'] == 1 && !heavyCompleter.isCompleted) {
                heavyCompleter.complete(decoded);
              }
            });

        final outputSink = IOSink(outputBytes.sink);
        final transport = McpStdioTransport(
          dispatcher: dispatcher,
          input: inputController.stream,
          output: outputSink,
          logger: const NoOpStudioLogger(),
        );

        final loopFuture = transport.start();

        // Send heavy slow job (400 ms) over stdio first:
        final slowReq = jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {
            'name': 'tunner_test_slow_job',
            'arguments': {'durationMs': 400},
          },
        });
        inputController.add(utf8.encode('$slowReq\n'));

        // Immediately send ping over the same stdio stream:
        final sw = Stopwatch()..start();
        final pingReq = jsonEncode({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'ping',
        });
        inputController.add(utf8.encode('$pingReq\n'));

        final pingResp = await pingCompleter.future;
        sw.stop();

        expect(pingResp['result'], equals(const <String, dynamic>{}));
        expect(
          sw.elapsedMilliseconds,
          lessThan(50),
          reason:
              'Stdio transport must not head-of-line block ping behind in-flight tool calls',
        );
        expect(
          heavyCompleter.isCompleted,
          isFalse,
          reason: 'Ping must complete before the 400 ms job finishes',
        );

        // Also verify real Isolate.run WAV synthesis via tunner_drone_generate_wav:
        final wavCompleter = Completer<Map<String, dynamic>>();
        final sub2 =
            outputBytes.stream; // already listened via receivedResponses
        expect(sub2, isNotNull);
        final droneReq = jsonEncode({
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'tunner_drone_generate_wav',
            'arguments': {
              'rootNoteIndex': 9,
              'octave': 3,
              'durationSeconds': 1.0,
              'outputPath': 'drone_isolate.wav',
            },
          },
        });
        inputController.add(utf8.encode('$droneReq\n'));

        await heavyCompleter.future;
        while (!receivedResponses.any((r) => r['id'] == 3)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        wavCompleter.complete(
          receivedResponses.firstWhere((r) => r['id'] == 3),
        );
        final wavResp = await wavCompleter.future;
        expect(wavResp['error'], isNull);
        expect(File('${tempDir.path}/drone_isolate.wav').existsSync(), isTrue);

        await inputController.close();
        await loopFuture;
        await outputSink.close();
        await outputBytes.close();
        await outputSub.cancel();
      },
    );

    test(
      'MCP-03: notifications/cancelled marks CancelToken cancelled, aborts work, and suppresses late response for requestId',
      () async {
        final inputController = StreamController<List<int>>();
        final outputBytes = StreamController<List<int>>();
        final outputFrames = <Map<String, dynamic>>[];

        final outputSub = outputBytes.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              outputFrames.add(jsonDecode(line) as Map<String, dynamic>);
            });

        final outputSink = IOSink(outputBytes.sink);
        final transport = McpStdioTransport(
          dispatcher: dispatcher,
          input: inputController.stream,
          output: outputSink,
          logger: const NoOpStudioLogger(),
        );
        final loopFuture = transport.start();

        // Start request id=99 (500 ms)
        inputController.add(
          utf8.encode(
            '${jsonEncode({
              'jsonrpc': '2.0',
              'id': 99,
              'method': 'tools/call',
              'params': {
                'name': 'tunner_test_slow_job',
                'arguments': {'durationMs': 500},
              },
            })}\n',
          ),
        );

        await Future<void>.delayed(const Duration(milliseconds: 40));

        // Cancel request id=99 via notifications/cancelled
        inputController.add(
          utf8.encode(
            '${jsonEncode({
              'jsonrpc': '2.0',
              'method': 'notifications/cancelled',
              'params': {'requestId': 99, 'reason': 'user abort'},
            })}\n',
          ),
        );

        // Follow with a ping id=100 to confirm server stays healthy
        inputController.add(
          utf8.encode(
            '${jsonEncode({'jsonrpc': '2.0', 'id': 100, 'method': 'ping'})}\n',
          ),
        );

        await Future<void>.delayed(const Duration(milliseconds: 200));
        await inputController.close();
        await loopFuture;
        await outputSink.close();
        await outputBytes.close();
        await outputSub.cancel();

        expect(slowModule.lastCapturedToken, isNotNull);
        expect(slowModule.lastCapturedToken!.isCancelled, isTrue);
        expect(slowModule.completedRuns, equals(0));
        expect(
          outputFrames.where((f) => f['id'] == 99),
          isEmpty,
          reason:
              'MCP spec: server MUST NOT send a response for a cancelled request',
        );
        expect(outputFrames.where((f) => f['id'] == 100), hasLength(1));
      },
    );

    test(
      'MCP-03: emits notifications/progress when _meta.progressToken is supplied',
      () async {
        final progressEvents = <Map<String, dynamic>>[];
        final disp = McpDispatcher(
          registry: registry,
          logger: const NoOpStudioLogger(),
          onNotification: (notif) {
            if (notif.method == 'notifications/progress') {
              progressEvents.add(notif.params ?? const {});
            }
          },
        );
        await disp.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );

        final resp = await disp.dispatch(
          const McpJsonRpcRequest(
            id: 10,
            method: 'tools/call',
            params: {
              'name': 'tunner_test_slow_job',
              'arguments': {'durationMs': 40},
              '_meta': {'progressToken': 'tok_abc'},
            },
          ),
        );

        expect(resp, isNotNull);
        expect(resp!.isError, isFalse);
        expect(progressEvents, isNotEmpty);
        expect(progressEvents.first['progressToken'], equals('tok_abc'));
        expect(progressEvents.first['progress'], equals(1.0));
        expect(progressEvents.first['total'], equals(8.0));
      },
    );

    test(
      'MCP-04: real NotationEditorMcpModule enforces 512-measure cap and paginates tunner://score/active',
      () async {
        // 1. Create a valid 100-measure score via real tunner_score_create
        final createResp = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 20,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {'title': 'Large Score', 'measureCount': 100},
            },
          ),
        );
        expect(createResp!.isError, isFalse);

        // 2. Reject compose_measures{index: 1000000} with invalidParams (-32602)
        final dosComposeResp = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 21,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_compose_measures',
              'arguments': {
                'measures': [
                  {'index': 1000000, 'events': <Object>[]},
                ],
              },
            },
          ),
        );
        expect(dosComposeResp!.isError, isTrue);
        expect(dosComposeResp.error!.code, equals(McpErrorCodes.invalidParams));

        // 3. Reject score_create above 512 measures
        final overCapCreate = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 22,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {'title': 'Too Big', 'measureCount': 513},
            },
          ),
        );
        expect(
          overCapCreate!.isError &&
                  overCapCreate.error?.code == McpErrorCodes.invalidParams ||
              overCapCreate.result?['isError'] == true,
          isTrue,
        );

        // 4. Default read of tunner://score/active paginates at limit=64
        final defaultRead = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 23,
            method: 'resources/read',
            params: {'uri': 'tunner://score/active'},
          ),
        );
        expect(defaultRead!.isError, isFalse);
        final defaultContents =
            defaultRead.result!['contents'] as List<dynamic>;
        final defaultPayload =
            jsonDecode(
                  (defaultContents.first as Map<String, dynamic>)['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(defaultPayload['totalMeasures'], equals(100));
        expect(defaultPayload['offset'], equals(0));
        expect(defaultPayload['limit'], equals(64));
        expect(defaultPayload['hasMore'], isTrue);
        expect(defaultPayload['measures'] as List<dynamic>, hasLength(64));

        // 5. Explicit ?offset=60&limit=25 returns measures 60..84
        final pageRead = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 24,
            method: 'resources/read',
            params: {'uri': 'tunner://score/active?offset=60&limit=25'},
          ),
        );
        expect(pageRead!.isError, isFalse);
        final pageContents = pageRead.result!['contents'] as List<dynamic>;
        final pagePayload =
            jsonDecode(
                  (pageContents.first as Map<String, dynamic>)['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(pagePayload['totalMeasures'], equals(100));
        expect(pagePayload['offset'], equals(60));
        expect(pagePayload['limit'], equals(25));
        expect(pagePayload['hasMore'], isTrue);
        final measures = pagePayload['measures'] as List<dynamic>;
        expect(measures, hasLength(25));
        expect((measures.first as Map<String, dynamic>)['index'], equals(60));
      },
    );

    test(
      'SEC-13: McpStdioTransport & TunnerIpcBridge enforce pre-decode incoming byte caps and outgoing response caps',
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
          maxIncomingFrameBytes: 300,
          maxOutgoingResponseBytes: 512,
        );

        final runFuture = transport.start();

        // 1. Incoming frame exceeding 300 bytes -> invalidRequest (-32600)
        final oversizedIn =
            '{"jsonrpc":"2.0","id":1,"method":"ping","params":{"pad":"${'x' * 350}"}}';
        inputController.add(utf8.encode('$oversizedIn\n'));

        // 2. Valid small incoming request (< 300 bytes) whose response exceeds 512 bytes -> internalError (-32603)
        final bigOutReq = jsonEncode({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/call',
          'params': {
            'name': 'tunner_test_slow_job',
            'arguments': {'durationMs': 8, 'payloadSizeBytes': 1024},
          },
        });
        inputController.add(utf8.encode('$bigOutReq\n'));

        await inputController.close();
        await runFuture;
        await outputSink.close();
        await outputBytes.close();
        await outputSub.cancel();

        expect(outputLines, hasLength(2));
        final decoded = outputLines
            .map((l) => jsonDecode(l) as Map<String, dynamic>)
            .toList();
        final inErr = decoded.firstWhere((m) => m['id'] == null);
        expect(
          (inErr['error'] as Map<String, dynamic>)['code'],
          equals(McpErrorCodes.invalidRequest),
        );
        final outErr = decoded.firstWhere((m) => m['id'] == 2);
        expect(
          (outErr['error'] as Map<String, dynamic>)['code'],
          equals(McpErrorCodes.internalError),
        );

        // 3. TunnerIpcBridge drops oversized frames without crashing subsequent valid frames
        final bridgeServer = TunnerIpcBridge(
          logger: const NoOpStudioLogger(),
          maxFrameBytes: 256,
        );
        final port = await bridgeServer.startServer(port: 0);
        final receivedIpc = <TunnerIpcEvent>[];
        final ipcSub = bridgeServer.events.listen(receivedIpc.add);

        final rawSocket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
        );
        rawSocket.add(utf8.encode('${'a' * 600}\n'));
        final validFrame = jsonEncode(
          TunnerIpcEvent.now(
            event: 'ping_after_oversized',
            payload: const {'ok': true},
          ).toJson(),
        );
        rawSocket.add(utf8.encode('$validFrame\n'));
        await rawSocket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 60));

        expect(receivedIpc, hasLength(1));
        expect(receivedIpc.first.event, equals('ping_after_oversized'));

        await rawSocket.close();
        await ipcSub.cancel();
        await bridgeServer.close();
      },
    );
  });
}
