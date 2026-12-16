import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/headless_composition_root.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/project_format/data/local_project_storage_repository.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';

void main() {
  group('AUD-089: Symlink rejection (followLinks: false) & Headless scope', () {
    late Directory projectRoot;
    late Directory outsideRoot;

    const sampleProject = TunnerProjectPackage(
      projectId: 'aud_089_proj',
      projectName: 'Proyecto AUD-089',
      tools: [],
      createdAtMicros: 1000,
      updatedAtMicros: 2000,
    );

    const sampleTool = TunnerToolPreset(
      moduleTypeCode: 'strobeTuner',
      customTitle: 'Preset AUD-089',
      savedAtMicros: 3000,
    );

    setUp(() async {
      projectRoot = await Directory.systemTemp.createTemp('tunner_aud089_in_');
      outsideRoot = await Directory.systemTemp.createTemp('tunner_aud089_out_');
    });

    tearDown(() async {
      if (await projectRoot.exists()) {
        await projectRoot.delete(recursive: true);
      }
      if (await outsideRoot.exists()) {
        await outsideRoot.delete(recursive: true);
      }
    });

    test(
      'rejects real symlinks pointing outside project root on loadProject, loadToolPreset, saveProject, and saveToolPreset',
      () async {
        final scopedRepo = LocalProjectStorageRepository(
          baseDirectoryPath: projectRoot.path,
        );

        final outsideProject = File('${outsideRoot.path}/secret.tunner');
        await outsideProject.writeAsBytes(
          scopedRepo.encodeProjectToBytes(sampleProject),
        );
        final outsideTool = File('${outsideRoot.path}/secret.tnt');
        await outsideTool.writeAsBytes(
          scopedRepo.encodeToolPresetToBytes(sampleTool),
        );

        final projectSymlink = Link('${projectRoot.path}/escape_proj.tunner');
        await projectSymlink.create(outsideProject.path);

        final toolSymlink = Link('${projectRoot.path}/escape_tool.tnt');
        await toolSymlink.create(outsideTool.path);

        // Symlinked directory pointing outside projectRoot
        final dirSymlink = Link('${projectRoot.path}/linked_dir');
        await dirSymlink.create(outsideRoot.path);

        await expectLater(
          () => scopedRepo.loadProject('escape_proj.tunner'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.loadToolPreset('escape_tool.tnt'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.saveProject('escape_proj.tunner', sampleProject),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.saveToolPreset('escape_tool.tnt', sampleTool),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.loadProject('linked_dir/secret.tunner'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.loadToolPreset('linked_dir/secret.tnt'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => scopedRepo.saveProject(
            'linked_dir/new_escape.tunner',
            sampleProject,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(
          File('${outsideRoot.path}/new_escape.tunner').existsSync(),
          isFalse,
        );
      },
    );

    test(
      'unscoped LocalProjectStorageRepository still rejects symlinks via followLinks: false on loadProject and loadToolPreset',
      () async {
        final unscopedRepo = LocalProjectStorageRepository();

        final outsideProject = File('${outsideRoot.path}/target.tunner');
        await outsideProject.writeAsBytes(
          unscopedRepo.encodeProjectToBytes(sampleProject),
        );
        final outsideTool = File('${outsideRoot.path}/target.tnt');
        await outsideTool.writeAsBytes(
          unscopedRepo.encodeToolPresetToBytes(sampleTool),
        );

        final projectSymlink = Link('${projectRoot.path}/direct_link.tunner');
        await projectSymlink.create(outsideProject.path);

        final toolSymlink = Link('${projectRoot.path}/direct_link.tnt');
        await toolSymlink.create(outsideTool.path);

        await expectLater(
          () => unscopedRepo.loadProject(projectSymlink.path),
          throwsA(
            isA<FileSystemException>().having(
              (e) => e.message,
              'message',
              contains('enlace simbolico'),
            ),
          ),
        );
        await expectLater(
          () => unscopedRepo.loadToolPreset(toolSymlink.path),
          throwsA(
            isA<FileSystemException>().having(
              (e) => e.message,
              'message',
              contains('enlace simbolico'),
            ),
          ),
        );
      },
    );

    test(
      'HeadlessCompositionRoot scopes projectStorageRepository to workspaceDirectory and rejects external symlinks and traversal',
      () async {
        final root = HeadlessCompositionRoot(
          workspaceDirectory: projectRoot,
          logger: const NoOpStudioLogger(),
        );
        addTearDown(root.dispose);

        expect(
          root.projectStorageRepository.baseDirectoryPath,
          equals(projectRoot.path),
        );

        // Saving and loading inside workspaceDirectory succeeds
        await root.projectStorageRepository.saveProject(
          'valid_session.tunner',
          sampleProject,
        );
        final loaded = await root.projectStorageRepository.loadProject(
          'valid_session.tunner',
        );
        expect(loaded.projectId, equals(sampleProject.projectId));

        // Path traversal outside workspaceDirectory is rejected
        await expectLater(
          () => root.projectStorageRepository.saveProject(
            '../outside_escape.tunner',
            sampleProject,
          ),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          () => root.projectStorageRepository.loadProject(
            '${outsideRoot.path}/external.tunner',
          ),
          throwsA(isA<FileSystemException>()),
        );

        // Symlink inside workspaceDirectory pointing outside is rejected
        final outsideFile = File('${outsideRoot.path}/outside_secret.tunner');
        await outsideFile.writeAsBytes(
          root.projectStorageRepository.encodeProjectToBytes(sampleProject),
        );
        final symlinkInside = Link('${projectRoot.path}/symlink_escape.tunner');
        await symlinkInside.create(outsideFile.path);

        await expectLater(
          () => root.projectStorageRepository.loadProject(
            'symlink_escape.tunner',
          ),
          throwsA(isA<FileSystemException>()),
        );
      },
    );

    test(
      'HeadlessCompositionRoot rejects empty workspaceDirectory path',
      () {
        expect(
          () => HeadlessCompositionRoot(
            workspaceDirectory: Directory('   '),
            logger: const NoOpStudioLogger(),
          ),
          throwsA(isA<ArgumentError>()),
        );
      },
    );
  });
}
