import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/security/workspace_path_guard.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  group('WorkspacePathGuard root validation & CLI defaults (MCP-01)', () {
    late Directory tempRoot;
    late Directory safeWorkspace;

    setUp(() async {
      final rawTemp = Directory.systemTemp.createTempSync('tunner_guard_root_');
      tempRoot = Directory(rawTemp.resolveSymbolicLinksSync());
      safeWorkspace = Directory('${tempRoot.path}/safe_ws')
        ..createSync(recursive: true);
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('rejects empty, whitespace, "/", and "\$HOME" as workspaceRoot', () {
      final home = Platform.environment['HOME'] ?? '/home/test_user';
      final env = <String, String>{'HOME': home};

      expect(
        () => WorkspacePathGuard(workspaceRoot: '', environment: env),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );
      expect(
        () => WorkspacePathGuard(workspaceRoot: '   ', environment: env),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );
      expect(
        () => WorkspacePathGuard(workspaceRoot: '/', environment: env),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );
      expect(
        () => WorkspacePathGuard(workspaceRoot: home, environment: env),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );
      expect(
        () => WorkspacePathGuard(workspaceRoot: '$home/', environment: env),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );
    });

    test('rejects symlinks pointing to "/" or "\$HOME" as workspaceRoot', () {
      final fakeHome = Directory('${tempRoot.path}/fake_home')
        ..createSync(recursive: true);
      final env = <String, String>{'HOME': fakeHome.path};

      final linkToRoot = Link('${tempRoot.path}/link_to_root')..createSync('/');
      final linkToHome = Link('${tempRoot.path}/link_to_home')
        ..createSync(fakeHome.path);

      expect(
        () => WorkspacePathGuard(
          workspaceRoot: linkToRoot.path,
          environment: env,
        ),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );

      expect(
        () => WorkspacePathGuard(
          workspaceRoot: linkToHome.path,
          environment: env,
        ),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );

      expect(
        () => TunnerHeadlessFacade.create(
          workspaceDirectory: Directory('/'),
          logger: const NoOpStudioLogger(),
        ),
        throwsA(
          isA<McpException>().having(
            (e) => e.code,
            'code',
            McpErrorCodes.securityViolation,
          ),
        ),
      );

      final realHome = Platform.environment['HOME'];
      if (realHome != null && realHome.trim().isNotEmpty) {
        expect(
          () => TunnerHeadlessFacade.create(
            workspaceDirectory: Directory(realHome),
            logger: const NoOpStudioLogger(),
          ),
          throwsA(
            isA<McpException>().having(
              (e) => e.code,
              'code',
              McpErrorCodes.securityViolation,
            ),
          ),
        );
      }
    });

    test(
      'resolves platform-specific safe default workspace paths when --workspace is omitted',
      () {
        expect(
          WorkspacePathGuard.resolveDefaultWorkspacePath(
            environment: const {
              'XDG_DATA_HOME': '/var/data/xdg',
              'HOME': '/home/alice',
            },
            isWindows: false,
            isMacOS: false,
          ),
          '/var/data/xdg/tunner/mcp_workspace',
        );

        expect(
          WorkspacePathGuard.resolveDefaultWorkspacePath(
            environment: const {'XDG_DATA_HOME': '', 'HOME': '/home/alice'},
            isWindows: false,
            isMacOS: false,
          ),
          '/home/alice/.local/share/tunner/mcp_workspace',
        );

        expect(
          WorkspacePathGuard.resolveDefaultWorkspacePath(
            environment: const {
              'APPDATA': r'C:\Users\alice\AppData\Roaming',
              'USERPROFILE': r'C:\Users\alice',
            },
            isWindows: true,
            isMacOS: false,
          ),
          r'C:\Users\alice\AppData\Roaming\Tunner\mcp_workspace',
        );

        expect(
          WorkspacePathGuard.resolveDefaultWorkspacePath(
            environment: const {'HOME': '/Users/alice'},
            isWindows: false,
            isMacOS: true,
          ),
          '/Users/alice/Library/Application Support/Tunner/mcp_workspace',
        );
      },
    );

    test(
      'CLI argument resolution accepts valid workspace and rejects --workspace=/ and --workspace=\$HOME',
      () {
        final fakeHome = Directory('${tempRoot.path}/cli_home')
          ..createSync(recursive: true);
        final env = <String, String>{
          'HOME': fakeHome.path,
          'XDG_DATA_HOME': '${tempRoot.path}/xdg_data',
        };

        final defaultPath = WorkspacePathGuard.resolveCliWorkspacePath(
          const [],
          environment: env,
          isWindows: false,
          isMacOS: false,
        );
        expect(
          defaultPath.replaceAll('\\', '/'),
          '${tempRoot.path.replaceAll('\\', '/')}/xdg_data/tunner/mcp_workspace',
        );

        final explicitPath = WorkspacePathGuard.resolveCliWorkspacePath(
          ['--workspace=${safeWorkspace.path}'],
          environment: env,
          isWindows: false,
          isMacOS: false,
        );
        expect(
          explicitPath.replaceAll('\\', '/'),
          safeWorkspace.resolveSymbolicLinksSync().replaceAll('\\', '/'),
        );

        expect(
          () => WorkspacePathGuard.resolveCliWorkspacePath(
            const ['--workspace=/'],
            environment: env,
            isWindows: false,
            isMacOS: false,
          ),
          throwsA(isA<McpException>()),
        );

        expect(
          () => WorkspacePathGuard.resolveCliWorkspacePath(
            ['--workspace', fakeHome.path],
            environment: env,
            isWindows: false,
            isMacOS: false,
          ),
          throwsA(isA<McpException>()),
        );

        expect(
          () => WorkspacePathGuard.resolveCliWorkspacePath(
            const ['--workspace='],
            environment: env,
            isWindows: false,
            isMacOS: false,
          ),
          throwsA(isA<McpException>()),
        );
      },
    );

    test(
      'bin/tunner_mcp_server.dart exits non-zero when --workspace=/ or --workspace=\$HOME',
      () async {
        final dartExe = Platform.resolvedExecutable.endsWith('dart')
            ? Platform.resolvedExecutable
            : '/home/nicomania11/desarrollo/flutter/bin/dart';
        if (!File(dartExe).existsSync()) {
          return;
        }

        final home = Platform.environment['HOME'] ?? '/home/nicomania11';
        final rootProc = await Process.run(dartExe, [
          'run',
          'bin/tunner_mcp_server.dart',
          '--workspace=/',
          '--headless-only',
        ]);
        expect(rootProc.exitCode, isNonZero);

        final homeProc = await Process.run(dartExe, [
          'run',
          'bin/tunner_mcp_server.dart',
          '--workspace=$home',
          '--headless-only',
        ]);
        expect(homeProc.exitCode, isNonZero);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });

  group('WorkspacePathGuard symlink & traversal enforcement (MCP-02)', () {
    late Directory tempRoot;
    late Directory workspaceDir;
    late Directory outsideDir;
    late File outsideSecretFile;
    late File insideRealFile;
    late Link leafOutsideLink;
    late Link leafInsideLink;
    late Link leafDanglingLink;
    late Link intermediateOutsideDirLink;
    late WorkspacePathGuard guard;

    setUp(() async {
      tempRoot = Directory.systemTemp.createTempSync('tunner_guard_sym_');
      workspaceDir = Directory('${tempRoot.path}/workspace')
        ..createSync(recursive: true);
      outsideDir = Directory('${tempRoot.path}/outside')
        ..createSync(recursive: true);
      outsideSecretFile = File('${outsideDir.path}/secret.txt')
        ..writeAsStringSync('OUTSIDE_SECRET');
      insideRealFile = File('${workspaceDir.path}/real_inside.txt')
        ..writeAsStringSync('INSIDE_REAL');

      leafOutsideLink = Link('${workspaceDir.path}/leaf_out.txt')
        ..createSync(outsideSecretFile.path);
      leafInsideLink = Link('${workspaceDir.path}/leaf_in.txt')
        ..createSync(insideRealFile.path);
      leafDanglingLink = Link('${workspaceDir.path}/leaf_dangling.txt')
        ..createSync('${outsideDir.path}/dangling_target.txt');
      intermediateOutsideDirLink = Link('${workspaceDir.path}/ext_dir')
        ..createSync(outsideDir.path);

      guard = WorkspacePathGuard.fromDirectory(workspaceDir);
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('rejects leaf symlinks pointing outside, inside, or dangling', () {
      for (final target in [
        'leaf_out.txt',
        leafOutsideLink.path,
        'leaf_in.txt',
        leafInsideLink.path,
        'leaf_dangling.txt',
        leafDanglingLink.path,
      ]) {
        expect(
          () => guard.resolveFile(target),
          throwsA(
            isA<McpException>().having(
              (e) => e.code,
              'code',
              McpErrorCodes.securityViolation,
            ),
          ),
          reason: 'Leaf symlink "$target" must be rejected',
        );
        expect(
          () => guard.resolveRelativePath(target),
          throwsA(
            isA<McpException>().having(
              (e) => e.code,
              'code',
              McpErrorCodes.securityViolation,
            ),
          ),
          reason: 'Leaf symlink relative resolution "$target" must be rejected',
        );
      }
    });

    test(
      'rejects intermediate symlink directories pointing outside workspace',
      () {
        for (final target in [
          'ext_dir/secret.txt',
          'ext_dir/new_dir/new_file.txt',
          '${intermediateOutsideDirLink.path}/secret.txt',
          '${intermediateOutsideDirLink.path}/new_file.txt',
        ]) {
          expect(
            () => guard.resolvePath(target),
            throwsA(
              isA<McpException>().having(
                (e) => e.code,
                'code',
                McpErrorCodes.securityViolation,
              ),
            ),
            reason: 'Intermediate symlink escape "$target" must be blocked',
          );
        }
      },
    );

    test(
      'rejects traversal, null bytes, external absolute paths, and prefix collisions',
      () {
        final siblingDir = Directory('${workspaceDir.path}_evil')
          ..createSync(recursive: true);
        final siblingFile = File('${siblingDir.path}/steal.txt')
          ..writeAsStringSync('EVIL');

        for (final malicious in [
          '../../etc/passwd',
          'sub/../../outside/secret.txt',
          'audio\x00.wav',
          '/etc/passwd',
          outsideSecretFile.path,
          siblingFile.path,
          '.',
          '',
        ]) {
          expect(
            () => guard.resolveFile(malicious),
            throwsA(
              isA<McpException>().having(
                (e) => e.code,
                'code',
                McpErrorCodes.securityViolation,
              ),
            ),
            reason: 'Malicious path "$malicious" must be rejected',
          );
        }
      },
    );

    test('allows valid workspace relative and contained canonical paths', () {
      final file = guard.resolveFile('exports/test.wav');
      expect(
        file.path,
        '${guard.canonicalRootPath}${Platform.pathSeparator}exports${Platform.pathSeparator}test.wav',
      );
      expect(guard.resolveRelativePath('exports/test.wav'), 'exports/test.wav');
      expect(
        guard.resolveRelativePath('${workspaceDir.path}/exports/test.wav'),
        'exports/test.wav',
      );
      expect(
        guard.resolveDirectory('.', allowRoot: true).path,
        guard.canonicalRootPath,
      );
    });
  });

  group('Real MCP modules enforce WorkspacePathGuard across reads & writes', () {
    late Directory tempRoot;
    late Directory workspaceDir;
    late Directory outsideDir;
    late TunnerHeadlessFacade facade;
    late McpDispatcher dispatcher;
    late int nextId;

    setUp(() async {
      tempRoot = Directory.systemTemp.createTempSync('tunner_mcp_sym_e2e_');
      workspaceDir = Directory('${tempRoot.path}/workspace')
        ..createSync(recursive: true);
      outsideDir = Directory('${tempRoot.path}/outside')
        ..createSync(recursive: true);

      final outsideFile = File('${outsideDir.path}/secret.wav')
        ..writeAsStringSync('OUTSIDE_BYTES');
      final insideFile = File('${workspaceDir.path}/inside.wav')
        ..writeAsStringSync('INSIDE_BYTES');

      Link('${workspaceDir.path}/leaf_out.wav').createSync(outsideFile.path);
      Link('${workspaceDir.path}/leaf_in.wav').createSync(insideFile.path);
      Link('${workspaceDir.path}/ext_dir').createSync(outsideDir.path);

      facade = TunnerHeadlessFacade.create(
        workspaceDirectory: workspaceDir,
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
      await dispatcher.dispatch(
        const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
      );
      nextId = 1;
    });

    tearDown(() {
      facade.dispose();
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    Future<void> expectSecurityViolation(
      String toolName,
      Map<String, dynamic> arguments,
    ) async {
      final resp = await dispatcher.dispatch(
        McpJsonRpcRequest(
          id: nextId++,
          method: 'tools/call',
          params: {'name': toolName, 'arguments': arguments},
        ),
      );
      expect(resp, isNotNull, reason: '$toolName must respond');
      expect(
        resp!.error,
        isNotNull,
        reason: '$toolName with $arguments must return JSON-RPC error',
      );
      expect(
        resp.error!.code,
        McpErrorCodes.securityViolation,
        reason:
            '$toolName with $arguments must return securityViolation (-32002)',
      );
    }

    test(
      'blocks leaf symlinks (outside & inside), intermediate symlinks, traversal, null bytes, and external absolutes across all 15 file-handling MCP modules',
      () async {
        // Create an active score so notation_editor_mcp_module reaches the path guard.
        await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: nextId++,
            method: 'tools/call',
            params: {
              'name': 'tunner_score_create',
              'arguments': {'title': 'Security Test', 'measureCount': 1},
            },
          ),
        );

        final vectors = <String>[
          'leaf_out.wav',
          'leaf_in.wav',
          'ext_dir/secret.wav',
          'ext_dir/new_sub/evil.wav',
          '../../etc/passwd',
          'bad\x00path.wav',
          '${outsideDir.path}/secret.wav',
        ];

        for (final path in vectors) {
          // 1. workspace_fs (read & write)
          await expectSecurityViolation('tunner_fs_read_file', {
            'relativePath': path,
          });
          await expectSecurityViolation('tunner_fs_write_file', {
            'relativePath': path,
            'content': 'overwrite',
          });

          // 2. project_library (read & write)
          await expectSecurityViolation('tunner_project_load', {
            'relativePath': path,
          });
          await expectSecurityViolation('tunner_project_save', {
            'relativePath': path,
            'projectName': 'Evil',
          });

          // 3. notation_editor (write)
          await expectSecurityViolation('tunner_export_musicxml', {
            'outputPath': path,
          });

          // 4. importers_omr (read)
          await expectSecurityViolation('tunner_import_pdf_omr', {
            'filePath': path,
          });

          // 5. synth_drone (write)
          await expectSecurityViolation('tunner_synth_tone_wav', {
            'type': 'sine',
            'frequencyHz': 440.0,
            'outputPath': path,
          });

          // 6. tuner_acoustic (read)
          await expectSecurityViolation('tunner_detect_pitch_wav', {
            'wavFilePath': path,
          });

          // 7. autotune_metronome (read & write)
          await expectSecurityViolation('tunner_vocal_autotune_wav', {
            'inputWavPath': path,
            'outputWavPath': 'safe_out.wav',
          });
          await expectSecurityViolation('tunner_metronome_generate_click_wav', {
            'bpm': 120,
            'bars': 1,
            'outputPath': path,
          });

          // 8. harmony_chords (read & write)
          await expectSecurityViolation('tunner_analyze_chord_from_pcm', {
            'wavPath': path,
          });
          await expectSecurityViolation(
            'tunner_synthesize_ji_reference_chord',
            {'rootFrequencyHz': 261.63, 'outputPath': path},
          );

          // 9. pedagogy_eval (write)
          await expectSecurityViolation('tunner_export_vocal_certificate_pdf', {
            'studentName': 'Audit',
            'outputPath': path,
          });

          // 10. instruments (write)
          await expectSecurityViolation('tunner_synthesize_instrument_note', {
            'instrumentId': 'grand_piano',
            'midiNote': 69,
            'outputWavPath': path,
          });

          // 11. persistence_shell (write dir)
          await expectSecurityViolation('tunner_seed_workspace_assets', {
            'targetDirectory': path,
          });

          // 12. core_audio (write)
          await expectSecurityViolation('tunner_audio_master_capture', {
            'action': 'start',
            'destinationPath': path,
          });

          // 13. dj_mixer (read)
          await expectSecurityViolation('tunner_dj_analyze_track', {
            'file_path': path,
          });

          // 14. modular_rack (read & write)
          await expectSecurityViolation('tunner_rack_restore_topology', {
            'file_path': path,
          });
          await expectSecurityViolation('tunner_rack_export_topology', {
            'output_path': path,
          });

          // 15. vault_recorder (read & write)
          await expectSecurityViolation('tunner_vault_import_file', {
            'file_path': path,
          });
          await expectSecurityViolation('tunner_vault_persist_catalog', {
            'output_path': path,
          });
        }

        // Confirm outside secret file was never overwritten by any write tool.
        expect(
          File('${outsideDir.path}/secret.wav').readAsStringSync(),
          'OUTSIDE_BYTES',
        );
        expect(
          File('${workspaceDir.path}/inside.wav').readAsStringSync(),
          'INSIDE_BYTES',
        );
      },
    );
  });
}
