import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/ipc/tunner_ipc_bridge.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

class _TestLogger implements IStudioLogger {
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

Future<Map<String, dynamic>> _callToolJson(
  McpDispatcher dispatcher, {
  required int id,
  required String name,
  Map<String, dynamic> arguments = const <String, dynamic>{},
}) async {
  final response = await dispatcher.dispatch(
    McpJsonRpcRequest(
      id: id,
      method: 'tools/call',
      params: {'name': name, 'arguments': arguments},
    ),
  );
  expect(response, isNotNull, reason: 'Tool $name must return a response');
  expect(
    response!.isError,
    isFalse,
    reason: 'Tool $name returned JSON-RPC error: ${response.error?.toJson()}',
  );
  final result = response.result!;
  expect(
    result['isError'],
    isFalse,
    reason: 'Tool $name returned tool-level error: ${result['content']}',
  );
  return (result['structuredData'] as Map<String, dynamic>?) ??
      const <String, dynamic>{};
}

void main() {
  group('A2-US-6.8: tunner_play/stop & authenticated IPC GUI sync', () {
    late Directory tempWorkspace;
    late _TestLogger logger;
    late TunnerHeadlessFacade facade;

    setUp(() {
      tempWorkspace = Directory.systemTemp.createTempSync('tunner_us68_');
      logger = _TestLogger();
      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: tempWorkspace,
        logger: logger,
      );
    });

    tearDown(() {
      facade.dispose();
      if (tempWorkspace.existsSync()) {
        tempWorkspace.deleteSync(recursive: true);
      }
    });

    test(
      'tunner_play and tunner_stop drive the real ScorePlaybackCoordinator without silent mocks',
      () async {
        final registry = TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: true,
        );
        final dispatcher = McpDispatcher(registry: registry, logger: logger);
        await dispatcher.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );

        expect(registry.hasTool('tunner_play'), isTrue);
        expect(registry.hasTool('tunner_stop'), isTrue);
        expect(registry.hasTool('tunner_playback_status'), isTrue);
        expect(registry.hasResource('tunner://playback/status'), isTrue);

        // Calling tunner_play without an active score must fail explicitly.
        final noScoreResp = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 1,
            method: 'tools/call',
            params: {'name': 'tunner_play', 'arguments': <String, dynamic>{}},
          ),
        );
        expect(noScoreResp, isNotNull);
        expect(
          noScoreResp!.isError || noScoreResp.result?['isError'] == true,
          isTrue,
        );
        expect(facade.root.scorePlaybackCoordinator.isPlaying, isFalse);

        await _callToolJson(
          dispatcher,
          id: 2,
          name: 'tunner_score_create',
          arguments: const {
            'title': 'Playback Test Etude',
            'timeSignature': '4/4',
            'measureCount': 2,
            'bpm': 112,
          },
        );
        await _callToolJson(
          dispatcher,
          id: 3,
          name: 'tunner_score_insert_note',
          arguments: const {
            'measureIndex': 0,
            'startTick': 0,
            'durationTicks': 4,
            'noteName': 'C4',
          },
        );

        final playData = await _callToolJson(
          dispatcher,
          id: 4,
          name: 'tunner_play',
          arguments: const {'startMeasure': 0},
        );
        expect(playData['isPlaying'], isTrue);
        expect(facade.root.scorePlaybackCoordinator.isPlaying, isTrue);
        expect(
          facade.root.scorePlaybackCoordinator.activeScore?.title,
          equals('Playback Test Etude'),
        );

        final statusData = await _callToolJson(
          dispatcher,
          id: 5,
          name: 'tunner_playback_status',
        );
        expect(statusData['isPlaying'], isTrue);
        expect(statusData['activeScoreTitle'], equals('Playback Test Etude'));

