import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_console_blueprint_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_hardware_catalog.dart';
import 'package:tunner/features/dj_console/domain/dj_keymap_profile_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_skin_zone_entity.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';

Future<void> _pumpWorkstation(
  WidgetTester tester, {
  required DjConsoleViewModel viewModel,
  required StudioDragDropRouter router,
  required StudioDragSessionController sessionController,
  required StudioDropUndoStack undoStack,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final themeController = StudioThemeController(
    initialTokens: StudioDesignTokens.studioOledMonochrome,
  );
  addTearDown(themeController.dispose);

  final patchbay = StudioPatchbayRoutingService();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<StudioDragDropRouter>.value(value: router),
        Provider<StudioDragSessionController>.value(value: sessionController),
        Provider<StudioDropUndoStack>.value(value: undoStack),
      ],
      child: MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(
            viewModel: viewModel,
            patchbayService: patchbay,
            initialViewMode: 'hardware',
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group(
    'DND-US-4.3 (#516) Live .djblueprint / .djkeymap Drop without Audio Interruption',
    () {
      late DjConsoleViewModel viewModel;
      late StudioDragDropRouter router;
      late StudioDragSessionController sessionController;
      late StudioDropUndoStack undoStack;

      setUp(() {
        DjVmTrackLoaderController.runAnalysisInIsolate = false;
        DjHardwareCatalog.clearCustomSkins();
        viewModel = DjConsoleViewModel();
        router = StudioDragDropRouter();
        sessionController = StudioDragSessionController(router: router);
        undoStack = StudioDropUndoStack();
      });

      tearDown(() {
        viewModel.stopAll();
        sessionController.dispose();
        undoStack.dispose();
        viewModel.dispose();
        DjHardwareCatalog.clearCustomSkins();
      });

      testWidgets(
        'Drops .djblueprint JSON live and switches hardware skin + keymap while preserving deck playback & position',
        (tester) async {
          viewModel.loadTrackSimple('A', title: 'Live Set A', bpm: 124.0);
          viewModel.seekDeck('A', 42000);
          viewModel.playDeck('A');

          await _pumpWorkstation(
            tester,
            viewModel: viewModel,
            router: router,
            sessionController: sessionController,
            undoStack: undoStack,
          );

          expect(
            find.byKey(const Key('dj_console_blueprint_drop_zone')),
            findsOneWidget,
          );
          expect(viewModel.deckA.isPlaying, isTrue);
          final posBefore = viewModel.deckA.currentPositionMs;
          expect(posBefore, greaterThanOrEqualTo(42000));

          final customBlueprint = DjConsoleBlueprintEntity(
            id: 'custom_club_deck_x1',
            name: 'Club Deck X1 Custom',
            manufacturer: 'Tunner Custom Lab',
            zones: const <DjSkinZoneEntity>[
              DjSkinZoneEntity(
                id: 'x1_play_a',
                label: 'PLAY A',
                deckId: 'deckA',
                controlType: DjControlType.button,
                action: DjAction.deckAPlayPause,
                normalizedX: 0.1,
                normalizedY: 0.8,
                normalizedWidth: 0.08,
                normalizedHeight: 0.12,
                ledColor: 0xFF00E676,
              ),
            ],
            keyBindings: const <String, DjAction>{
              'Key P': DjAction.deckAPlayPause,
            },
          );

          final bytes = Uint8List.fromList(
            utf8.encode(json.encode(customBlueprint.toJson())),
          );
          final payload = StudioDragPayload(
            id: 'bp-drop-1',
            kind: StudioDragPayloadKind.djBlueprint,
            title: 'ClubDeckX1.djblueprint',
            extension: 'djblueprint',
            bytes: bytes,
          );

          final res = await router.dispatch(payload, 'dj_console_blueprint');
          await tester.pump();

          expect(res.success, isTrue);
          expect(viewModel.activeSkin.id, 'custom_club_deck_x1');
          expect(
            viewModel.keymapProfile.resolveAction('Key P'),
            DjAction.deckAPlayPause,
          );
          expect(viewModel.deckA.isPlaying, isTrue);
          expect(
            viewModel.deckA.currentPositionMs,
            greaterThanOrEqualTo(posBefore),
          );

          // Undo restores previous skin & keymap without interrupting playback
          expect(undoStack.canUndo, isTrue);
          await undoStack.undo();
          await tester.pump();

          expect(viewModel.activeSkin.id, 'pioneer_ddj_flx4');
          expect(viewModel.deckA.isPlaying, isTrue);

          viewModel.stopAll();
          await tester.pump();
        },
      );

      testWidgets(
        'Drops .djkeymap JSON live and switches keymap profile without interrupting Deck B playback',
        (tester) async {
          viewModel.loadTrackSimple('B', title: 'Live Set B', bpm: 128.0);
          viewModel.seekDeck('B', 15000);
          viewModel.playDeck('B');

          await _pumpWorkstation(
            tester,
            viewModel: viewModel,
            router: router,
            sessionController: sessionController,
            undoStack: undoStack,
          );

          final customKeymap = DjKeymapProfileEntity.seratoDjStandard();
          final bytes = Uint8List.fromList(
            utf8.encode(json.encode(customKeymap.toJson())),
          );
          final payload = StudioDragPayload(
            id: 'km-drop-1',
            kind: StudioDragPayloadKind.djBlueprint,
            title: 'SeratoLive.djkeymap',
            extension: 'djkeymap',
            bytes: bytes,
          );

          final res = await router.dispatch(payload, 'dj_console_blueprint');
          await tester.pump();

          expect(res.success, isTrue);
          expect(viewModel.keymapProfile.id, 'serato_dj_standard');
          expect(viewModel.deckB.isPlaying, isTrue);
          expect(
            viewModel.deckB.currentPositionMs,
            greaterThanOrEqualTo(15000),
          );

          viewModel.stopAll();
          await tester.pump();
        },
      );

      testWidgets(
        'Malformed .djblueprint returns failure without throwing or stopping audio',
        (tester) async {
          viewModel.playDeck('A');

          await _pumpWorkstation(
            tester,
            viewModel: viewModel,
            router: router,
            sessionController: sessionController,
            undoStack: undoStack,
          );

          final badPayload = StudioDragPayload(
            id: 'bad-bp',
            kind: StudioDragPayloadKind.djBlueprint,
            title: 'Corrupt.djblueprint',
            extension: 'djblueprint',
            bytes: Uint8List.fromList(utf8.encode('{invalid json')),
          );

          final res = await router.dispatch(badPayload, 'dj_console_blueprint');
          await tester.pump();

          expect(res.success, isFalse);
          expect(viewModel.deckA.isPlaying, isTrue);

          viewModel.stopAll();
          await tester.pump();
        },
      );
    },
  );
}
