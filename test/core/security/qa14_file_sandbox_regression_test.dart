import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/packaging/domain/tunner_package_exceptions.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';

void main() {
  group('QA-14 workspace and project file sandbox', () {
    late Directory tempRoot;
    late Directory workspace;
    late Directory outside;
    late LocalDiskStudioFileSystemRepository repository;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('tunner_qa14_');
      workspace = Directory('${tempRoot.path}/workspace')
        ..createSync(recursive: true);
      outside = Directory('${tempRoot.path}/outside')
        ..createSync(recursive: true);
      repository = LocalDiskStudioFileSystemRepository(
        customRootPath: workspace.path,
      );
    });

    tearDown(() async {
      if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
    });

    test(
      'rejects traversal, absolute paths, and sibling-prefix escapes',
      () async {
        final sibling = Directory('${workspace.path}_escape')
          ..createSync(recursive: true);
        final outsideFile = File('${outside.path}/secret.txt')
          ..writeAsStringSync('secret');

        for (final path in [
          '../outside/secret.txt',
          '../../etc/passwd',
          'nested/../../secret',
          'bad\u0000name',
        ]) {
          await expectLater(
            repository.readFile(path),
            throwsA(isA<ArgumentError>()),
            reason: 'must reject $path before reading outside the workspace',
          );
          await expectLater(
            repository.saveFile(
              relativePath: path,
              bytes: Uint8List.fromList([1]),
            ),
            throwsA(isA<ArgumentError>()),
            reason: 'must reject $path before writing outside the workspace',
          );
        }

        // External absolute inputs may be treated as workspace-relative by
        // the repository, but must never reach the external target.
        await expectLater(
          repository.readFile(outsideFile.path),
          throwsA(isA<FileSystemException>()),
        );
        await repository.saveFile(
          relativePath: sibling.path,
          bytes: Uint8List.fromList([1]),
        );
        expect(await outsideFile.readAsString(), 'secret');
        expect(await File('${sibling.path}/new.txt').exists(), isFalse);
      },
    );

    test(
      'rejects an existing symlink ancestor that escapes the workspace',
      () async {
        final externalFile = File('${outside.path}/secret.txt')
          ..writeAsStringSync('secret');
        final link = Link('${workspace.path}/external');
        try {
          link.createSync(outside.path);
        } on FileSystemException catch (error) {
          markTestSkipped('Symlink creation is unavailable: $error');
        }

        await expectLater(
          repository.readFile('external/secret.txt'),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          repository.saveFile(
            relativePath: 'external/new.txt',
            bytes: Uint8List.fromList([1]),
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(await externalFile.readAsString(), 'secret');
        expect(await File('${outside.path}/new.txt').exists(), isFalse);
        expect(link.existsSync(), isTrue);
      },
    );

    test('allows canonical paths inside the workspace', () async {
      await repository.saveFile(
        relativePath: 'exports/result.wav',
        bytes: Uint8List.fromList([4, 4, 0]),
      );
      expect(
        await repository.readFile('exports/result.wav'),
        Uint8List.fromList([4, 4, 0]),
      );
    });

    test('rejects ZIP-Slip entries with POSIX, Windows, and drive paths', () {
      final codec = const TunnerPackageCodecService();
      for (final entryName in [
        '../../outside.txt',
        r'..\..\outside.txt',
        r'C:\outside.txt',
        '/outside.txt',
        'audio\u0000.wav',
      ]) {
        final archive = Archive();
        final manifest = TunnerProjectManifestEntity(
          id: 'qa14',
          title: 'QA-14 fixture',
          createdAt: DateTime.utc(2026),
          modifiedAt: DateTime.utc(2026),
        );
        final manifestBytes = utf8.encode(manifest.serializeJson());
        archive.addFile(
          ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
        );
        archive.addFile(ArchiveFile(entryName, 1, [1]));
        final bytes = Uint8List.fromList(ZipEncoder().encode(archive));

        expect(
          () => codec.decodePackage(bytes, verifyHashes: false),
          throwsA(
            isA<TunnerPackageCorruptedException>().having(
              (error) => error.actualHash,
              'rejection marker',
              'ZIP_SLIP_ATTEMPT',
            ),
          ),
          reason: 'must reject archive entry $entryName',
        );
      }
    });
  });
}
