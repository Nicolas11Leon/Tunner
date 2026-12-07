import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_drag_ghost_overlay.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';

void main() {
  group('StudioDragGhostOverlay (DND-US-2.1)', () {
    test('exposes documented drag slop and touch long-press constants', () {
      expect(kDragStartSlopPx, equals(6.0));
      expect(kTouchLongPressDragMs, equals(220));
    });

    testWidgets(
      'renders title, subtitle, extension, BPM, and musicalKey badges with StudioTokens',
      (tester) async {
        final themeController = StudioThemeController(
          initialTokens: StudioDesignTokens.studioOledMonochrome,
        );
        final payload = StudioDragPayload(
          id: 'track-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Midnight Groove',
          subtitle: 'Master Take 04',
          filePath: '/studio/tracks/midnight_groove.wav',
          bpm: 128.0,
          musicalKey: 'Am',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: themeController,
              child: Scaffold(
                body: Center(child: StudioDragGhostOverlay(payload: payload)),
              ),
            ),
          ),
        );

        expect(find.text('Midnight Groove'), findsOneWidget);
        expect(find.text('Master Take 04'), findsOneWidget);
        expect(find.text('WAV'), findsOneWidget);
        expect(find.text('128 BPM'), findsOneWidget);
        expect(find.text('Am'), findsOneWidget);
        expect(find.text('+1'), findsNothing);

        final ghostFinder = find.byType(StudioDragGhostOverlay);
        expect(
          find.descendant(
            of: ghostFinder,
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );

        final material = tester.widget<Material>(
          find.descendant(of: ghostFinder, matching: find.byType(Material)),
        );
        expect(material.type, equals(MaterialType.transparency));
      },
    );

    testWidgets('renders +N batch pill for multiItemBatch payloads', (
      tester,
    ) async {
      final batchPayload = StudioDragPayload.batch(
        id: 'batch-1',
        title: 'Vocal Stems',
        items: <StudioDragPayload>[
          StudioDragPayload(
            id: 's1',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Lead.wav',
            extension: 'wav',
          ),
          StudioDragPayload(
            id: 's2',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Harmony.wav',
            extension: 'wav',
          ),
          StudioDragPayload(
            id: 's3',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Adlibs.wav',
            extension: 'wav',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: StudioDragGhostOverlay(payload: batchPayload)),
          ),
        ),
      );

      expect(find.text('Vocal Stems'), findsOneWidget);
      expect(find.text('+3'), findsOneWidget);
    });
  });

  group('StudioDraggableCard (DND-US-2.1)', () {
    late StudioDragDropRouter router;
    late StudioDragSessionController controller;
    late StudioDragPayload payload;

    setUp(() {
      router = StudioDragDropRouter();
      controller = StudioDragSessionController(router: router);
      payload = StudioDragPayload(
        id: 'sample-42',
        kind: StudioDragPayloadKind.audioFile,
        title: 'Kick_01.wav',
        extension: 'wav',
        bpm: 124,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    testWidgets(
      'starts and cancels drag with Provider StudioDragSessionController, showing ghost and dimmed child',
      (tester) async {
        var startedCount = 0;
        var endedCount = 0;

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: controller,
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: StudioDraggableCard(
                    payload: payload,
                    onDragStarted: () => startedCount++,
                    onDragEnded: () => endedCount++,
                    child: const SizedBox(
                      width: 140,
                      height: 48,
                      child: Text('Drag Source'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(find.text('Drag Source'));
        final gesture = await tester.startGesture(sourceCenter);
        await gesture.moveBy(const Offset(40, 40));
        await tester.pump();

        expect(startedCount, equals(1));
        expect(controller.state.phase, equals(StudioDragSessionPhase.dragging));
        expect(controller.state.activePayload, equals(payload));
        expect(find.byType(StudioDragGhostOverlay), findsOneWidget);

        final opacityWidget = tester.widget<Opacity>(
          find.ancestor(
            of: find.text('Drag Source'),
            matching: find.byType(Opacity),
          ),
        );
        expect(opacityWidget.opacity, equals(0.45));

        await gesture.up();
        await tester.pumpAndSettle();

        expect(endedCount, equals(1));
        expect(
          controller.state.phase,
          equals(StudioDragSessionPhase.cancelled),
        );
        expect(find.byType(StudioDragGhostOverlay), findsNothing);
      },
    );

    testWidgets(
      'uses LongPressDraggable with kTouchLongPressDragMs when useLongPress is true',
      (tester) async {
        var started = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: StudioDraggableCard(
                  payload: payload,
                  useLongPress: true,
                  onDragStarted: () => started = true,
                  child: const SizedBox(
                    width: 140,
                    height: 48,
                    child: Text('Long Press Source'),
                  ),
                ),
              ),
            ),
          ),
        );

        final longPressWidget = tester
            .widget<LongPressDraggable<StudioDragPayload>>(
              find.byType(LongPressDraggable<StudioDragPayload>),
            );
        expect(
          longPressWidget.delay,
          equals(const Duration(milliseconds: kTouchLongPressDragMs)),
        );

        final center = tester.getCenter(find.text('Long Press Source'));
        final gesture = await tester.startGesture(center);
        await tester.pump(
          const Duration(milliseconds: kTouchLongPressDragMs + 50),
        );
        await gesture.moveBy(const Offset(30, 30));
        await tester.pump();

        expect(started, isTrue);
        expect(find.byType(StudioDragGhostOverlay), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets('renders child directly without Draggable when enabled=false', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudioDraggableCard(
              payload: payload,
              enabled: false,
              child: const Text('Static Card'),
            ),
          ),
        ),
      );

      expect(find.text('Static Card'), findsOneWidget);
      expect(find.byType(Draggable<StudioDragPayload>), findsNothing);
      expect(find.byType(LongPressDraggable<StudioDragPayload>), findsNothing);
    });

    testWidgets(
      'operates safely without StudioDragSessionController in widget tree',
      (tester) async {
        var started = false;
        var ended = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: StudioDraggableCard(
                  payload: payload,
                  onDragStarted: () => started = true,
                  onDragEnded: () => ended = true,
                  child: const SizedBox(
                    width: 120,
                    height: 40,
                    child: Text('Standalone Source'),
                  ),
                ),
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Standalone Source')),
        );
        await gesture.moveBy(const Offset(30, 30));
        await tester.pump();

        expect(started, isTrue);
        expect(find.byType(StudioDragGhostOverlay), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(ended, isTrue);
      },
    );
  });
}
