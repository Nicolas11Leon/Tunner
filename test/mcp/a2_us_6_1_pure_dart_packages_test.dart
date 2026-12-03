import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _joinPath(List<String> parts) => parts.join(Platform.pathSeparator);

void _assertNoForbiddenImports(Directory dir) {
  final flutterImport = RegExp(
    r'''^\s*(?:import|export)\s+['"]package:flutter/''',
    multiLine: true,
  );
  final tunnerImport = RegExp(
    r'''^\s*(?:import|export)\s+['"]package:tunner/''',
    multiLine: true,
  );
  final dartUiImport = RegExp(
    r'''^\s*(?:import|export)\s+['"]dart:ui['"]''',
    multiLine: true,
  );

  for (final entity in dir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      final content = entity.readAsStringSync();
      expect(
        flutterImport.hasMatch(content),
        isFalse,
        reason: '${entity.path} must not import flutter',
      );
      expect(
        tunnerImport.hasMatch(content),
        isFalse,
        reason: '${entity.path} must not import tunner',
      );
      expect(
        dartUiImport.hasMatch(content),
        isFalse,
        reason: '${entity.path} must not import dart:ui',
      );
    }
  }
}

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
  final siblingDart = File(_joinPath([exeDir.path, dartFileName]));
  if (siblingDart.existsSync()) {
    return siblingDart.path;
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT']?.trim();
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final fromFlutterRoot = File(_joinPath([flutterRoot, 'bin', dartFileName]));
    if (fromFlutterRoot.existsSync()) {
      return fromFlutterRoot.path;
    }
  }

  final pathEnv = Platform.environment['PATH'] ?? '';
  final pathSeparator = Platform.isWindows ? ';' : ':';
  for (final entry in pathEnv.split(pathSeparator)) {
    final trimmed = entry.trim();
    if (trimmed.isEmpty) continue;
    final candidate = File(_joinPath([trimmed, dartFileName]));
    if (candidate.existsSync()) {
      return candidate.path;
    }
  }
  return null;
}

