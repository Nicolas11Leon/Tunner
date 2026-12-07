import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_workspace_modal.dart';

void main() {
  group('DND-US-6.4 MediaVault Unified Bidirectional DnD Tests (#523)', () {
    testWidgets(
      'assets can be dragged out as StudioDragPayload(mediaClip) via StudioDraggableCard handle',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
        );
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        StudioDragPayload? receivedPayload;

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StudioDragDropRouter>.value(value: router),
              Provider<StudioDragSessionController>.value(value: session),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    SizedBox(
                      height: 64,
                      child: StudioDropZoneOverlay(
                        descriptor: StudioDropTargetDescriptor(
                          targetId: 'external_dj_deck_a',
                          zone: StudioDropTargetZone.djDeckA,
                          label: 'External Deck A',
                          acceptedKinds: const <StudioDragPayloadKind>{
                            StudioDragPayloadKind.mediaClip,
                            StudioDragPayloadKind.audioFile,
                          },
                        ),
                        onDrop: (payload, action, modifier) async {
                          receivedPayload = payload;
                          return const StudioDropExecutionResult.ok('Loaded');
                        },
                        child: const Center(child: Text('External Deck A')),
                      ),
                    ),
                    Expanded(child: MediaVaultWorkspaceModal(viewModel: vm)),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dragHandle = find.byKey(
          const Key('vault_asset_studio_drag_seed_house_groove'),
        );
        final externalTarget = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_external_dj_deck_a'),
        );

        await tester.drag(
          dragHandle,
          tester.getCenter(externalTarget) - tester.getCenter(dragHandle),
        );
        await tester.pumpAndSettle();

        expect(receivedPayload, isNotNull);
        expect(receivedPayload!.kind, StudioDragPayloadKind.mediaClip);
        expect(receivedPayload!.id, 'seed_house_groove');
      },
    );

    testWidgets(
      'timeline lanes accept StudioDragPayload(audioFile) and multiItemBatch while preserving MediaAssetEntity DnD',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
        );
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        final singleAudio = StudioDragPayload(
          id: 'ext_kick_loop',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Kick_Loop_124.wav',
          extension: 'wav',
          bpm: 124.0,
        );

        final batchPayload = StudioDragPayload.batch(
          id: 'ext_batch_stems',
          title: '2 Stems',
          items: <StudioDragPayload>[
            StudioDragPayload(
              id: 'ext_stem_bass',
              kind: StudioDragPayloadKind.audioFile,
              title: 'Bass_Stem.wav',
              extension: 'wav',
              bpm: 124.0,
            ),
            StudioDragPayload(
              id: 'ext_stem_synth',
              kind: StudioDragPayloadKind.mediaClip,
              title: 'Synth_Pad.wav',
              extension: 'wav',
              bpm: 124.0,
            ),
          ],
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StudioDragDropRouter>.value(value: router),
              Provider<StudioDragSessionController>.value(value: session),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    SizedBox(
                      height: 54,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          StudioDraggableCard(
                            key: const Key('ext_single_audio_src'),
                            payload: singleAudio,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text('Single Audio'),
                            ),
                          ),
                          const SizedBox(width: 24),
                          StudioDraggableCard(
                            key: const Key('ext_batch_audio_src'),
                            payload: batchPayload,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text('Batch Stems'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: MediaVaultWorkspaceModal(viewModel: vm)),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final deckALane = find.byKey(
          const Key('timeline_drop_lane_track_deck_a'),
        );

        // 1. Drop single StudioDragPayload(audioFile)
        final singleSrc = find.byKey(const Key('ext_single_audio_src'));
        await tester.drag(
          singleSrc,
          tester.getCenter(deckALane) - tester.getCenter(singleSrc),
        );
        await tester.pumpAndSettle();

        expect(vm.timeline.tracks.first.clips.length, 1);
        expect(vm.timeline.tracks.first.clips.first.assetId, 'ext_kick_loop');

        // 2. Drop multiItemBatch StudioDragPayload
        final batchSrc = find.byKey(const Key('ext_batch_audio_src'));
        await tester.drag(
          batchSrc,
          tester.getCenter(deckALane) - tester.getCenter(batchSrc),
        );
        await tester.pumpAndSettle();

        expect(vm.timeline.tracks.first.clips.length, 3);
        expect(
          vm.timeline.tracks.first.clips.map((c) => c.assetId),
          containsAll(<String>[
            'ext_kick_loop',
            'ext_stem_bass',
            'ext_stem_synth',
          ]),
        );

        // 3. Legacy MediaAssetEntity drag still works
        final legacyCard = find.byKey(
          const Key('vault_asset_card_seed_house_groove'),
        );
        await tester.drag(
          legacyCard,
          tester.getCenter(deckALane) - tester.getCenter(legacyCard),
        );
        await tester.pumpAndSettle();

        expect(vm.timeline.tracks.first.clips.length, 4);
      },
    );
  });
}
