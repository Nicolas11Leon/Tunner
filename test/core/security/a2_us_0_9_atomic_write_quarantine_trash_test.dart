import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/data/atomic_file_writer.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';
import 'package:tunner/features/persistence/data/atomic_json_file_persistence_service.dart';
import 'package:tunner/features/persistence/data/json_local_persistence_service.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';

String _resolveDartExecutable() {
  final resolved = Platform.resolvedExecutable;
  final sep = Platform.pathSeparator;
  final exeName = resolved.split(sep).last.toLowerCase();
  if (exeName == 'dart' || exeName == 'dart.exe') {
    return resolved;
  }

  final dartBinaryName = Platform.isWindows ? 'dart.exe' : 'dart';
  var dir = File(resolved).parent;
  for (var i = 0; i < 6; i++) {
    final cacheSdkDart = File(
      '${dir.path}${sep}cache${sep}dart-sdk${sep}bin$sep$dartBinaryName',
    );
    if (cacheSdkDart.existsSync()) {
      return cacheSdkDart.path;
    }
    final binSdkDart = File(
      '${dir.path}${sep}dart-sdk${sep}bin$sep$dartBinaryName',
    );
    if (binSdkDart.existsSync()) {
      return binSdkDart.path;
    }
    final binDart = File('${dir.path}${sep}bin$sep$dartBinaryName');
    if (binDart.existsSync()) {
      return binDart.path;
    }
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final candidate = File(
      '$flutterRoot${sep}bin${sep}cache${sep}dart-sdk${sep}bin$sep$dartBinaryName',
    );
    if (candidate.existsSync()) {
      return candidate.path;
    }
  }

  return dartBinaryName;
}