void main() {
  group('A2-US-6.1 Pure Dart Packages Verification', () {
    final rootDir = Directory.current.absolute.path;

    test(
      'packages/tunner_core exists and is pure Dart without tunner/flutter',
      () {
        final coreDir = Directory(
          _joinPath([rootDir, 'packages', 'tunner_core']),
        );
        expect(
          coreDir.existsSync(),
          isTrue,
          reason: 'packages/tunner_core must exist',
        );

        final pubspecFile = File(_joinPath([coreDir.path, 'pubspec.yaml']));
        expect(
          pubspecFile.existsSync(),
          isTrue,
          reason: 'tunner_core/pubspec.yaml must exist',
        );

        final pubspecContent = pubspecFile.readAsStringSync();
        expect(
          pubspecContent,
          contains('publish_to: none'),
          reason: 'tunner_core/pubspec.yaml should declare publish_to: none',
        );
        expect(
          RegExp(r'^\s*flutter\s*:', multiLine: true).hasMatch(pubspecContent),
          isFalse,
          reason: 'tunner_core must not depend on flutter',
        );
        expect(
          RegExp(r'^\s*tunner\s*:', multiLine: true).hasMatch(pubspecContent),
          isFalse,
          reason: 'tunner_core must not depend on tunner',
        );

        final libDir = Directory(_joinPath([coreDir.path, 'lib']));
        expect(libDir.existsSync(), isTrue);
        _assertNoForbiddenImports(libDir);
      },
    );

    test(
      'packages/tunner_mcp exists and is pure Dart without tunner/flutter',
      () {
        final mcpDir = Directory(
          _joinPath([rootDir, 'packages', 'tunner_mcp']),
        );
        expect(
          mcpDir.existsSync(),
          isTrue,
          reason: 'packages/tunner_mcp must exist',
        );

        final pubspecFile = File(_joinPath([mcpDir.path, 'pubspec.yaml']));
        expect(
          pubspecFile.existsSync(),
          isTrue,
          reason: 'packages/tunner_mcp/pubspec.yaml must exist',
        );

        final pubspecContent = pubspecFile.readAsStringSync();
        expect(
          pubspecContent,
          contains('publish_to: none'),
          reason: 'tunner_mcp/pubspec.yaml should declare publish_to: none',
        );
        expect(
          RegExp(r'^\s*flutter\s*:', multiLine: true).hasMatch(pubspecContent),
          isFalse,
          reason: 'packages/tunner_mcp must not depend on flutter',
        );
        expect(
          RegExp(r'^\s*tunner\s*:', multiLine: true).hasMatch(pubspecContent),
          isFalse,
          reason: 'packages/tunner_mcp must not depend on tunner app package',
        );
        expect(
          pubspecContent.contains('tunner_core'),
          isTrue,
          reason: 'tunner_mcp must depend on tunner_core',
        );

        final lockFile = File(_joinPath([mcpDir.path, 'pubspec.lock']));
        if (lockFile.existsSync()) {
          final lockContent = lockFile.readAsStringSync();
          expect(
            RegExp(r'^\s*flutter\s*:', multiLine: true).hasMatch(lockContent),
            isFalse,
            reason: 'tunner_mcp/pubspec.lock must not resolve flutter',
          );
          expect(
            RegExp(r'^\s*tunner\s*:', multiLine: true).hasMatch(lockContent),
            isFalse,
            reason: 'tunner_mcp/pubspec.lock must not resolve tunner',
          );
          expect(
            RegExp(r'^\s*hooks\s*:', multiLine: true).hasMatch(lockContent),
            isFalse,
            reason: 'tunner_mcp/pubspec.lock must not pull build hooks',
          );
        }

        for (final dirName in ['lib', 'bin']) {
          final dir = Directory(_joinPath([mcpDir.path, dirName]));
          if (dir.existsSync()) {
            _assertNoForbiddenImports(dir);
          }
        }
      },
    );

    test(
      'dart run in packages/tunner_mcp emits clean JSON-RPC stdout without build hooks',
      () async {
        final dartExe = _resolveDartExecutable();
        expect(dartExe, isNotNull, reason: 'Dart executable must be available');

        final mcpDir = _joinPath([rootDir, 'packages', 'tunner_mcp']);
        final tempWorkspace = Directory.systemTemp.createTempSync(
          'tunner_mcp_pure_dart_e2e_',
        );
        addTearDown(() {
          if (tempWorkspace.existsSync()) {
            tempWorkspace.deleteSync(recursive: true);
          }
        });

        final process = await Process.start(dartExe!, [
          'run',
          'bin/tunner_mcp_server.dart',
          '--workspace=${tempWorkspace.path}',
          '--headless-only',
        ], workingDirectory: mcpDir);

        final stdoutFuture = process.stdout.transform(utf8.decoder).join();
        final stderrFuture = process.stderr.transform(utf8.decoder).join();

        process.stdin.writeln(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'initialize',
            'params': {
              'protocolVersion': '2024-11-05',
              'clientInfo': {'name': 'pure-dart-test', 'version': '1.0.0'},
            },
          }),
        );
        process.stdin.writeln(
          jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
        );
        process.stdin.writeln(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 2,
            'method': 'tools/call',
            'params': {
              'name': 'tunner_theory_note_to_hz',
              'arguments': {'note': 'A4'},
            },
          }),
        );
        await process.stdin.flush();
        await process.stdin.close();

        final exitCode = await process.exitCode.timeout(
          const Duration(seconds: 30),
        );
        final stdoutText = await stdoutFuture;
        final stderrText = await stderrFuture;

        expect(
          exitCode,
          equals(0),
          reason:
              'Expected clean exit from tunner_mcp_server; stderr:\n$stderrText',
        );
        expect(
          stdoutText.contains('Running build hooks'),
          isFalse,
          reason:
              'Pure Dart tunner_mcp stdout must not contain build hook noise',
        );

        final lines = stdoutText
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList(growable: false);
        expect(lines.length, equals(2));

        final initJson = jsonDecode(lines[0]) as Map<String, dynamic>;
        expect(initJson['jsonrpc'], equals('2.0'));
        expect(initJson['id'], equals(1));
        final initResult = initJson['result'] as Map<String, dynamic>;
        expect(initResult['protocolVersion'], equals('2024-11-05'));
        expect(
          (initResult['serverInfo'] as Map<String, dynamic>)['name'],
          equals('tunner-mcp-server'),
        );

        final toolJson = jsonDecode(lines[1]) as Map<String, dynamic>;
        expect(toolJson['jsonrpc'], equals('2.0'));
        expect(toolJson['id'], equals(2));
        final toolResult = toolJson['result'] as Map<String, dynamic>;
        expect(toolResult['isError'], isFalse);
        final structured = toolResult['structuredData'] as Map<String, dynamic>;
        expect(structured['midi'], equals(69));
        expect(structured['frequencyHz'], equals(440.0));
      },
      timeout: const Timeout(Duration(seconds: 45)),
    );

    test('tool/build_mcp.sh exists and is executable', () {
      final buildScript = File(_joinPath([rootDir, 'tool', 'build_mcp.sh']));
      expect(
        buildScript.existsSync(),
        isTrue,
        reason: 'tool/build_mcp.sh must exist',
      );

      final content = buildScript.readAsStringSync();
      expect(content.isNotEmpty, isTrue);
      expect(content, contains('scripts/build_mcp_cli.sh'));
    });
  });
}