        final stopData = await _callToolJson(
          dispatcher,
          id: 6,
          name: 'tunner_stop',
        );
        expect(stopData['isPlaying'], isFalse);
        expect(facade.root.scorePlaybackCoordinator.isPlaying, isFalse);
      },
    );

    test(
      'TunnerIpcBridge enforces shared-token handshake and supports bidirectional events',
      () async {
        final token = TunnerIpcBridge.generateAuthToken();
        expect(token.length, greaterThanOrEqualTo(32));

        final serverBridge = TunnerIpcBridge(logger: logger, authToken: token);
        addTearDown(() => serverBridge.close());

        final port = await serverBridge.startServer(port: 0);
        final receivedOnServer = <TunnerIpcEvent>[];
        final serverSub = serverBridge.events.listen(receivedOnServer.add);
        addTearDown(() => serverSub.cancel());

        // 1) Client with wrong token must be rejected.
        final badClient = TunnerIpcBridge(
          logger: logger,
          authToken: 'wrong-token',
        );
        addTearDown(() => badClient.close());
        final badConnected = await badClient.connect(port: port);
        expect(badConnected, isFalse);

        // 2) Raw unauthenticated socket cannot inject events.
        final rawSocket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
        );
        rawSocket.add(
          utf8.encode(
            '${jsonEncode({
              'event': 'ui.score.updated',
              'payload': {'title': 'Injected'},
            })}\n',
          ),
        );
        await rawSocket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await rawSocket.close();
        expect(receivedOnServer, isEmpty);

        // 3) Client with matching token connects and exchanges bidirectional events.
        final goodClient = TunnerIpcBridge(logger: logger, authToken: token);
        addTearDown(() => goodClient.close());
        final goodConnected = await goodClient.connect(port: port);
        expect(goodConnected, isTrue);

        final clientCompleter = Completer<TunnerIpcEvent>();
        final clientSub = goodClient.events.listen((event) {
          if (!clientCompleter.isCompleted) {
            clientCompleter.complete(event);
          }
        });
        addTearDown(() => clientSub.cancel());

        final serverCompleter = Completer<TunnerIpcEvent>();
        final serverOnceSub = serverBridge.events.listen((event) {
          if (!serverCompleter.isCompleted) {
            serverCompleter.complete(event);
          }
        });
        addTearDown(() => serverOnceSub.cancel());

        goodClient.emitEvent('ui.playback.started', const {'bpm': 120});
        await goodClient.flush();
        final fromClient = await serverCompleter.future.timeout(
          const Duration(seconds: 2),
        );
        expect(fromClient.event, equals('ui.playback.started'));
        expect(fromClient.payload['bpm'], equals(120));

        serverBridge.broadcastEvent('ui.score.updated', const {
          'source': 'gui',
        });
        final fromServer = await clientCompleter.future.timeout(
          const Duration(seconds: 2),
        );
        expect(fromServer.event, equals('ui.score.updated'));
        expect(fromServer.payload['source'], equals('gui'));
      },
    );

    test(
      'GUI (StudioCompositionRoot + TunerViewModel) and MCP server synchronize ScoreSession and playback live via authenticated IPC',
      () async {
        final guiRoot = StudioCompositionRoot.create(
          workspaceRootOverride: tempWorkspace,
          rootDirectoryProvider: () async => tempWorkspace,
          disablePlatformPlugins: true,
        );
        addTearDown(() => guiRoot.dispose());

        final tunerVm = guiRoot.createTunerViewModel(seedDefaults: false);
        addTearDown(() => tunerVm.dispose());

        final port = await guiRoot.startIpcServer(
          port: 0,
          tunerViewModel: tunerVm,
        );
        final token = guiRoot.ipcAuthToken;
        expect(port, greaterThan(0));
        expect(token, isNotNull);
        expect(token, isNotEmpty);

        final mcpClientBridge = TunnerIpcBridge(
          logger: logger,
          authToken: token,
        );
        addTearDown(() => mcpClientBridge.close());
        final connected = await mcpClientBridge.connect(port: port);
        expect(connected, isTrue);

        facade.onIpcEvent = mcpClientBridge.emitEvent;
        final mcpGuiSub = mcpClientBridge.events.listen((event) {
          if (event.event == 'ui.score.updated') {
            facade.applyRemoteScoreUpdate(event.payload);
          }
        });
        addTearDown(() => mcpGuiSub.cancel());

        final registry = TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: false,
          ipcPort: port,
        );
        final dispatcher = McpDispatcher(registry: registry, logger: logger);
        await dispatcher.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );

        // 1) Agent composes a score -> GUI sees it live.
        await _callToolJson(
          dispatcher,
          id: 10,
          name: 'tunner_score_create',
          arguments: const {
            'title': 'Live Studio Sync Waltz',
            'timeSignature': '3/4',
            'measureCount': 2,
            'bpm': 108,
          },
        );
        await _callToolJson(
          dispatcher,
          id: 11,
          name: 'tunner_score_insert_note',
          arguments: const {
            'measureIndex': 0,
            'startTick': 0,
            'durationTicks': 4,
            'noteName': 'E4',
          },
        );
        await mcpClientBridge.flush();
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(
          tunerVm.activePackage.score.title,
          equals('Live Studio Sync Waltz'),
        );
        expect(
          tunerVm.activePackage.score.measures.first.notes.any(
            (n) => !n.isRest && n.noteName == 'E4',
          ),
          isTrue,
        );

        // 2) Agent triggers tunner_play -> GUI ScorePlaybackCoordinator starts playing.
        await _callToolJson(
          dispatcher,
          id: 12,
          name: 'tunner_play',
          arguments: const {'startMeasure': 0},
        );
        await mcpClientBridge.flush();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(tunerVm.scorePlaybackCoordinator.isPlaying, isTrue);

        // 3) User edits score in GUI -> MCP ScoreSession receives the edit live.
        tunerVm.insertOrUpdateScoreNote(
          measureIndex: 1,
          startTick: 0,
          durationTicks: 4,
          noteName: 'G4',
          playAudibleFeedback: false,
        );
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(
          facade.activeScore?.measures[1].notes.any(
            (n) => !n.isRest && n.noteName == 'G4',
          ),
          isTrue,
        );

        // 4) Agent triggers tunner_stop -> GUI ScorePlaybackCoordinator stops.
        await _callToolJson(dispatcher, id: 13, name: 'tunner_stop');
        await mcpClientBridge.flush();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(tunerVm.scorePlaybackCoordinator.isPlaying, isFalse);
      },
    );
  });
}
