import 'dart:async';
import 'dart:io';

import 'package:tunner/core/logging/infrastructure/studio_stderr_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/ipc/tunner_ipc_bridge.dart';
import 'package:tunner/mcp/protocol/mcp_build_info.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_stdio_transport.dart';
import 'package:tunner/mcp/security/workspace_path_guard.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

/// Parsed CLI options for the native Dart Tunner MCP Server.
class _CliConfig {
  final String workspacePath;
  final int? ipcPort;
  final String? ipcToken;
  final bool headlessOnly;
  final String toolset;

  const _CliConfig({
    required this.workspacePath,
    required this.ipcPort,
    required this.ipcToken,
    required this.headlessOnly,
    required this.toolset,
  });

  factory _CliConfig.parse(List<String> args) {
    final workspacePath = WorkspacePathGuard.resolveCliWorkspacePath(args);
    int? ipcPort;
    String? ipcToken = Platform.environment['TUNNER_IPC_TOKEN']?.trim();
    if (ipcToken != null && ipcToken.isEmpty) {
      ipcToken = null;
    }
    bool headlessOnly = false;
    String toolset = TunnerMcpBootstrap.defaultToolset;

    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (arg.startsWith('--workspace=')) {
        continue;
      } else if (arg == '--workspace') {
        i++;
      } else if (arg.startsWith('--ipc-port=')) {
        final rawPort = arg.substring('--ipc-port='.length).trim();
        final parsed = int.tryParse(rawPort);
        if (parsed != null && parsed > 0 && parsed <= 65535) {
          ipcPort = parsed;
        } else {
          stderr.writeln(
            '[WARN][TunnerMcpCli] Ignoring invalid --ipc-port value: $rawPort',
          );
        }
      } else if (arg == '--ipc-port' && i + 1 < args.length) {
        final rawPort = args[++i].trim();
        final parsed = int.tryParse(rawPort);
        if (parsed != null && parsed > 0 && parsed <= 65535) {
          ipcPort = parsed;
        }
      } else if (arg.startsWith('--ipc-token=')) {
        final rawToken = arg.substring('--ipc-token='.length).trim();
        if (rawToken.isNotEmpty) {
          ipcToken = rawToken;
        }
      } else if (arg == '--ipc-token' && i + 1 < args.length) {
        final rawToken = args[++i].trim();
        if (rawToken.isNotEmpty) {
          ipcToken = rawToken;
        }
      } else if (arg == '--headless-only') {
        headlessOnly = true;
      } else if (arg.startsWith('--toolset=')) {
        toolset = arg.substring('--toolset='.length).trim();
      } else if (arg == '--toolset' && i + 1 < args.length) {
        toolset = args[++i].trim();
      }
    }

    try {
      toolset = TunnerMcpBootstrap.normalizeToolset(toolset);
    } on ArgumentError catch (e) {
      throw McpException.invalidParams(e.message.toString());
    }

    return _CliConfig(
      workspacePath: workspacePath,
      ipcPort: headlessOnly ? null : ipcPort,
      ipcToken: headlessOnly ? null : ipcToken,
      headlessOnly: headlessOnly,
      toolset: toolset,
    );
  }
}

Future<void> main(List<String> args) async {
  await runZonedGuarded(
    () async {
      late final _CliConfig config;
      try {
        config = _CliConfig.parse(args);
      } on McpException catch (e) {
        stderr.writeln('[ERROR][TunnerMcpCli] ${e.message}');
        exit(2);
      }
      const logger = StudioStderrLogger();

      final workspaceDir = Directory(config.workspacePath).absolute;
      if (!workspaceDir.existsSync()) {
        workspaceDir.createSync(recursive: true);
      }

      final facade = TunnerHeadlessFacade.create(
        workspaceDirectory: workspaceDir,
        logger: logger,
      );

      TunnerIpcBridge? ipcBridge;
      StreamSubscription<TunnerIpcEvent>? ipcEventSub;
      if (!config.headlessOnly && config.ipcPort != null) {
        final bridge = TunnerIpcBridge(
          logger: logger,
          authToken: config.ipcToken,
        );
        final connected = await bridge.connect(
          port: config.ipcPort!,
          authToken: config.ipcToken,
        );
        if (connected) {
          ipcBridge = bridge;
          facade.onIpcEvent = bridge.emitEvent;
          ipcEventSub = bridge.events.listen((event) {
            if (event.event == 'ui.score.updated') {
              facade.applyRemoteScoreUpdate(event.payload);
            }
          });
          stderr.writeln(
            '[INFO][TunnerMcpServer] Connected live IPC bridge on 127.0.0.1:${config.ipcPort} '
            '(auth=${config.ipcToken != null ? 'enabled' : 'disabled'})',
          );
        } else {
          await bridge.close();
        }
      }

      final registry = TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: config.headlessOnly,
        ipcPort: ipcBridge?.connectedPort,
        toolset: config.toolset,
      );

      final buildHash = McpBuildInfo.buildHash;

      late final McpStdioTransport transport;
      final dispatcher = McpDispatcher(
        registry: registry,
        logger: logger,
        buildHash: buildHash,
        onNotification: (notif) {
          unawaited(transport.sendNotification(notif));
        },
      );

      transport = McpStdioTransport(dispatcher: dispatcher, logger: logger);

      stderr.writeln(
        '[INFO][TunnerMcpServer] Starting tunner-mcp-server '
        '(buildHash=$buildHash, '
        'workspace=${workspaceDir.path}, headlessOnly=${config.headlessOnly}, '
        'toolset=${config.toolset}, '
        'ipcPort=${ipcBridge?.connectedPort ?? 'disabled'}, '
        'modules=${registry.registeredModules.length}, '
        'resources=${registry.resourceCount}, '
        'tools=${registry.toolCount}, '
        'prompts=${registry.promptCount})',
      );

      bool shuttingDown = false;
      Future<void> shutdown(String signalName) async {
        if (shuttingDown) return;
        shuttingDown = true;
        stderr.writeln(
          '[INFO][TunnerMcpServer] Received $signalName; shutting down cleanly.',
        );
        await transport.stop();
        facade.onIpcEvent = null;
        await ipcEventSub?.cancel();
        await ipcBridge?.close();
        facade.dispose();
        exit(0);
      }

      StreamSubscription<ProcessSignal>? sigintSub;
      StreamSubscription<ProcessSignal>? sigtermSub;

      try {
        sigintSub = ProcessSignal.sigint.watch().listen((_) {
          unawaited(shutdown('SIGINT'));
        });
      } catch (_) {
        // Platform does not support SIGINT signal watching.
      }

      if (!Platform.isWindows) {
        try {
          sigtermSub = ProcessSignal.sigterm.watch().listen((_) {
            unawaited(shutdown('SIGTERM'));
          });
        } catch (_) {
          // Platform does not support SIGTERM signal watching.
        }
      }

      try {
        await transport.start();
      } finally {
        await sigintSub?.cancel();
        await sigtermSub?.cancel();
        facade.onIpcEvent = null;
        await ipcEventSub?.cancel();
        await ipcBridge?.close();
        facade.dispose();
      }
    },
    (error, stack) {
      stderr.writeln('[ERROR][TunnerMcpServer] Uncaught async error: $error');
    },
  );
}
