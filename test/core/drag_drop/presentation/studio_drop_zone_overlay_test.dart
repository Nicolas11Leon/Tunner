import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drop_zone_overlay.dart';

void main() {
  group('StudioDropZoneOverlay (DND-US-2.2)', () {
    late StudioDragDropRouter router;
    late StudioDragSessionController controller;
    late StudioThemeController themeController;

    setUp(() {
      router = StudioDragDropRouter();
      controller = StudioDragSessionController(router: router);
      themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.obsidianPro,
      );
    });

    tearDown(() {
      controller.dispose();
      themeController.dispose();
    });

    BoxDecoration borderDecorationFor(WidgetTester tester, String targetId) {
      final container = tester.widget<AnimatedContainer>(
        find.byKey(ValueKey<String>('studio_drop_zone_border_$targetId')),
      );
      return container.decoration! as BoxDecoration;
    }

    testWidgets(
      'auto-registers target in initState, updates in didUpdateWidget, and unregisters in dispose',
      (tester) async {
        final descriptorA = StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );
        final descriptorB = StudioDropTargetDescriptor(
          targetId: 'deck-b',
          zone: StudioDropTargetZone.djDeckB,
          label: 'Deck B',
        );

        Future<StudioDropExecutionResult> noopDrop(
          StudioDragPayload payload,
          StudioDropAction action,
          StudioDropModifier modifier,
        ) async => const StudioDropExecutionResult.ok('OK');

        await tester.pumpWidget(
          MaterialApp(
            home: StudioDropZoneOverlay(
              descriptor: descriptorA,
              router: router,
              sessionController: controller,
              onDrop: noopDrop,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        );

        expect(router.hasTarget('deck-a'), isTrue);
        expect(router.hasTarget('deck-b'), isFalse);

        // Update descriptor targetId
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDropZoneOverlay(
              descriptor: descriptorB,
              router: router,
              sessionController: controller,
              onDrop: noopDrop,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        );

        expect(router.hasTarget('deck-a'), isFalse);
        expect(router.hasTarget('deck-b'), isTrue);

        // Disable overlay
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDropZoneOverlay(
              descriptor: descriptorB,
              router: router,
              sessionController: controller,
              enabled: false,
              onDrop: noopDrop,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        );

        expect(router.hasTarget('deck-b'), isFalse);
        expect(find.byType(DragTarget<StudioDragPayload>), findsNothing);

        // Re-enable and then dispose
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDropZoneOverlay(
              descriptor: descriptorB,
              router: router,
              sessionController: controller,
              onDrop: noopDrop,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        );
        expect(router.hasTarget('deck-b'), isTrue);

        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        expect(router.hasTarget('deck-b'), isFalse);
      },
    );

    testWidgets(
      'highlights subtly when compatible global drag is active and uses granular target listeners',
      (tester) async {
        final tokens = themeController.tokens;
        final deckADescriptor = StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );
        final sheetDescriptor = StudioDropTargetDescriptor(
          targetId: 'sheet-viewer',
          zone: StudioDropTargetZone.sheetMusicViewer,
          label: 'Visor Partituras',
        );

        Future<StudioDropExecutionResult> noopDrop(
          StudioDragPayload payload,
          StudioDropAction action,
          StudioDropModifier modifier,
        ) async => const StudioDropExecutionResult.ok('OK');

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: controller,
            child: MaterialApp(
              home: StudioThemeScope(
                controller: themeController,
                child: Scaffold(
                  body: Row(
                    children: <Widget>[
                      StudioDropZoneOverlay(
                        descriptor: deckADescriptor,
                        onDrop: noopDrop,
                        child: const SizedBox(width: 120, height: 120),
                      ),
                      StudioDropZoneOverlay(
                        descriptor: sheetDescriptor,
                        onDrop: noopDrop,
                        child: const SizedBox(width: 120, height: 120),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Idle: both borders transparent
        expect(
          borderDecorationFor(tester, 'deck-a').border!.top.color.a,
          equals(0.0),
        );
        expect(
          borderDecorationFor(tester, 'sheet-viewer').border!.top.color.a,
          equals(0.0),
        );

        // Start dragging an audio file -> deck-a highlights subtly, sheet-viewer stays transparent
        final wavPayload = StudioDragPayload(
          id: 'wav-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Bassline.wav',
          extension: 'wav',
        );
        controller.startDrag(wavPayload);
        await tester.pump();

        expect(
          borderDecorationFor(tester, 'deck-a').border!.top.color,
          equals(tokens.accentPrimary.withValues(alpha: 0.45)),
        );
        expect(
          borderDecorationFor(tester, 'sheet-viewer').border!.top.color.a,
          equals(0.0),
        );

        // Cancel drag -> highlight clears
        controller.cancelDrag();
        await tester.pump();

        expect(
          borderDecorationFor(tester, 'deck-a').border!.top.color.a,
          equals(0.0),
        );
      },
    );

    testWidgets(
      'shows accent border + action pill on compatible hover and commits drop via StudioDragSessionController',
      (tester) async {
        final tokens = themeController.tokens;
        final wavPayload = StudioDragPayload(
          id: 'wav-2',
          kind: StudioDragPayloadKind.audioFile,
          title: 'SynthLead.wav',
          extension: 'wav',
        );
        final deckADescriptor = StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );

        StudioDragPayload? droppedPayload;
        StudioDropAction? droppedAction;

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: controller,
            child: MaterialApp(
              home: StudioThemeScope(
                controller: themeController,
                child: Scaffold(
                  body: Column(
                    children: <Widget>[
                      StudioDraggableCard(
                        payload: wavPayload,
                        child: const SizedBox(
                          width: 140,
                          height: 48,
                          child: Text('Drag WAV'),
                        ),
                      ),
                      const SizedBox(height: 40),
                      StudioDropZoneOverlay(
                        descriptor: deckADescriptor,
                        onDrop: (payload, action, modifier) async {
                          droppedPayload = payload;
                          droppedAction = action;
                          return const StudioDropExecutionResult.ok(
                            'Cargado en Deck A',
                          );
                        },
                        child: const SizedBox(
                          width: 240,
                          height: 120,
                          child: Center(child: Text('Deck A Zone')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(find.text('Drag WAV'));
        final targetCenter = tester.getCenter(find.text('Deck A Zone'));

        final gesture = await tester.startGesture(sourceCenter);
        await gesture.moveTo(targetCenter);
        await tester.pump();

        // Magnetic hover border uses accentPrimary
        final decoration = borderDecorationFor(tester, 'deck-a');
        expect(decoration.border!.top.color, equals(tokens.accentPrimary));
        expect(
          decoration.border!.top.width,
          equals(kDropZoneHoverBorderWidthPx),
        );

        // Contextual pill displays primary action label
        expect(
          find.byKey(const ValueKey<String>('studio_drop_zone_pill_deck-a')),
          findsOneWidget,
        );
        expect(find.text('Cargar en Deck A'), findsOneWidget);

        // Release to commit drop
        await gesture.up();
        await tester.pumpAndSettle();

        expect(droppedPayload, equals(wavPayload));
        expect(droppedAction?.actionId, equals('load_dj_deck_a'));
        expect(
          controller.state.phase,
          equals(StudioDragSessionPhase.committed),
        );
      },
    );

    testWidgets(
      'shows warning border on compatibleWithTranscode hover (.mp3 over djDeckA)',
      (tester) async {
        final tokens = themeController.tokens;
        final mp3Payload = StudioDragPayload(
          id: 'mp3-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'ClubMix.mp3',
          extension: 'mp3',
        );
        final deckADescriptor = StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: controller,
            child: MaterialApp(
              home: StudioThemeScope(
                controller: themeController,
                child: Scaffold(
                  body: Column(
                    children: <Widget>[
                      StudioDraggableCard(
                        payload: mp3Payload,
                        child: const SizedBox(
                          width: 140,
                          height: 48,
                          child: Text('Drag MP3'),
                        ),
                      ),
                      const SizedBox(height: 40),
                      StudioDropZoneOverlay(
                        descriptor: deckADescriptor,
                        onDrop: (payload, action, modifier) async =>
                            const StudioDropExecutionResult.ok('OK'),
                        child: const SizedBox(
                          width: 240,
                          height: 120,
                          child: Center(child: Text('Deck A Zone')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Drag MP3')),
        );
        await gesture.moveTo(tester.getCenter(find.text('Deck A Zone')));
        await tester.pump();

        final decoration = borderDecorationFor(tester, 'deck-a');
        expect(decoration.border!.top.color, equals(tokens.accentWarning));
        expect(find.text('Cargar en Deck A'), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'shows danger border + incompatibilityReason pill on incompatible hover and rejects drop',
      (tester) async {
        final tokens = themeController.tokens;
        final wavPayload = StudioDragPayload(
          id: 'wav-3',
          kind: StudioDragPayloadKind.audioFile,
          title: 'DrumLoop.wav',
          extension: 'wav',
        );
        final sheetDescriptor = StudioDropTargetDescriptor(
          targetId: 'sheet-viewer',
          zone: StudioDropTargetZone.sheetMusicViewer,
          label: 'Visor Partituras',
        );

        var onDropCalled = false;

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: controller,
            child: MaterialApp(
              home: StudioThemeScope(
                controller: themeController,
                child: Scaffold(
                  body: Column(
                    children: <Widget>[
                      StudioDraggableCard(
                        payload: wavPayload,
                        child: const SizedBox(
                          width: 140,
                          height: 48,
                          child: Text('Drag WAV'),
                        ),
                      ),
                      const SizedBox(height: 40),
                      StudioDropZoneOverlay(
                        descriptor: sheetDescriptor,
                        onDrop: (payload, action, modifier) async {
                          onDropCalled = true;
                          return const StudioDropExecutionResult.ok('OK');
                        },
                        child: const SizedBox(
                          width: 280,
                          height: 120,
                          child: Center(child: Text('Sheet Zone')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Drag WAV')),
        );
        await gesture.moveTo(tester.getCenter(find.text('Sheet Zone')));
        await tester.pump();

        final decoration = borderDecorationFor(tester, 'sheet-viewer');
        expect(decoration.border!.top.color, equals(tokens.accentDanger));

        final pillFinder = find.byKey(
          const ValueKey<String>('studio_drop_zone_pill_sheet-viewer'),
        );
        expect(pillFinder, findsOneWidget);

        final pillText = tester.widget<Text>(
          find.descendant(of: pillFinder, matching: find.byType(Text)),
        );
        expect(pillText.data, contains('Visor Partituras'));

        // Releasing over incompatible target does NOT invoke onDrop
        await gesture.up();
        await tester.pumpAndSettle();

        expect(onDropCalled, isFalse);
        expect(
          controller.state.phase,
          equals(StudioDragSessionPhase.cancelled),
        );
      },
    );

    testWidgets(
      'dispatches directly to onDrop when no StudioDragSessionController or Router is in tree',
      (tester) async {
        final wavPayload = StudioDragPayload(
          id: 'wav-standalone',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Standalone.wav',
          extension: 'wav',
        );
        final deckADescriptor = StudioDropTargetDescriptor(
          targetId: 'deck-a-standalone',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );

        StudioDragPayload? droppedPayload;
        StudioDropAction? droppedAction;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: <Widget>[
                  StudioDraggableCard(
                    payload: wavPayload,
                    child: const SizedBox(
                      width: 140,
                      height: 48,
                      child: Text('Standalone WAV'),
                    ),
                  ),
                  const SizedBox(height: 40),
                  StudioDropZoneOverlay(
                    descriptor: deckADescriptor,
                    onDrop: (payload, action, modifier) async {
                      droppedPayload = payload;
                      droppedAction = action;
                      return const StudioDropExecutionResult.ok('OK');
                    },
                    child: const SizedBox(
                      width: 240,
                      height: 120,
                      child: Center(child: Text('Standalone Deck A')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Standalone WAV')),
        );
        await gesture.moveTo(tester.getCenter(find.text('Standalone Deck A')));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(droppedPayload, equals(wavPayload));
        expect(droppedAction?.actionId, equals('load_dj_deck_a'));
      },
    );
  });
}
