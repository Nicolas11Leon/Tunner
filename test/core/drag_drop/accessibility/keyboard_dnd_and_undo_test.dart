import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/presentation/studio_keyboard_dnd_navigator.dart';

void main() {
  group('DND-US-8.1 Keyboard DnD Accessibility Navigator & Undo Toast UI', () {
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioDropUndoStack undoStack;
    late StudioThemeController themeController;
    late List<String> announcements;

    final audioPayload = StudioDragPayload(
      id: 'audio-stem-01',
      kind: StudioDragPayloadKind.audioFile,
      title: 'Groove Master.wav',
      filePath: '/studio/audio/groove_master.wav',
      extension: 'wav',
    );

    final scorePayload = StudioDragPayload(
      id: 'score-01',
      kind: StudioDragPayloadKind.scoreFile,
      title: 'Etude No. 4.musicxml',
      filePath: '/studio/scores/etude_4.musicxml',
      extension: 'musicxml',
    );

    setUp(() {
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      undoStack = StudioDropUndoStack();
      themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.studioOledMonochrome,
      );
      announcements = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
            dynamic message,
          ) async {
            if (message is Map && message['type'] == 'announce') {
              final data = message['data'];
              if (data is Map && data['message'] is String) {
                announcements.add(data['message'] as String);
              }
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          );
      undoStack.dispose();
      sessionController.dispose();
      router.clear();
      themeController.dispose();
    });

    Widget buildHarness({
      required StudioDragPayload? Function() activePayloadResolver,
      Widget? extraChild,
    }) {
      return MultiProvider(
        providers: [
          Provider<StudioDragDropRouter>.value(value: router),
          Provider<StudioDragSessionController>.value(value: sessionController),
          Provider<StudioDropUndoStack>.value(value: undoStack),
        ],
        child: StudioThemeScope(
          controller: themeController,
          child: MaterialApp(
            home: StudioKeyboardDndNavigator(
              activePayloadResolver: activePayloadResolver,
              child: Scaffold(
                body: Focus(
                  autofocus: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Studio Workspace'),
                      ?extraChild,
                      const StudioDropUndoToastBanner(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'full mouse-free flow: Ctrl+Shift+M -> ArrowDown/Tab -> Enter drop -> Ctrl+Z undo -> Ctrl+Shift+Z redo',
      (tester) async {
        final droppedTargets = <String>[];
        String? deckBTrack;

        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'dj_deck_a',
            zone: StudioDropTargetZone.djDeckA,
            label: 'Deck A',
            acceptedKinds: const <StudioDragPayloadKind>{
              StudioDragPayloadKind.audioFile,
            },
          ),
          (payload, action, modifier) async {
            droppedTargets.add('dj_deck_a');
            return const StudioDropExecutionResult.ok('Cargado en Deck A');
          },
        );

        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'dj_deck_b',
            zone: StudioDropTargetZone.djDeckB,
            label: 'Deck B',
            acceptedKinds: const <StudioDragPayloadKind>{
              StudioDragPayloadKind.audioFile,
            },
          ),
          (payload, action, modifier) async {
            final previous = deckBTrack;
            deckBTrack = payload.title;
            droppedTargets.add('dj_deck_b');
            undoStack.record(
              StudioDropUndoEntry(
                id: 'drop-deck-b-1',
                description: 'Cargado "${payload.title}" en Deck B',
                targetId: 'dj_deck_b',
                onUndo: () {
                  deckBTrack = previous;
                },
                onRedo: () {
                  deckBTrack = payload.title;
                },
              ),
            );
            return const StudioDropExecutionResult.ok(
              'Cargado en Deck B',
              undoLabel: 'Deshacer carga en Deck B',
            );
          },
        );

        // Incompatible target for audioFile (must not appear in modal list)
        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'sheet_music_viewer',
            zone: StudioDropTargetZone.sheetMusicViewer,
            label: 'Visor de Partitura',
            acceptedKinds: const <StudioDragPayloadKind>{
              StudioDragPayloadKind.scoreFile,
            },
          ),
          (payload, action, modifier) async =>
              const StudioDropExecutionResult.ok('Abierto en visor'),
        );

        await tester.pumpWidget(
          buildHarness(activePayloadResolver: () => audioPayload),
        );
        await tester.pump();

        // Initially no undo toast banner is rendered.
        expect(
          find.byKey(const ValueKey<String>('studio_drop_undo_toast_banner')),
          findsNothing,
        );

        // 1. Trigger keyboard pick-up via Ctrl+Shift+M
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(find.text('Transferir por teclado'), findsOneWidget);
        expect(find.text('Deck A'), findsOneWidget);
        expect(find.text('Deck B'), findsOneWidget);
        expect(find.text('Visor de Partitura'), findsNothing);
        expect(sessionController.state.hoveredTargetId, equals('dj_deck_a'));
        expect(
          announcements.any((m) => m.contains('Elemento recogido')),
          isTrue,
        );

        // 2. Navigate to Deck B using ArrowDown, then verify ArrowUp and Tab cycle cleanly
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(sessionController.state.hoveredTargetId, equals('dj_deck_b'));
        expect(announcements.any((m) => m.contains('Deck B')), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expect(sessionController.state.hoveredTargetId, equals('dj_deck_a'));

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(sessionController.state.hoveredTargetId, equals('dj_deck_b'));

        // 3. Commit drop with Enter
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text('Transferir por teclado'), findsNothing);
        expect(droppedTargets, equals(<String>['dj_deck_b']));
        expect(deckBTrack, equals('Groove Master.wav'));
        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.committed),
        );
        expect(
          announcements.any((m) => m.contains('Soltado con exito en Deck B')),
          isTrue,
        );

        // 4. Undo Toast Banner appears with description and 'Deshacer (Ctrl+Z)'
        expect(
          find.byKey(const ValueKey<String>('studio_drop_undo_toast_banner')),
          findsOneWidget,
        );
        expect(
          find.text('Cargado "Groove Master.wav" en Deck B'),
          findsOneWidget,
        );
        expect(find.text('Deshacer (Ctrl+Z)'), findsOneWidget);

        // 5. Undo via Ctrl+Z
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(deckBTrack, isNull);
        expect(undoStack.canUndo, isFalse);
        expect(undoStack.canRedo, isTrue);
        expect(announcements.any((m) => m.contains('Accion deshecha')), isTrue);

        // 6. Redo via Ctrl+Shift+Z
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(deckBTrack, equals('Groove Master.wav'));
        expect(undoStack.canUndo, isTrue);
        expect(undoStack.canRedo, isFalse);
        expect(announcements.any((m) => m.contains('Accion rehecha')), isTrue);
      },
    );

    testWidgets(
      'startKeyboardTransfer + Undo toast button + Redo button + Semantics labels',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        String? activeDeckTrack;

        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'dj_deck_a',
            zone: StudioDropTargetZone.djDeckA,
            label: 'Deck A',
            acceptedKinds: const <StudioDragPayloadKind>{
              StudioDragPayloadKind.audioFile,
            },
          ),
          (payload, action, modifier) async {
            final previous = activeDeckTrack;
            activeDeckTrack = payload.title;
            undoStack.record(
              StudioDropUndoEntry(
                id: 'drop-deck-a-btn',
                description: 'Cargado en Deck A',
                targetId: 'dj_deck_a',
                onUndo: () => activeDeckTrack = previous,
                onRedo: () => activeDeckTrack = payload.title,
              ),
            );
            return const StudioDropExecutionResult.ok('Cargado en Deck A');
          },
        );

        await tester.pumpWidget(
          buildHarness(
            activePayloadResolver: () => audioPayload,
            extraChild: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  unawaited(
                    StudioKeyboardDndNavigator.startKeyboardTransfer(
                      context,
                      audioPayload,
                    ),
                  );
                },
                child: const Text('Iniciar transferencia'),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Iniciar transferencia'));
        await tester.pumpAndSettle();

        // Verify Semantics nodes exist for modal and target item
        final targetFinder = find.byKey(
          const ValueKey<String>('keyboard_dnd_target_dj_deck_a'),
        );
        expect(targetFinder, findsOneWidget);
        final targetSemantics = tester.getSemantics(targetFinder);
        expect(targetSemantics.label, contains('Deck A'));

        // Commit via Enter
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(activeDeckTrack, equals('Groove Master.wav'));

        // Verify Undo Toast Semantics and button tap
        final undoButtonFinder = find.byKey(
          const ValueKey<String>('studio_drop_undo_toast_button'),
        );
        expect(undoButtonFinder, findsOneWidget);
        expect(
          tester.getSemantics(undoButtonFinder).label,
          contains('Deshacer'),
        );

        await tester.tap(undoButtonFinder);
        await tester.pumpAndSettle();
        expect(activeDeckTrack, isNull);
        expect(undoStack.canRedo, isTrue);

        // Tap Redo button on toast banner
        final redoButtonFinder = find.byKey(
          const ValueKey<String>('studio_drop_redo_toast_button'),
        );
        expect(redoButtonFinder, findsOneWidget);
        await tester.tap(redoButtonFinder);
        await tester.pumpAndSettle();
        expect(activeDeckTrack, equals('Groove Master.wav'));
        expect(undoStack.canUndo, isTrue);

        semanticsHandle.dispose();
      },
    );

    testWidgets(
      'Escape cancels keyboard transfer, announces cancellation, and does not dispatch',
      (tester) async {
        var dispatchCount = 0;

        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'dj_deck_a',
            zone: StudioDropTargetZone.djDeckA,
            label: 'Deck A',
            acceptedKinds: const <StudioDragPayloadKind>{
              StudioDragPayloadKind.audioFile,
            },
          ),
          (payload, action, modifier) async {
            dispatchCount++;
            return const StudioDropExecutionResult.ok('Cargado en Deck A');
          },
        );

        await tester.pumpWidget(
          buildHarness(activePayloadResolver: () => audioPayload),
        );
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(find.text('Transferir por teclado'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.text('Transferir por teclado'), findsNothing);
        expect(dispatchCount, equals(0));
        expect(undoStack.undoCount, equals(0));
        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.cancelled),
        );
        expect(
          announcements.any((m) => m.contains('Transferencia cancelada')),
          isTrue,
        );
      },
    );

    testWidgets(
      'handles zero compatible targets gracefully and cancels on Escape',
      (tester) async {
        await tester.pumpWidget(
          buildHarness(activePayloadResolver: () => scorePayload),
        );
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('No hay destinos compatibles registrados'),
          findsOneWidget,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.text('Transferir por teclado'), findsNothing);
        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.cancelled),
        );
      },
    );

    test(
      'StudioCompositionRoot wires StudioDropUndoStack and disposes cleanly',
      () {
        final root = StudioCompositionRoot.create(disablePlatformPlugins: true);
        expect(root.dropUndoStack.canUndo, isFalse);
        root.dropUndoStack.record(
          StudioDropUndoEntry(
            id: 'root-smoke',
            description: 'Test drop',
            targetId: 'dj_deck_a',
            onUndo: () {},
            onRedo: () {},
          ),
        );
        expect(root.dropUndoStack.canUndo, isTrue);

        root.dispose();
        expect(root.dropUndoStack.canUndo, isFalse);
        expect(root.dropUndoStack.undoCount, equals(0));
      },
    );
  });
}
