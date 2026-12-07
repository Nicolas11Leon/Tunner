import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/navigation/presentation/quick_action_dock_widget.dart';
import 'package:tunner/features/navigation/presentation/tool_search_modal.dart';
import 'package:tunner/features/navigation/presentation/widgets/main_shell_navigation_tree.dart';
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

  late TunerViewModel viewModel;

  setUp(() {
    viewModel = TunerViewModel(
      pitchService: _FakePitchService(),
      metronomeService: _FakeMetroService(),
    );
  });

  group('DND-US-3.2 (#511) — Tool Drag & QuickActionDock Pinning', () {
    test(
      'MainShellNavigationTree.buildRackToolPayload builds canonical rackTool',
      () {
        final payload = MainShellNavigationTree.buildRackToolPayload(
          toolId: 'item_spectrogram',
          title: 'Espectrograma FFT en Vivo',
          subtitle: '4096 bins',
        );
        expect(payload.kind, StudioDragPayloadKind.rackTool);
        expect(payload.toolId, 'item_spectrogram');
        expect(payload.title, 'Espectrograma FFT en Vivo');
        expect(payload.subtitle, '4096 bins');
      },
    );

    testWidgets(
      'ToolSearchModal wraps tools in StudioDraggableCard emitting rackTool payloads',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(body: ToolSearchModal(viewModel: viewModel)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tunerDraggableFinder = find.byKey(
          const Key('tool_search_draggable_tuner_screen'),
        );
        expect(tunerDraggableFinder, findsOneWidget);

        final draggable = tester.widget<StudioDraggableCard>(
          tunerDraggableFinder,
        );
        expect(draggable.payload.kind, StudioDragPayloadKind.rackTool);
        expect(draggable.payload.toolId, 'tuner_screen');
        expect(draggable.payload.title, 'Afinador de Precisión');
        expect(draggable.payload.subtitle, isNotNull);
      },
    );

    testWidgets(
      'dragging a rackTool onto QuickActionDockWidget pins it and invokes onPinTool',
      (tester) async {
        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final pinnedEvents = <StudioDragPayload>[];
        final tappedPinnedEvents = <StudioDragPayload>[];

        final rackToolPayload = MainShellNavigationTree.buildRackToolPayload(
          toolId: 'item_spectrogram',
          title: 'Espectrograma FFT',
          subtitle: '4096 bins',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Scaffold(
                body: SizedBox(
                  width: 900,
                  height: 600,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: StudioDraggableCard(
                          key: const Key('source_rack_tool'),
                          payload: rackToolPayload,
                          sessionController: sessionController,
                          child: const SizedBox(
                            width: 180,
                            height: 40,
                            child: Center(child: Text('Espectrograma FFT')),
                          ),
                        ),
                      ),
                      QuickActionDockWidget(
                        viewModel: viewModel,
                        palette: viewModel.currentPalette,
                        onOpenCommandPalette: () {},
                        onOpenShortcutsGuide: () {},
                        onOpenTunerTab: () {},
                        dragRouter: router,
                        dragSessionController: sessionController,
                        onPinTool: pinnedEvents.add,
                        onPinnedToolTap: tappedPinnedEvents.add,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('quick_dock_pinned_item_spectrogram')),
          findsNothing,
        );

        final sourceCenter = tester.getCenter(
          find.byKey(const Key('source_rack_tool')),
        );
        final dockCenter = tester.getCenter(
          find.byKey(const Key('quick_dock_drop_zone')),
        );

        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();
        await gesture.moveTo(dockCenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(pinnedEvents, hasLength(1));
        expect(pinnedEvents.first.toolId, 'item_spectrogram');

        final pinnedChipFinder = find.byKey(
          const Key('quick_dock_pinned_item_spectrogram'),
        );
        expect(pinnedChipFinder, findsOneWidget);

        await tester.tap(pinnedChipFinder);
        await tester.pumpAndSettle();
        expect(tappedPinnedEvents, hasLength(1));
        expect(tappedPinnedEvents.first.toolId, 'item_spectrogram');
      },
    );
  });
}
