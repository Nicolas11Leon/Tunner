@Timeout(Duration(minutes: 5))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

/// Resolves a working `dart` executable across CI (`ubuntu`, `windows`,
/// `macos`) and local Flutter SDK installations.
String? _resolveDartExecutable() {
  final resolved = Platform.resolvedExecutable;
  final resolvedName = resolved
      .split(Platform.pathSeparator)
      .last
      .toLowerCase();
  if (resolvedName == 'dart' || resolvedName == 'dart.exe') {
    return resolved;
  }

  final exeDir = File(resolved).parent;
  final dartFileName = Platform.isWindows ? 'dart.exe' : 'dart';
  final siblingDart = File(
    '${exeDir.path}${Platform.pathSeparator}$dartFileName',
  );
  if (siblingDart.existsSync()) {
    return siblingDart.path;
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT']?.trim();
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final fromFlutterRoot = File(
      '$flutterRoot${Platform.pathSeparator}bin${Platform.pathSeparator}$dartFileName',
    );
    if (fromFlutterRoot.existsSync()) {
      return fromFlutterRoot.path;
    }
  }

  const localFallback = '/home/nicomania11/desarrollo/flutter/bin/dart';
  if (!Platform.isWindows && File(localFallback).existsSync()) {
    return localFallback;
  }

  final pathEnv = Platform.environment['PATH'] ?? '';
  final pathSeparator = Platform.isWindows ? ';' : ':';
  for (final entry in pathEnv.split(pathSeparator)) {
    final trimmed = entry.trim();
    if (trimmed.isEmpty) continue;
    final candidate = File('$trimmed${Platform.pathSeparator}$dartFileName');
    if (candidate.existsSync()) {
      return candidate.path;
    }
  }
  return null;
}

/// Lightweight JSON-RPC 2.0 stdio client talking over real OS pipes to the
/// compiled AOT `tunner_mcp_server` process.
class _StdioMcpProcessClient {
  final Process process;
  final List<String> stderrLines = <String>[];
  final Map<Object, Completer<Map<String, dynamic>>> _pendingById =
      <Object, Completer<Map<String, dynamic>>>{};
  final List<Map<String, dynamic>> _unmatchedMessages =
      <Map<String, dynamic>>[];

  late final StreamSubscription<String> _stdoutSub;
  late final StreamSubscription<String> _stderrSub;
  bool _closed = false;

  _StdioMcpProcessClient._(this.process) {
    _stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          _onStdoutLine,
          onError: (Object error, StackTrace stackTrace) {
            _failAllPending(
              StateError('stdout stream error: $error\n$stackTrace'),
            );
          },
          onDone: () {
            _failAllPending(
              StateError(
                'MCP server closed stdout unexpectedly. stderr:\n${stderrLines.join('\n')}',
              ),
            );
          },
        );

    _stderrSub = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(stderrLines.add);
  }

  static Future<_StdioMcpProcessClient> start({
    required String binaryPath,
    required List<String> args,
  }) async {
    final process = await Process.start(binaryPath, args);
    return _StdioMcpProcessClient._(process);
  }

  void _onStdoutLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;

    final decoded = jsonDecode(trimmed);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('Expected JSON object from MCP stdout, got: $line');
    }

    final id = decoded['id'];
    if (id != null && _pendingById.containsKey(id)) {
      final completer = _pendingById.remove(id)!;
      if (!completer.isCompleted) {
        completer.complete(decoded);
      }
      return;
    }
    _unmatchedMessages.add(decoded);
  }

  void _failAllPending(Object error) {
    final pending = _pendingById.values.toList(growable: false);
    _pendingById.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    }
  }

  Future<Map<String, dynamic>> sendRequest({
    required Object id,
    required String method,
    Map<String, dynamic>? params,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final completer = Completer<Map<String, dynamic>>();
    _pendingById[id] = completer;

    final payload = <String, dynamic>{
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': ?params,
    };
    process.stdin.writeln(jsonEncode(payload));
    await process.stdin.flush();

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pendingById.remove(id);
        throw TimeoutException(
          'Timed out waiting for JSON-RPC response to "$method" (id=$id). '
          'stderr:\n${stderrLines.join('\n')}',
          timeout,
        );
      },
    );
  }

  Future<void> sendNotification({
    required String method,
    Map<String, dynamic>? params,
  }) async {
    final payload = <String, dynamic>{
      'jsonrpc': '2.0',
      'method': method,
      'params': ?params,
    };
    process.stdin.writeln(jsonEncode(payload));
    await process.stdin.flush();
  }

  List<Map<String, dynamic>> get unmatchedMessages =>
      List<Map<String, dynamic>>.unmodifiable(_unmatchedMessages);

  Future<int> closeStdinAndWaitForExit({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    await process.stdin.close();
    final exitCode = await process.exitCode.timeout(timeout);
    await dispose();
    return exitCode;
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    await _stdoutSub.cancel();
    await _stderrSub.cancel();
  }
}