void main() {
  group('A2-US-0.9 (SEC-04): AtomicFileWriter & crash safety', () {
    test(
      'Prueba 1: SIGKILL mid-write preserves V1 intact; subsequent V2 creates .bak with V1 and leaves no .tmp orphans',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec04_kill_',
        );
        try {
          final sep = Platform.pathSeparator;
          final targetPath = '${tempDir.path}${sep}project.tunner';
          final targetFile = File(targetPath);
          const v1Payload = '{"version":1,"title":"Obra Maestra V1"}';
          const v2Payload = '{"version":2,"title":"Obra Maestra V2"}';

          await targetFile.writeAsString(v1Payload, flush: true);

          final dartExe = _resolveDartExecutable();
          final helperPath =
              'test${sep}core${sep}security${sep}atomic_write_kill_helper.dart';
          expect(File(helperPath).existsSync(), isTrue);

          final process = await Process.start(dartExe, [
            '--packages=.dart_tool${sep}package_config.json',
            helperPath,
            targetPath,
            '{"partial_v2_before_kill":',
          ]);

          final readyCompleter = Completer<String>();
          final stderrBuffer = StringBuffer();

          final stdoutSub = process.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen((line) {
                if (line.startsWith('READY:') && !readyCompleter.isCompleted) {
                  readyCompleter.complete(line.substring('READY:'.length));
                }
              });
          final stderrSub = process.stderr
              .transform(utf8.decoder)
              .listen(stderrBuffer.write);

          final crashedTempPath = await readyCompleter.future.timeout(
            const Duration(seconds: 30),
            onTimeout: () {
              process.kill(ProcessSignal.sigkill);
              throw TimeoutException(
                'Subprocess did not reach READY state. stderr: $stderrBuffer',
              );
            },
          );

          final killed = process.kill(ProcessSignal.sigkill);
          expect(killed, isTrue);

          final exitCode = await process.exitCode.timeout(
            const Duration(seconds: 10),
          );
          await stdoutSub.cancel();
          await stderrSub.cancel();

          expect(exitCode, isNot(0));
          expect(await targetFile.exists(), isTrue);
          expect(await targetFile.readAsString(), equals(v1Payload));

          final crashedTempFile = File(crashedTempPath);
          expect(await crashedTempFile.exists(), isTrue);
          expect(crashedTempPath, contains('.tmp.'));

          final backupBeforeV2 = File('$targetPath.bak');
          expect(await backupBeforeV2.exists(), isFalse);

          // Remove crash-leftover temp file from dead PID before verifying V2 leaves zero .tmp orphans.
          await crashedTempFile.delete();

          const writer = AtomicFileWriter();
          await writer.writeStringAtomically(targetPath, v2Payload);

          expect(await targetFile.readAsString(), equals(v2Payload));
          expect(await backupBeforeV2.exists(), isTrue);
          expect(await backupBeforeV2.readAsString(), equals(v1Payload));

          final remainingTmpFiles = tempDir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.contains('.tmp'))
              .toList();
          expect(remainingTmpFiles, isEmpty);
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 1)),
    );

    test(
      'AtomicFileWriter creates missing parent directory and respects keepBackup flag',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec04_opts_',
        );
        try {
          const writer = AtomicFileWriter();
          final nestedPath =
              '${tempDir.path}${Platform.pathSeparator}nested${Platform.pathSeparator}data.bin';

          await writer.writeBytesAtomically(
            nestedPath,
            Uint8List.fromList([1, 2, 3]),
            keepBackup: false,
          );
          expect(await File(nestedPath).readAsBytes(), equals([1, 2, 3]));
          expect(await File('$nestedPath.bak').exists(), isFalse);

          await writer.writeBytesAtomically(
            nestedPath,
            Uint8List.fromList([4, 5, 6]),
            keepBackup: false,
          );
          expect(await File(nestedPath).readAsBytes(), equals([4, 5, 6]));
          expect(await File('$nestedPath.bak').exists(), isFalse);
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });

  group('A2-US-0.9 (SEC-08): Corrupt settings quarantine & tolerant parsing', () {
    test(
      'Prueba 2a: Broken JSON syntax is quarantined to <name>.corrupt-<ts> and returns clean defaults with current schemaVersion',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec08_quarantine_',
        );
        try {
          const fileName = 'tunner_settings.json';
          final settingsFile = File(
            '${tempDir.path}${Platform.pathSeparator}$fileName',
          );
          const brokenPayload = '{corrupt';
          await settingsFile.writeAsString(brokenPayload, flush: true);

          final service = AtomicJsonFilePersistenceService(
            directory: tempDir,
            fileName: fileName,
          );

          final loaded = await service.loadSettings();
          expect(
            loaded.schemaVersion,
            equals(AppUserSettingsEntity.currentSchemaVersion),
          );
          expect(loaded.referencePitch, equals(440.0));
          expect(loaded.bpm, equals(68));

          expect(await settingsFile.exists(), isFalse);

          final quarantined = tempDir
              .listSync()
              .whereType<File>()
              .where(
                (f) => f.path
                    .split(Platform.pathSeparator)
                    .last
                    .startsWith('$fileName.corrupt-'),
              )
              .toList();
          expect(quarantined, hasLength(1));
          expect(
            await quarantined.single.readAsString(),
            equals(brokenPayload),
          );
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );

    test(
      'Prueba 2a-bis: JsonLocalPersistenceService quarantines non-object JSON without losing evidence',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec08_json_local_',
        );
        try {
          const fileName = 'settings_local.json';
          final settingsFile = File(
            '${tempDir.path}${Platform.pathSeparator}$fileName',
          );
          const invalidRoot = '[1, 2, 3]';
          await settingsFile.writeAsString(invalidRoot, flush: true);

          final service = JsonLocalPersistenceService(
            documentsPathProvider: () async => tempDir.path,
            fileName: fileName,
          );

          final loaded = await service.loadSettings();
          expect(
            loaded.schemaVersion,
            equals(AppUserSettingsEntity.currentSchemaVersion),
          );
          expect(await settingsFile.exists(), isFalse);

          final quarantined = tempDir
              .listSync()
              .whereType<File>()
              .where(
                (f) => f.path
                    .split(Platform.pathSeparator)
                    .last
                    .startsWith('$fileName.corrupt-'),
              )
              .toList();
          expect(quarantined, hasLength(1));
          expect(await quarantined.single.readAsString(), equals(invalidRoot));
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );

    test(
      'Prueba 2b: Tolerant scalar parsing preserves valid fields while restoring only invalid or out-of-range fields and schemaVersion',
      () async {
        final warnings = <String>[];
        final rawMap = <String, dynamic>{
          'schemaVersion': 'not_an_int',
          'referencePitch': 'no_es_numero',
          'referencePitchHz': 'no_es_numero',
          'bpm': 132,
          'selectedTemperamentId': 'just_intonation',
          'temperamentRootKey': 99,
          'isSmartWaitEnabled': 'yes',
          'targetRenderFps': -10,
          'centsPrecision': 99.0,
          'activeScoreId': 42,
        };

        final fromMap = AppUserSettingsEntity.fromMap(
          rawMap,
          onCorruptEntry: warnings.add,
        );

        expect(fromMap.bpm, equals(132));
        expect(fromMap.selectedTemperamentId, equals('just_intonation'));
        expect(fromMap.referencePitch, equals(440.0));
        expect(
          fromMap.schemaVersion,
          equals(AppUserSettingsEntity.currentSchemaVersion),
        );
        expect(fromMap.temperamentRootKey, equals(0));
        expect(fromMap.isSmartWaitEnabled, isFalse);
        expect(fromMap.targetRenderFps, equals(60));
        expect(fromMap.centsPrecision, equals(0.1));
        expect(fromMap.activeScoreId, isNull);
        expect(warnings.length, greaterThanOrEqualTo(7));

        final jsonSource = jsonEncode({
          'referencePitch': -50.0,
          'bpm': 132,
          'selectedTemperamentId': 'just_intonation',
        });
        final fromJson = AppUserSettingsEntity.fromJson(jsonSource);
        expect(fromJson.referencePitch, equals(440.0));
        expect(fromJson.bpm, equals(132));
        expect(fromJson.selectedTemperamentId, equals('just_intonation'));
        expect(fromJson.schemaVersion, equals(1));

        final serialized =
            jsonDecode(fromJson.toJson()) as Map<String, dynamic>;
        expect(serialized['schemaVersion'], equals(1));
        expect(serialized['bpm'], equals(132));
        expect(serialized['selectedTemperamentId'], equals('just_intonation'));

        // Persistence service loads partially corrupt JSON without quarantining it
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec08_partial_',
        );
        try {
          final settingsFile = File(
            '${tempDir.path}${Platform.pathSeparator}tunner_settings.json',
          );
          await settingsFile.writeAsString(jsonSource, flush: true);

          final service = AtomicJsonFilePersistenceService(directory: tempDir);
          final loaded = await service.loadSettings();
          expect(loaded.bpm, equals(132));
          expect(loaded.selectedTemperamentId, equals('just_intonation'));
          expect(loaded.referencePitch, equals(440.0));
          expect(await settingsFile.exists(), isTrue);
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });

  group('A2-US-0.9 (SEC-10): movePath anti-overwrite & .trash soft-delete', () {
    test(
      'Prueba 3a: movePath throws FileSystemException without overwriting existing destination',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec10_move_',
        );
        try {
          final repo = LocalDiskStudioFileSystemRepository(
            customRootPath: tempDir.path,
          );

          final sourceBytes = Uint8List.fromList([1, 2, 3, 4]);
          final destBytes = Uint8List.fromList([9, 8, 7, 6]);
          await repo.saveFile(relativePath: '/source.wav', bytes: sourceBytes);
          await repo.saveFile(relativePath: '/existing.wav', bytes: destBytes);

          await expectLater(
            () => repo.movePath(
              oldRelativePath: '/source.wav',
              newRelativePath: '/existing.wav',
            ),
            throwsA(isA<FileSystemException>()),
          );

          expect(await repo.readFile('/existing.wav'), equals(destBytes));
          expect(await repo.readFile('/source.wav'), equals(sourceBytes));

          // Also verify MemoryStudioFileSystemRepository shares the anti-overwrite contract
          final memRepo = MemoryStudioFileSystemRepository();
          await memRepo.saveFile(relativePath: '/a.wav', bytes: sourceBytes);
          await memRepo.saveFile(relativePath: '/b.wav', bytes: destBytes);
          await expectLater(
            () => memRepo.movePath(
              oldRelativePath: '/a.wav',
              newRelativePath: '/b.wav',
            ),
            throwsA(isA<FileSystemException>()),
          );
          expect(await memRepo.readFile('/b.wav'), equals(destBytes));
          expect(await memRepo.readFile('/a.wav'), equals(sourceBytes));
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );

    test(
      'Prueba 3b: deletePath and deleteNode move files and folders to .trash/<ts>_<name> and hide .trash from explorer',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_sec10_trash_',
        );
        try {
          final repo = LocalDiskStudioFileSystemRepository(
            customRootPath: tempDir.path,
          );
          final service = StudioWorkspaceFileSystemService.isolated(
            fileSystemRepository: repo,
          );
          await service.initializeWorkspace();

          final scoreBytes = Uint8List.fromList(
            utf8.encode('<score-partwise/>'),
          );
          await repo.saveFile(
            relativePath: '/Partituras & Notación/mi_obra.musicxml',
            bytes: scoreBytes,
          );
          await service.refreshFromDisk();

          final fileNode = service.rootFolder.findNode(
            'file_${'/Partituras & Notación/mi_obra.musicxml'.hashCode.abs()}',
          );
          expect(fileNode, isNotNull);

          service.deleteNode(fileNode!.id);
          // Allow async repository call from deleteNode to flush
          await Future<void>.delayed(const Duration(milliseconds: 100));

          await expectLater(
            () => repo.readFile('/Partituras & Notación/mi_obra.musicxml'),
            throwsA(isA<FileSystemException>()),
          );

          final trashDir = Directory(
            '${tempDir.path}${Platform.pathSeparator}.trash',
          );
          expect(await trashDir.exists(), isTrue);

          final trashedFiles = trashDir
              .listSync()
              .whereType<File>()
              .where(
                (f) => RegExp(
                  r'^\d+_mi_partitura|^\d+_mi_obra\.musicxml$',
                ).hasMatch(f.path.split(Platform.pathSeparator).last),
              )
              .toList();
          expect(trashedFiles, hasLength(1));
          expect(await trashedFiles.single.readAsBytes(), equals(scoreBytes));

          // Delete a folder with nested content
          final folderPayload = Uint8List.fromList([42, 43, 44]);
          await repo.saveFile(
            relativePath: '/Sesiones_Demo/Sub/take.wav',
            bytes: folderPayload,
          );
          await repo.deletePath('/Sesiones_Demo');

          final trashedDirs = trashDir
              .listSync()
              .whereType<Directory>()
              .where(
                (d) => RegExp(
                  r'^\d+_Sesiones_Demo$',
                ).hasMatch(d.path.split(Platform.pathSeparator).last),
              )
              .toList();
          expect(trashedDirs, hasLength(1));
          final preservedNested = File(
            '${trashedDirs.single.path}${Platform.pathSeparator}Sub${Platform.pathSeparator}take.wav',
          );
          expect(await preservedNested.exists(), isTrue);
          expect(await preservedNested.readAsBytes(), equals(folderPayload));

          // Explorer listing must exclude .trash
          final scannedRoot = await repo.loadRootWorkspace();
          expect(
            scannedRoot.children.any((node) => node.name == '.trash'),
            isFalse,
          );
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });
}
