import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/song_library/domain/alexandria_library_catalog.dart';
import 'package:tunner/features/song_library/presentation/alexandria_song_catalog_list.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-3.3 (#512) — Alexandria Song Library & Batch Multi-Select', () {
    testWidgets(
      'single song drag emits alexandriaSong and multi-select drag emits multiItemBatch',
      (tester) async {
        final presets = AlexandriaLibraryCatalog.presets.take(3).toList();
        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final droppedPayloads = <StudioDragPayload>[];

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(
                body: Row(
                  children: [
                    SizedBox(
                      width: 380,
                      height: 500,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: AlexandriaSongCatalogList(presets: presets),
                      ),
                    ),
                    Expanded(
                      child: StudioDropZoneOverlay(
                        key: const Key('batch_drop_target'),
                        descriptor: StudioDropTargetDescriptor(
                          targetId: 'song_batch_drop_target',
                          zone: StudioDropTargetZone.navigationTreeFolder,
                          label: 'Carpeta de Repertorio',
                          supportsBatch: true,
                        ),
                        router: router,
                        sessionController: sessionController,
                        onDrop: (payload, action, modifier) async {
                          droppedPayloads.add(payload);
                          return const StudioDropExecutionResult.ok('OK');
                        },
                        child: const SizedBox(
                          height: 400,
                          child: Center(child: Text('Soltar aquí')),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Single drag without multi-select emits alexandriaSong
        final firstCardFinder = find.byKey(
          Key('alexandria_song_card_${presets[0].id}'),
        );
        final targetCenter = tester.getCenter(
          find.byKey(const Key('batch_drop_target')),
        );

        var gesture = await tester.startGesture(
          tester.getCenter(firstCardFinder),
        );
        await tester.pump();
        await gesture.moveTo(targetCenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(droppedPayloads, hasLength(1));
        expect(droppedPayloads.last.kind, StudioDragPayloadKind.alexandriaSong);
        expect(droppedPayloads.last.id, presets[0].id);
        expect(droppedPayloads.last.bpm, presets[0].bpm);

        // 2. Select first 2 songs via multi-select toggles
        await tester.tap(
          find.byKey(Key('alexandria_select_toggle_${presets[0].id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(Key('alexandria_select_toggle_${presets[1].id}')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('alexandria_batch_selection_bar')),
          findsOneWidget,
        );

        // 3. Drag unselected 3rd song -> emits single alexandriaSong
        final thirdDraggable = tester.widget<StudioDraggableCard>(
          find.byKey(ValueKey<String>('alexandria_draggable_${presets[2].id}')),
        );
        expect(thirdDraggable.payload.isBatch, isFalse);
        expect(
          thirdDraggable.payload.kind,
          StudioDragPayloadKind.alexandriaSong,
        );

        // 4. Drag selected 1st song -> emits StudioDragPayload.batch with 2 items
        gesture = await tester.startGesture(tester.getCenter(firstCardFinder));
        await tester.pump();
        await gesture.moveTo(targetCenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(droppedPayloads, hasLength(2));
        final batchPayload = droppedPayloads.last;
        expect(batchPayload.kind, StudioDragPayloadKind.multiItemBatch);
        expect(batchPayload.isBatch, isTrue);
        expect(batchPayload.itemCount, 2);
        expect(
          batchPayload.batchItems.map((e) => e.id).toList(),
          equals(<String>[presets[0].id, presets[1].id]),
        );

        // 5. Clear selection restores single-item payloads
        await tester.tap(
          find.byKey(const Key('alexandria_clear_selection_btn')),
        );
        await tester.pumpAndSettle();

        final firstDraggableAfterClear = tester.widget<StudioDraggableCard>(
          find.byKey(ValueKey<String>('alexandria_draggable_${presets[0].id}')),
        );
        expect(firstDraggableAfterClear.payload.isBatch, isFalse);
        expect(
          firstDraggableAfterClear.payload.kind,
          StudioDragPayloadKind.alexandriaSong,
        );
      },
    );

    testWidgets(
      'SongDecomposerModal templates tab exposes draggable templates, prerecorded scores and Alexandria catalog',
      (tester) async {
        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(body: SongDecomposerModal(viewModel: vm)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Plantillas'));
        await tester.pumpAndSettle();

        expect(find.byType(StudioDraggableCard), findsWidgets);
        expect(find.byType(AlexandriaSongCatalogList), findsOneWidget);
      },
    );
  });
}