void main() {
  late String binaryPath;
  String? expectedPrebuiltHash;
  Directory? tempBuildDir;

  setUpAll(() async {
    final binaryFileName = Platform.isWindows
        ? 'tunner_mcp_server.exe'
        : 'tunner_mcp_server';
    final envBinary = Platform.environment['TUNNER_MCP_BINARY']?.trim();
    final defaultPrebuilt = File(
      'build${Platform.pathSeparator}mcp_cli${Platform.pathSeparator}'
      'bundle${Platform.pathSeparator}bin${Platform.pathSeparator}$binaryFileName',
    );

    if (envBinary != null &&
        envBinary.isNotEmpty &&
        File(envBinary).existsSync()) {
      binaryPath = File(envBinary).absolute.path;
      final buildHashFile = File(
        '${File(envBinary).parent.parent.parent.path}${Platform.pathSeparator}BUILD_HASH',
      );
      if (buildHashFile.existsSync()) {
        final raw = buildHashFile.readAsStringSync().trim();
        if (raw.isNotEmpty) expectedPrebuiltHash = raw;
      }
      return;
    }

    if (defaultPrebuilt.existsSync()) {
      binaryPath = defaultPrebuilt.absolute.path;
      final buildHashFile = File(
        'build${Platform.pathSeparator}mcp_cli${Platform.pathSeparator}BUILD_HASH',
      );
      if (buildHashFile.existsSync()) {
        final raw = buildHashFile.readAsStringSync().trim();
        if (raw.isNotEmpty) expectedPrebuiltHash = raw;
      }
      return;
    }

    final dartExe = _resolveDartExecutable();
    if (dartExe == null) {
      fail('Unable to locate Dart SDK executable to compile AOT MCP binary.');
    }

    tempBuildDir = Directory.systemTemp.createTempSync('tunner_mcp_aot_build_');
    final buildResult = await Process.run(dartExe, [
      'build',
      'cli',
      '--target=bin/tunner_mcp_server.dart',
      '-o',
      tempBuildDir!.path,
    ]);

    expect(
      buildResult.exitCode,
      equals(0),
      reason:
          'dart build cli failed (exit=${buildResult.exitCode}):\n'
          'stdout:\n${buildResult.stdout}\nstderr:\n${buildResult.stderr}',
    );

    final compiledBinary = File(
      '${tempBuildDir!.path}${Platform.pathSeparator}bundle'
      '${Platform.pathSeparator}bin${Platform.pathSeparator}$binaryFileName',
    );
    expect(
      compiledBinary.existsSync(),
      isTrue,
      reason: 'Compiled AOT binary missing at ${compiledBinary.path}',
    );
    binaryPath = compiledBinary.path;
  });

  tearDownAll(() {
    if (tempBuildDir != null && tempBuildDir!.existsSync()) {
      tempBuildDir!.deleteSync(recursive: true);
    }
  });

  group('MCP AOT Binary Real Process E2E (MCP-28, MCP-29)', () {
    late Directory tempWorkspace;

    setUp(() {
      tempWorkspace = Directory.systemTemp.createTempSync('tunner_aot_e2e_ws_');
    });

    tearDown(() {
      if (tempWorkspace.existsSync()) {
        tempWorkspace.deleteSync(recursive: true);
      }
    });

    test(
      'executes full stdio JSON-RPC lifecycle against compiled AOT binary and exits cleanly on stdin EOF',
      () async {
        final client = await _StdioMcpProcessClient.start(
          binaryPath: binaryPath,
          args: ['--workspace', tempWorkspace.path, '--headless-only'],
        );
        var processClosed = false;
        addTearDown(() async {
          if (!processClosed) {
            client.process.kill();
            await client.dispose();
          }
        });

        // 1. initialize
        final initResp = await client.sendRequest(
          id: 1,
          method: 'initialize',
          params: const {
            'protocolVersion': '2024-11-05',
            'clientInfo': {'name': 'aot-e2e-runner', 'version': '1.0.0'},
          },
        );
        expect(initResp['jsonrpc'], equals('2.0'));
        expect(initResp['id'], equals(1));
        expect(initResp.containsKey('error'), isFalse);

        final initResult = initResp['result'] as Map<String, dynamic>;
        expect(initResult['protocolVersion'], equals('2024-11-05'));

        final capabilities = initResult['capabilities'] as Map<String, dynamic>;
        expect(capabilities.containsKey('resources'), isTrue);
        expect(capabilities.containsKey('tools'), isTrue);
        expect(capabilities.containsKey('prompts'), isTrue);

        final serverInfo = initResult['serverInfo'] as Map<String, dynamic>;
        expect(serverInfo['name'], equals('tunner-mcp-server'));
        expect(serverInfo['version'], isA<String>());
        expect((serverInfo['version'] as String).trim(), isNotEmpty);

        final buildHash = serverInfo['buildHash'];
        expect(buildHash, isA<String>());
        expect((buildHash as String).trim(), isNotEmpty);
        if (expectedPrebuiltHash != null) {
          expect(buildHash, equals(expectedPrebuiltHash));
        }

        // 2. notifications/initialized (must produce no response or error)
        await client.sendNotification(method: 'notifications/initialized');

        // 3. tools/list
        final listResp = await client.sendRequest(id: 2, method: 'tools/list');
        expect(listResp.containsKey('error'), isFalse);
        final listResult = listResp['result'] as Map<String, dynamic>;
        final tools = listResult['tools'] as List<dynamic>;
        expect(tools.length, greaterThanOrEqualTo(162));

        final toolNames = tools
            .map((entry) => (entry as Map<String, dynamic>)['name'] as String)
            .toList(growable: false);
        expect(
          toolNames.toSet().length,
          equals(toolNames.length),
          reason: 'Tool catalog must have zero duplicate tool names',
        );
        expect(
          toolNames,
          containsAll(<String>[
            'tunner_server_health',
            'tunner_fs_write_file',
            'tunner_fs_read_file',
            'tunner_score_create',
          ]),
        );

        // 4a. tools/call -> tunner_server_health
        final healthResp = await client.sendRequest(
          id: 3,
          method: 'tools/call',
          params: const {
            'name': 'tunner_server_health',
            'arguments': <String, dynamic>{},
          },
        );
        expect(healthResp.containsKey('error'), isFalse);
        final healthResult = healthResp['result'] as Map<String, dynamic>;
        expect(healthResult['isError'], isFalse);

        final healthData =
            healthResult['structuredData'] as Map<String, dynamic>;
        expect(healthData['status'], equals('ready'));
        expect(healthData['headlessOnly'], isTrue);
        expect(
          healthData['workspacePath'],
          equals(tempWorkspace.resolveSymbolicLinksSync()),
        );
        final counts = healthData['registeredCounts'] as Map<String, dynamic>;
        expect(
          counts['modules'],
          equals(TunnerMcpBootstrap.expectedModuleCount),
        );

        // 4b. tools/call -> tunner_fs_write_file & tunner_fs_read_file
        const probeRelPath = 'notes/aot_e2e_probe.txt';
        const probePayload = 'Tunner AOT MCP Server E2E verified';

        final writeResp = await client.sendRequest(
          id: 4,
          method: 'tools/call',
          params: const {
            'name': 'tunner_fs_write_file',
            'arguments': {
              'relativePath': probeRelPath,
              'content': probePayload,
            },
          },
        );
        expect(writeResp.containsKey('error'), isFalse);
        final writeResult = writeResp['result'] as Map<String, dynamic>;
        expect(writeResult['isError'], isFalse);

        final writtenFile = File(
          '${tempWorkspace.path}${Platform.pathSeparator}notes'
          '${Platform.pathSeparator}aot_e2e_probe.txt',
        );
        expect(writtenFile.existsSync(), isTrue);
        expect(writtenFile.readAsStringSync(), equals(probePayload));

        final readResp = await client.sendRequest(
          id: 5,
          method: 'tools/call',
          params: const {
            'name': 'tunner_fs_read_file',
            'arguments': {'relativePath': probeRelPath},
          },
        );
        expect(readResp.containsKey('error'), isFalse);
        final readResult = readResp['result'] as Map<String, dynamic>;
        expect(readResult['isError'], isFalse);
        final readData = readResult['structuredData'] as Map<String, dynamic>;
        expect(readData['content'], equals(probePayload));

        // 4c. Workspace path traversal must return security error without crashing process
        final escapeResp = await client.sendRequest(
          id: 6,
          method: 'tools/call',
          params: const {
            'name': 'tunner_fs_read_file',
            'arguments': {'relativePath': '../outside_secret.txt'},
          },
        );
        final escapeError = escapeResp['error'] as Map<String, dynamic>?;
        expect(escapeError, isNotNull);
        expect(escapeError!['code'], equals(McpErrorCodes.securityViolation));

        expect(client.unmatchedMessages, isEmpty);

        // 5. Close stdin and verify clean termination without hanging
        final exitCode = await client.closeStdinAndWaitForExit();
        processClosed = true;
        expect(exitCode, equals(0));
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      'exits immediately with non-zero status when launched with --workspace=/',
      () async {
        final forbiddenRoot = Platform.isWindows ? r'C:\' : '/';
        final result = await Process.run(binaryPath, [
          '--workspace=$forbiddenRoot',
          '--headless-only',
        ]).timeout(const Duration(seconds: 15));

        expect(result.exitCode, isNonZero);
        expect(result.stderr.toString(), isNotEmpty);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });
}
