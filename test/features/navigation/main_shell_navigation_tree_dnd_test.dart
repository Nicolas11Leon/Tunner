import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/domain/studio_file_drag_payload_mapper.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/file_system/presentation/studio_vscode_explorer_widget.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_snapshots.dart';
import 'package:tunner/features/navigation/presentation/widgets/main_shell_inspector.dart';
import 'package:tunner/features/navigation/presentation/widgets/main_shell_navigation_tree.dart';
import 'package:tunner/features/practice_recorder/domain/practice_recording_entity.dart';
import 'package:tunner/features/tuner/domain/tuning_preset_entity.dart';

class _TestPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory directory;

  _TestPathProviderPlatform(this.directory);

  @override
  Future<String?> getApplicationDocumentsPath() async => directory.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-3.1 (#510) — StudioFileDragPayloadMapper', () {
    test(
      'maps all StudioFileType variants to canonical StudioDragPayloadKind',
      () {
        expect(
          StudioFileDragPayloadMapper.kindForFileType(StudioFileType.score),
          StudioDragPayloadKind.scoreFile,
        );
        expect(
          StudioFileDragPayloadMapper.kindForFileType(StudioFileType.audioWav),
          StudioDragPayloadKind.audioFile,
        );
        expect(
          StudioFileDragPayloadMapper.kindForFileType(
            StudioFileType.tuningPreset,
          ),
          StudioDragPayloadKind.tuningPreset,
        );
        expect(
          StudioFileDragPayloadMapper.kindForFileType(StudioFileType.rackTool),
          StudioDragPayloadKind.rackTool,
        );
        expect(
          StudioFileDragPayloadMapper.kindForFileType(
            StudioFileType.djBlueprint,
          ),
          StudioDragPayloadKind.djBlueprint,
        );
        expect(
          StudioFileDragPayloadMapper.kindForFileType(StudioFileType.project),
          StudioDragPayloadKind.projectBundle,
        );
      },
    );

    test(
      'preserves filePath, title, extension, bpm and referenceHz metadata',
      () {
        const scoreNode = StudioFileEntity(
          id: 'file_score_1',
          name: 'Nocturne.musicxml',
          relativePath: '/scores/Nocturne.musicxml',
          modifiedAtMicros: 1000,
          extension: '.musicxml',
          fileType: StudioFileType.score,
          sizeBytes: 2048,
          payload: {'bpm': 92.0, 'referenceHz': 442.0},
        );

        final payload = MainShellNavigationTree.buildFileNodePayload(scoreNode);
        expect(payload.id, 'file_score_1');
        expect(payload.kind, StudioDragPayloadKind.scoreFile);
        expect(payload.title, 'Nocturne.musicxml');
        expect(payload.filePath, '/scores/Nocturne.musicxml');
        expect(payload.resolvedExtension, 'musicxml');
        expect(payload.bpm, 92.0);
        expect(payload.referenceHz, 442.0);
        expect(payload.metadata['nodeId'], 'file_score_1');
        expect(payload.metadata['bpm'], 92.0);
        expect(payload.metadata['referenceHz'], 442.0);
      },
    );
  });

  group('DND-US-3.1 (#510) — Explorer & Navigation Tree Drag & Drop', () {
    testWidgets(
      'dragging a file node onto a folder moves it while single tap selects cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 3600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fsService = StudioWorkspaceFileSystemService(
          repository: MemoryStudioFileSystemRepository(),
        );
        await tester.runAsync(() => fsService.initializeWorkspace());

        final srcFolder = fsService.createFolder(name: 'Borradores');
        final dstFolder = fsService.createFolder(name: 'Master');
        final wavFile = fsService.createFile(
          name: 'take_guitar.wav',
          parentFolderId: srcFolder.id,
          fileType: StudioFileType.audioWav,
          sizeBytes: 4096,
        );

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        var tapCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 3500,
                  child: StudioVsCodeExplorerWidget(
                    service: fsService,
                    onFileTapped: () => tapCount++,
                    fileTileWrapper: (file, child) => StudioDraggableCard(
                      key: ValueKey('draggable_${file.id}'),
                      payload: MainShellNavigationTree.buildFileNodePayload(
                        file,
                      ),
                      sessionController: sessionController,
                      child: child,
                    ),
                    folderTileWrapper: (folder, child) => StudioDropZoneOverlay(
                      key: ValueKey('folder_drop_${folder.id}'),
                      descriptor: StudioDropTargetDescriptor(
                        targetId: 'nav_tree_folder_${folder.id}',
                        zone: StudioDropTargetZone.navigationTreeFolder,
                        label: folder.name,
                        supportsBatch: true,
                      ),
                      router: router,
                      sessionController: sessionController,
                      onDrop: (payload, action, modifier) async {
                        final nodeId =
                            payload.metadata['nodeId']?.toString() ??
                            payload.id;
                        fsService.moveNode(nodeId, folder.id);
                        return const StudioDropExecutionResult.ok('Movido');
                      },
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Single tap still opens/selects the file without triggering drag
        await tester.tap(find.text('take_guitar.wav'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tapCount, 1);
        expect(fsService.selectedNodeId, wavFile.id);

        // 2. Drag file onto destination folder
        final fileCenter = tester.getCenter(find.text('take_guitar.wav'));
        final folderCenter = tester.getCenter(find.text('Master'));

        final gesture = await tester.startGesture(fileCenter);
        await tester.pump();
        await gesture.moveTo(folderCenter);
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        final updatedDst =
            fsService.rootFolder.findNode(dstFolder.id) as StudioFolderEntity;
        expect(updatedDst.children.any((n) => n.id == wavFile.id), isTrue);
      },
    );

    testWidgets(
      'MainShellNavigationTree wraps project assets in StudioDraggableCard and folders in StudioDropZoneOverlay',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_nav_tree_');
        final originalPathProvider = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _TestPathProviderPlatform(tempDir);
        addTearDown(() {
          PathProviderPlatform.instance = originalPathProvider;
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final root = StudioCompositionRoot.create(disablePlatformPlugins: true);
        addTearDown(root.dispose);
        final vm = root.createTunerViewModel(seedDefaults: false);
        addTearDown(vm.dispose);
        final fsService = StudioWorkspaceFileSystemService(
          repository: MemoryStudioFileSystemRepository(),
        );
        addTearDown(fsService.dispose);
        await tester.runAsync(() => fsService.initializeWorkspace());

        final score = SongPackage(
          id: 'score_dnd_1',
          title: 'Preludio en Do',
          composer: 'J.S. Bach',
          genre: MusicGenre.baroque,
          difficulty: SongDifficulty.intermediate,
          defaultBpm: 96,
          score: HierarchicalScore(
            title: 'Preludio en Do',
            baseBpm: 96,
            measures: [],
          ),
          tracks: const [],
        );
        final recording = PracticeRecordingEntity(
          id: 'rec_dnd_1',
          songTitle: 'Toma Acústica 01',
          filePath: '/recordings/toma_01.wav',
          recordedAt: DateTime(2026, 1, 1),
          duration: const Duration(seconds: 24),
          bpm: 110,
        );
        final preset = TuningPresetEntity(
          id: 'preset_dnd_1',
          name: 'Barroco 415 Hz',
          referencePitchHz: 415.0,
          temperamentId: 'equal',
          createdAt: DateTime(2026, 1, 1),
        );

        final droppedLog = <String>[];
        late MainShellContext ctx;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    ctx =
                        MainShellContext(
                            getContext: () => context,
                            isMounted: () => context.mounted,
                            updateState: (fn) => fn(),
                          )
                          ..currentIndex = 0
                          ..fileSystemService = fsService;

                    final fileActions = MainShellFileActions(ctx);
                    final inspector = MainShellInspector(ctx);
                    final navTree = MainShellNavigationTree(
                      ctx,
                      fileActions,
                      inspector,
                      onFolderDrop:
                          (folderId, payload, action, modifier) async {
                            droppedLog.add('$folderId:${payload.id}');
                            return const StudioDropExecutionResult.ok('OK');
                          },
                    );

                    final sections = navTree.buildNavigationSections(
                      viewModel: vm,
                      palette: vm.currentPalette,
                      referencePitch: 440.0,
                      bpm: 120,
                      isRecording: false,
                      navLists: NavigationSectionListsSnapshot(
                        workspaceScores: [score],
                        recordingHistory: [recording],
                        customTuningPresets: [preset],
                      ),
                    );

                    return SizedBox(
                      width: 320,
                      height: 700,
                      child: StudioTreeView(
                        sections: sections,
                        selectedItemId: 'item_home',
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // Verify draggable payloads for score, audioWav, and tuningPreset
        final scoreDraggable = tester.widget<StudioDraggableCard>(
          find.byKey(const ValueKey<String>('draggable_nav_item_score_dnd_1')),
        );
        expect(scoreDraggable.payload.kind, StudioDragPayloadKind.scoreFile);
        expect(scoreDraggable.payload.bpm, 96.0);
        expect(scoreDraggable.payload.resolvedExtension, 'musicxml');

        final recDraggable = tester.widget<StudioDraggableCard>(
          find.byKey(const ValueKey<String>('draggable_nav_item_rec_dnd_1')),
        );
        expect(recDraggable.payload.kind, StudioDragPayloadKind.audioFile);
        expect(recDraggable.payload.filePath, '/recordings/toma_01.wav');
        expect(recDraggable.payload.bpm, 110.0);

        final presetDraggable = tester.widget<StudioDraggableCard>(
          find.byKey(const ValueKey<String>('draggable_nav_item_preset_dnd_1')),
        );
        expect(
          presetDraggable.payload.kind,
          StudioDragPayloadKind.tuningPreset,
        );
        expect(presetDraggable.payload.referenceHz, 415.0);

        // Verify folder drop zones are registered with navigationTreeFolder
        final scoresFolderDrop = tester.widget<StudioDropZoneOverlay>(
          find.byKey(
            const ValueKey<String>('drop_zone_nav_folder_folder_scores'),
          ),
        );
        expect(
          scoresFolderDrop.descriptor.zone,
          StudioDropTargetZone.navigationTreeFolder,
        );

        // Verify single tap on score item still works without regression
        await tester.tap(find.text('Preludio en Do'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(ctx.currentIndex, 4);

        // Verify dragging preset onto folder_scores triggers onFolderDrop
        final presetCenter = tester.getCenter(find.text('Barroco 415 Hz'));
        final scoresHeaderCenter = tester.getCenter(
          find.text('Partituras & Notación (1)'),
        );
        final gesture = await tester.startGesture(presetCenter);
        await tester.pump();
        await gesture.moveTo(scoresHeaderCenter);
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        expect(droppedLog, contains('folder_scores:preset_dnd_1'));
      },
    );
  });
}
