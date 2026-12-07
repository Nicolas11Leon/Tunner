import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';
import 'package:tunner/core/drag_drop/domain/i_external_os_file_drop_port.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/infrastructure/desktop_external_os_file_drop_adapter.dart';
import 'package:tunner/core/drag_drop/presentation/spring_loaded_tab_target.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/features/audio_synthesizer/domain/pcm_wav_synthesizer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-8.2 (#527) Universal Drag & Drop E2E QA Suite', () {
    testWidgets(
      'Left source -> Spring-Loaded Tab (450ms) -> DropZone -> Router -> Undo/Redo',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_dnd_e2e_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final root = StudioCompositionRoot.create(
          disablePlatformPlugins: true,
          workspaceRootOverride: tempDir,
        );
        addTearDown(root.dispose);

        final themeController = StudioThemeController(
          initialTokens: StudioDesignTokens.studioOledMonochrome,
        );
        addTearDown(themeController.dispose);

        var activeTab = 0;
        String? loadedTrack;
        String? previousTrack = 'Initial Track';

        final audioPayload = StudioDragPayload(
          id: 'e2e_audio_1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Club_Groove_128.mp3',
          extension: 'mp3',
          bpm: 128.0,
          bytes: PcmWavSynthesizer.generateSineToneWav(
            frequency: 440.0,
            durationSeconds: 0.25,
          ),
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StudioDragDropRouter>.value(value: root.dragDropRouter),
              Provider<StudioDragSessionController>.value(
                value: root.dragSessionController,
              ),
              Provider<StudioDropUndoStack>.value(value: root.dropUndoStack),
            ],
            child: MaterialApp(
              home: StudioThemeScope(
                controller: themeController,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return Scaffold(
                      body: Column(
                        children: [
                          Row(
                            children: [
                              SpringLoadedTabTarget(
                                tabIndex: 0,
                                isActive: activeTab == 0,
                                sessionController: root.dragSessionController,
                                onActivateTab: () =>
                                    setState(() => activeTab = 0),
                                child: const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('Tab Inicio'),
                                ),
                              ),
                              SpringLoadedTabTarget(
                                tabIndex: 5,
                                isActive: activeTab == 5,
                                sessionController: root.dragSessionController,
                                onActivateTab: () =>
                                    setState(() => activeTab = 5),
                                child: const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('Tab Consola DJ'),
                                ),
                              ),
                            ],
                          ),
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 220,
                                  child: StudioDraggableCard(
                                    key: const Key('e2e_left_source'),
                                    payload: audioPayload,
                                    sessionController:
                                        root.dragSessionController,
                                    child: const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Text('Club_Groove_128.mp3'),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: activeTab == 5
                                      ? StudioDropZoneOverlay(
                                          key: const Key('e2e_dj_deck_a_zone'),
                                          descriptor:
                                              StudioDropTargetDescriptor(
                                                targetId: 'e2e_dj_deck_a',
                                                zone: StudioDropTargetZone
                                                    .djDeckA,
                                                label: 'Deck A',
                                                acceptedKinds: {
                                                  StudioDragPayloadKind
                                                      .audioFile,
                                                  StudioDragPayloadKind
                                                      .scoreFile,
                                                },
                                                tabIndex: 5,
                                              ),
                                          router: root.dragDropRouter,
                                          sessionController:
                                              root.dragSessionController,
                                          onDrop: (payload, action, modifier) async {
                                            final prev =
                                                loadedTrack ?? previousTrack;
                                            loadedTrack = payload.title;
                                            root.dropUndoStack.record(
                                              StudioDropUndoEntry(
                                                id: 'undo_${payload.id}',
                                                description:
                                                    'Cargado ${payload.title} en Deck A',
                                                targetId: 'e2e_dj_deck_a',
                                                timestamp: DateTime.now(),
                                                onUndo: () async {
                                                  loadedTrack = prev;
                                                },
                                                onRedo: () async {
                                                  loadedTrack = payload.title;
                                                },
                                              ),
                                            );
                                            return StudioDropExecutionResult.ok(
                                              'Cargado en Deck A',
                                              undoLabel: 'Deshacer',
                                            );
                                          },
                                          child: Center(
                                            child: Text(
                                              loadedTrack ?? 'Deck A Vacío',
                                            ),
                                          ),
                                        )
                                      : const Center(
                                          child: Text('Vista Inicio'),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1. Start dragging from left panel
        final sourceCenter = tester.getCenter(find.text('Club_Groove_128.mp3'));
        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();
        await gesture.moveBy(const Offset(16, 0));
        await tester.pump();
        expect(
          root.dragSessionController.state.phase,
          StudioDragSessionPhase.dragging,
        );

        // 2. Hover over DJ tab for 450ms -> Spring-Loaded Tab switches to tab 5
        final djTabCenter = tester.getCenter(find.text('Tab Consola DJ'));
        await gesture.moveTo(djTabCenter);
        await tester.pump(
          const Duration(milliseconds: kSpringLoadedTabHoverMs + 20),
        );
        await tester.pump();
        expect(activeTab, equals(5));
        expect(find.byKey(const Key('e2e_dj_deck_a_zone')), findsOneWidget);

        // 3. Move onto newly revealed Deck A drop zone and release
        final deckCenter = tester.getCenter(
          find.byKey(const Key('e2e_dj_deck_a_zone')),
        );
        await gesture.moveTo(deckCenter);
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        expect(loadedTrack, equals('Club_Groove_128.mp3'));
        expect(root.dropUndoStack.canUndo, isTrue);

        // 4. Undo & Redo
        await root.dropUndoStack.undo();
        expect(loadedTrack, equals('Initial Track'));
        await root.dropUndoStack.redo();
        expect(loadedTrack, equals('Club_Groove_128.mp3'));
      },
    );

    test(
      'External OS File Drop security validation and compatibility routing across all major zones',
      () async {
        final adapter = DesktopExternalOsFileDropAdapter();
        addTearDown(adapter.dispose);
        await adapter.initialize();

        final received = <ExternalOsDropEvent>[];
        final sub = adapter.dropStream.listen(received.add);
        addTearDown(sub.cancel);

        adapter.emitIncomingPaths(const [
          '/home/user/music/song.mp3',
          '/home/user/music/../../etc/passwd',
          '/home/user/scores/nocturne.musicxml',
          '/home/user/presets/baroque_415.tpreset',
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(received.length, equals(1));
        // Path traversal rejected; 3 valid files emitted
        expect(received.single.files.length, equals(3));

        final router = StudioDragDropRouter();
        final zones = <StudioDropTargetZone, StudioDragPayloadKind>{
          StudioDropTargetZone.djDeckA: StudioDragPayloadKind.audioFile,
          StudioDropTargetZone.sheetMusicViewer:
              StudioDragPayloadKind.scoreFile,
          StudioDropTargetZone.tunerReference:
              StudioDragPayloadKind.tuningPreset,
          StudioDropTargetZone.modularRack: StudioDragPayloadKind.rackTool,
          StudioDropTargetZone.mediaVaultTimeline:
              StudioDragPayloadKind.mediaClip,
          StudioDropTargetZone.guidedLessons:
              StudioDragPayloadKind.alexandriaSong,
          StudioDropTargetZone.ensembleStudio:
              StudioDragPayloadKind.alexandriaSong,
        };

        for (final entry in zones.entries) {
          final targetId = 'qa_${entry.key.name}';
          router.registerTarget(
            StudioDropTargetDescriptor(
              targetId: targetId,
              zone: entry.key,
              label: entry.key.name,
              acceptedKinds: {entry.value},
            ),
            (payload, action, modifier) async =>
                StudioDropExecutionResult.ok('Dispatched ${payload.title}'),
          );

          final payload = StudioDragPayload(
            id: 'qa_${entry.value.name}',
            kind: entry.value,
            title: 'QA_${entry.value.name}',
            extension: entry.value == StudioDragPayloadKind.audioFile
                ? 'mp3'
                : null,
          );
          final resolution = router.evaluate(payload, targetId);
          expect(
            resolution.compatibility,
            isNot(StudioDropCompatibility.incompatible),
            reason:
                'Expected ${entry.value} to be compatible with ${entry.key}',
          );
          final res = await router.dispatch(payload, targetId);
          expect(res.success, isTrue);
        }
      },
    );
  });
}
