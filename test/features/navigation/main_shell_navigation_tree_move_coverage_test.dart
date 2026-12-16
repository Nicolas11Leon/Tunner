import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_snapshots.dart';
import 'package:tunner/features/navigation/presentation/widgets/main_shell_inspector.dart';
import 'package:tunner/features/navigation/presentation/widgets/main_shell_navigation_tree.dart';

void main() {
  final moveAction = StudioDropAction(
    actionId: 'move',
    label: 'Mover',
    description: 'Mover el recurso a la carpeta destino.',
  );

  Future<
    ({
      StudioWorkspaceFileSystemService service,
      StudioFolderEntity source,
      StudioFolderEntity target,
      MainShellNavigationTree tree,
    })
  >
  createTree() async {
    final service = StudioWorkspaceFileSystemService(
      repository: MemoryStudioFileSystemRepository(),
    );
    await service.initializeWorkspace();
    final source = service.createFolder(name: 'Origen');
    final target = service.createFolder(name: 'Destino');
    final context = MainShellContext(
      getContext: () => throw StateError('No se requiere BuildContext'),
      isMounted: () => false,
      updateState: (callback) => callback(),
    )..fileSystemService = service;
    return (
      service: service,
      source: source,
      target: target,
      tree: MainShellNavigationTree(
        context,
        MainShellFileActions(context),
        MainShellInspector(context),
      ),
    );
  }

  StudioDropZoneOverlay targetFor(
    MainShellNavigationTree tree,
    StudioFolderEntity target,
  ) =>
      tree.wrapExplorerFolderTile(target, const SizedBox())
          as StudioDropZoneOverlay;

  test('default folder drop moves a file and exposes an undo result', () async {
    final fixture = await createTree();
    addTearDown(fixture.service.dispose);
    final file = fixture.service.createFile(
      name: 'take.wav',
      parentFolderId: fixture.source.id,
      fileType: StudioFileType.audioWav,
      sizeBytes: 12,
    );
    final payload = StudioDragPayload(
      id: file.id,
      kind: StudioDragPayloadKind.audioFile,
      title: 'take.wav',
      metadata: {'nodeId': file.id},
    );

    final result = await targetFor(
      fixture.tree,
      fixture.target,
    ).onDrop(payload, moveAction, StudioDropModifier.none);

    expect(
      fixture.service.rootFolder.findNode(fixture.source.id),
      isA<StudioFolderEntity>(),
    );
    expect(
      (fixture.service.rootFolder.findNode(fixture.source.id)
              as StudioFolderEntity)
          .children
          .map((node) => node.id),
      isNot(contains(file.id)),
    );
    expect(
      (fixture.service.rootFolder.findNode(fixture.target.id)
              as StudioFolderEntity)
          .children
          .map((node) => node.id),
      contains(file.id),
    );
    expect(result.success, isTrue);
    expect(result.message, 'Movido "take.wav" a "Destino".');
    expect(result.undoLabel, 'Deshacer movimiento');
    expect(result.canUndo, isTrue);
  });

  test(
    'batch moves existing non-target nodes and ignores absent nodes',
    () async {
      final fixture = await createTree();
      addTearDown(fixture.service.dispose);
      final first = fixture.service.createFile(
        name: 'uno.wav',
        parentFolderId: fixture.source.id,
        fileType: StudioFileType.audioWav,
        sizeBytes: 1,
      );
      final second = fixture.service.createFile(
        name: 'dos.wav',
        parentFolderId: fixture.source.id,
        fileType: StudioFileType.audioWav,
        sizeBytes: 1,
      );
      final payload = StudioDragPayload.batch(
        id: 'selection',
        title: 'Selección',
        items: [
          StudioDragPayload(
            id: first.id,
            kind: StudioDragPayloadKind.audioFile,
            title: first.name,
            metadata: {'nodeId': first.id},
          ),
          StudioDragPayload(
            id: second.id,
            kind: StudioDragPayloadKind.audioFile,
            title: second.name,
            metadata: {'nodeId': second.id},
          ),
          StudioDragPayload(
            id: 'missing',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Missing',
          ),
          StudioDragPayload(
            id: fixture.target.id,
            kind: StudioDragPayloadKind.audioFile,
            title: 'Destino',
          ),
        ],
      );

      final result = await targetFor(
        fixture.tree,
        fixture.target,
      ).onDrop(payload, moveAction, StudioDropModifier.shiftAppend);

      final target =
          fixture.service.rootFolder.findNode(fixture.target.id)
              as StudioFolderEntity;
      expect(
        target.children.map((node) => node.id),
        containsAll([first.id, second.id]),
      );
      expect(result.success, isTrue);
      expect(result.message, 'Movidos 2 elementos a "Destino".');
      expect(result.canUndo, isTrue);
    },
  );

  testWidgets('navigation tree selections dispatch canonical tab indexes', (
    tester,
  ) async {
    final root = StudioCompositionRoot.create(disablePlatformPlugins: true);
    addTearDown(root.dispose);
    final viewModel = root.createTunerViewModel(seedDefaults: false);
    addTearDown(viewModel.dispose);
    final context = MainShellContext(
      getContext: () => throw StateError('Navigation does not read context'),
      isMounted: () => false,
      updateState: (callback) => callback(),
    )..currentIndex = 0;
    final tree = MainShellNavigationTree(
      context,
      MainShellFileActions(context),
      MainShellInspector(context),
    );
    final sections = tree.buildNavigationSections(
      viewModel: viewModel,
      palette: viewModel.currentPalette,
      referencePitch: 442.8,
      bpm: 121,
      isRecording: false,
      navLists: NavigationSectionListsSnapshot(
        workspaceScores: const [],
        recordingHistory: const [],
        customTuningPresets: const [],
      ),
    );
    final items = sections
        .expand((section) => section.folders)
        .expand((folder) => folder.items);
    final byId = {for (final item in items) item.id: item};

    for (final entry in const {
      'item_tuner': 1,
      'item_home': 0,
      'item_learning': 2,
      'item_rack': 3,
      'item_dj': 5,
    }.entries) {
      byId[entry.key]!.onSelect();
      expect(context.currentIndex, entry.value, reason: entry.key);
    }
  });

  test(
    'drop with no movable filesystem node reports an organized no-op',
    () async {
      final fixture = await createTree();
      addTearDown(fixture.service.dispose);
      final payload = StudioDragPayload(
        id: 'unknown',
        kind: StudioDragPayloadKind.rackTool,
        title: 'Herramienta',
      );

      final result = await targetFor(
        fixture.tree,
        fixture.target,
      ).onDrop(payload, moveAction, StudioDropModifier.none);

      expect(result.success, isTrue);
      expect(result.message, 'Organizado "Herramienta" en "Destino".');
      expect(result.undoLabel, isNull);
      expect(result.canUndo, isFalse);
    },
  );
}
