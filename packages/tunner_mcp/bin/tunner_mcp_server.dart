import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:tunner_mcp/tunner_mcp.dart';

class _CliConfig {
  final String workspacePath;
  final int? ipcPort;
  final String? ipcToken;
  final bool headlessOnly;

  const _CliConfig({
    required this.workspacePath,
    required this.ipcPort,
    required this.ipcToken,
    required this.headlessOnly,
  });

  factory _CliConfig.parse(List<String> args) {
    final workspacePath = WorkspacePathGuard.resolveCliWorkspacePath(args);
    final parser = ArgParser(allowTrailingOptions: true)
      ..addOption('workspace')
      ..addOption('ipc-port')
      ..addOption('ipc-token')
      ..addFlag('headless-only', negatable: false, defaultsTo: false);

    final ArgResults parsed;
    try {
      parsed = parser.parse(args);
    } on FormatException catch (e) {
      throw McpException.invalidParams('Invalid CLI arguments: ${e.message}');
    }

    final headlessOnly = parsed['headless-only'] as bool;
    int? ipcPort;
    final rawPort = (parsed['ipc-port'] as String?)?.trim();
    if (rawPort != null && rawPort.isNotEmpty) {
      final parsedPort = int.tryParse(rawPort);
      if (parsedPort != null && parsedPort > 0 && parsedPort <= 65535) {
        ipcPort = parsedPort;
      } else {
        stderr.writeln(
          '[WARN][TunnerMcpCli] Ignoring invalid --ipc-port value: $rawPort',
        );
      }
    }

    final rawToken =
        ((parsed['ipc-token'] as String?) ??
                Platform.environment['TUNNER_IPC_TOKEN'])
            ?.trim();
    final ipcToken = (rawToken != null && rawToken.isNotEmpty)
        ? rawToken
        : null;

    return _CliConfig(
      workspacePath: workspacePath,
      ipcPort: headlessOnly ? null : ipcPort,
      ipcToken: headlessOnly ? null : ipcToken,
      headlessOnly: headlessOnly,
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

      final pathGuard = WorkspacePathGuard.fromDirectory(workspaceDir);

      TunnerIpcBridge? ipcBridge;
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
          stderr.writeln(
            '[INFO][TunnerMcpServer] Connected live IPC bridge on 127.0.0.1:${config.ipcPort} '
            '(auth=${config.ipcToken != null ? 'enabled' : 'disabled'})',
          );
        } else {
          await bridge.close();
        }
      }

      final registry = TunnerMcpCoreBootstrap.createRegistry(
        pathGuard: pathGuard,
        headlessOnly: config.headlessOnly,
        ipcPort: ipcBridge?.connectedPort,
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
        '[INFO][TunnerMcpServer] Starting pure Dart tunner-mcp-server '
        '(buildHash=$buildHash, '
        'workspace=${workspaceDir.path}, headlessOnly=${config.headlessOnly}, '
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
        await ipcBridge?.close();
        exit(0);
      }

      StreamSubscription<ProcessSignal>? sigintSub;
      StreamSubscription<ProcessSignal>? sigtermSub;

      try {
        sigintSub = ProcessSignal.sigint.watch().listen((_) {
          unawaited(shutdown('SIGINT'));
        });
      } catch (_) {}

      if (!Platform.isWindows) {
        try {
          sigtermSub = ProcessSignal.sigterm.watch().listen((_) {
            unawaited(shutdown('SIGTERM'));
          });
        } catch (_) {}
      }

      try {
        await transport.start();
      } finally {
        await sigintSub?.cancel();
        await sigtermSub?.cancel();
        await ipcBridge?.close();
      }
    },
    (error, stack) {
      stderr.writeln('[ERROR][TunnerMcpServer] Uncaught async error: $error');
    },
  );
}
