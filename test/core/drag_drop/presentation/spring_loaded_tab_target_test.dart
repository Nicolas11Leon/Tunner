import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_compatibility_registry.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/spring_loaded_tab_target.dart';

StudioDragPayload _buildSamplePayload() => StudioDragPayload(
  id: 'track_wav_01',
  kind: StudioDragPayloadKind.audioFile,
  title: 'groove_126bpm.wav',
  extension: 'wav',
);

StudioDragSessionController _buildSessionController() {
  final registry = StudioDropCompatibilityRegistry();
  final router = StudioDragDropRouter(registry: registry);
  return StudioDragSessionController(router: router);
}

void main() {
  group('DND-US-2.3: SpringLoadedTabTarget', () {
    test('kSpringLoadedTabHoverMs is 450 ms', () {
      expect(kSpringLoadedTabHoverMs, equals(450));
    });

    testWidgets(
      'does NOT activate tab when drag leaves before 450 ms and cleans session state',
      (tester) async {
        final sessionController = _buildSessionController();
        addTearDown(sessionController.dispose);
        final payload = _buildSamplePayload();
        var activateCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(),
              child: Scaffold(
                body: Column(
                  children: [
                    Draggable<StudioDragPayload>(
                      data: payload,
                      onDragStarted: () => sessionController.startDrag(payload),
                      feedback: const Material(
                        child: SizedBox(width: 40, height: 24),
                      ),
                      child: const SizedBox(
                        key: Key('drag_source'),
                        width: 120,
                        height: 40,
                        child: Center(child: Text('Drag Track')),
                      ),
                    ),
                    const SizedBox(height: 40),
                    SpringLoadedTabTarget(
                      tabIndex: 5,
                      sessionController: sessionController,
                      onActivateTab: () => activateCount++,
                      child: const SizedBox(
                        key: Key('tab_dj'),
                        width: 140,
                        height: 32,
                        child: Center(child: Text('Consola DJ')),
                      ),
                    ),
                    const SizedBox(height: 60),
                    const SizedBox(
                      key: Key('neutral_zone'),
                      width: 140,
                      height: 40,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(
          find.byKey(const Key('drag_source')),
        );
        final tabCenter = tester.getCenter(find.byKey(const Key('tab_dj')));
        final neutralCenter = tester.getCenter(
          find.byKey(const Key('neutral_zone')),
        );

        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();

        // Move over the tab and hover for 300 ms (< 450 ms).
        await gesture.moveTo(tabCenter);
        await tester.pump();
        expect(
          find.byKey(const Key('spring_loaded_tab_progress_5')),
          findsOneWidget,
        );
        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.hoveringTab),
        );
        expect(sessionController.state.hoveredTabIndex, equals(5));

        await tester.pump(const Duration(milliseconds: 300));
        expect(activateCount, equals(0));

        // Leave the tab before 450 ms completes.
        await gesture.moveTo(neutralCenter);
        await tester.pump();
        expect(
          find.byKey(const Key('spring_loaded_tab_progress_5')),
          findsNothing,
        );
        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.dragging),
        );
        expect(sessionController.state.hoveredTabIndex, isNull);

        // Wait well past 450 ms to verify the timer was cancelled.
        await tester.pump(const Duration(milliseconds: 400));
        expect(activateCount, equals(0));

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'activates tab after 450 ms hover without consuming drop so user can drop inside revealed tab',
      (tester) async {
        final sessionController = _buildSessionController();
        addTearDown(sessionController.dispose);
        final payload = _buildSamplePayload();
        var activeTabIndex = 0;
        StudioDragPayload? droppedInDeckA;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(),
              child: StatefulBuilder(
                builder: (context, setState) {
                  return Scaffold(
                    body: Column(
                      children: [
                        Row(
                          children: [
                            SpringLoadedTabTarget(
                              tabIndex: 0,
                              isActive: activeTabIndex == 0,
                              sessionController: sessionController,
                              onActivateTab: () =>
                                  setState(() => activeTabIndex = 0),
                              child: const SizedBox(
                                key: Key('tab_home'),
                                width: 100,
                                height: 32,
                                child: Center(child: Text('Inicio')),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SpringLoadedTabTarget(
                              tabIndex: 5,
                              isActive: activeTabIndex == 5,
                              sessionController: sessionController,
                              onActivateTab: () =>
                                  setState(() => activeTabIndex = 5),
                              child: const SizedBox(
                                key: Key('tab_dj'),
                                width: 120,
                                height: 32,
                                child: Center(child: Text('Consola DJ')),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Draggable<StudioDragPayload>(
                          data: payload,
                          onDragStarted: () =>
                              sessionController.startDrag(payload),
                          feedback: const Material(
                            child: SizedBox(width: 40, height: 24),
                          ),
                          child: const SizedBox(
                            key: Key('drag_source'),
                            width: 120,
                            height: 40,
                            child: Center(child: Text('Drag Track')),
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (activeTabIndex == 5)
                          DragTarget<StudioDragPayload>(
                            onWillAcceptWithDetails: (_) => true,
                            onAcceptWithDetails: (details) {
                              setState(() => droppedInDeckA = details.data);
                            },
                            builder: (context, _, _) => const SizedBox(
                              key: Key('dj_deck_a_drop_zone'),
                              width: 200,
                              height: 80,
                              child: Center(child: Text('Deck A')),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(
          find.byKey(const Key('drag_source')),
        );
        final djTabCenter = tester.getCenter(find.byKey(const Key('tab_dj')));

        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();

        // Hover over DJ tab.
        await gesture.moveTo(djTabCenter);
        await tester.pump();
        expect(activeTabIndex, equals(0));
        expect(
          find.byKey(const Key('spring_loaded_tab_progress_5')),
          findsOneWidget,
        );

        // At 449 ms it must not have switched yet.
        await tester.pump(const Duration(milliseconds: 449));
        expect(activeTabIndex, equals(0));

        // At 450 ms it must switch automatically.
        await tester.pump(const Duration(milliseconds: 1));
        expect(activeTabIndex, equals(5));
        expect(find.byKey(const Key('dj_deck_a_drop_zone')), findsOneWidget);

        // Continue dragging seamlessly into the newly revealed Deck A target and drop.
        final deckACenter = tester.getCenter(
          find.byKey(const Key('dj_deck_a_drop_zone')),
        );
        await gesture.moveTo(deckACenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(droppedInDeckA, equals(payload));
      },
    );

    testWidgets(
      'disposes cleanly while hover timer is pending with zero leaked timers',
      (tester) async {
        final sessionController = _buildSessionController();
        addTearDown(sessionController.dispose);
        final payload = _buildSamplePayload();
        var activateCount = 0;
        var showTabBar = true;
        late StateSetter outerSetState;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(),
              child: StatefulBuilder(
                builder: (context, setState) {
                  outerSetState = setState;
                  return Scaffold(
                    body: Column(
                      children: [
                        Draggable<StudioDragPayload>(
                          data: payload,
                          onDragStarted: () =>
                              sessionController.startDrag(payload),
                          feedback: const Material(
                            child: SizedBox(width: 40, height: 24),
                          ),
                          child: const SizedBox(
                            key: Key('drag_source'),
                            width: 120,
                            height: 40,
                            child: Center(child: Text('Drag Track')),
                          ),
                        ),
                        const SizedBox(height: 40),
                        if (showTabBar)
                          SpringLoadedTabTarget(
                            tabIndex: 3,
                            sessionController: sessionController,
                            onActivateTab: () => activateCount++,
                            child: const SizedBox(
                              key: Key('tab_rack'),
                              width: 140,
                              height: 32,
                              child: Center(child: Text('Rack Modular')),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(
          find.byKey(const Key('drag_source')),
        );
        final rackCenter = tester.getCenter(find.byKey(const Key('tab_rack')));

        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();
        await gesture.moveTo(rackCenter);
        await tester.pump();

        // Advance partway through the 450 ms dwell timer.
        await tester.pump(const Duration(milliseconds: 200));
        expect(sessionController.state.hoveredTabIndex, equals(3));

        // Unmount SpringLoadedTabTarget while timer is still pending.
        outerSetState(() => showTabBar = false);
        await tester.pump();

        expect(sessionController.state.hoveredTabIndex, isNull);

        // Advance well past 450 ms; must not fire callback or leave pending timers.
        await tester.pump(const Duration(milliseconds: 500));
        expect(activateCount, equals(0));

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'does not trigger spring-load timer when tab is already active',
      (tester) async {
        final sessionController = _buildSessionController();
        addTearDown(sessionController.dispose);
        final payload = _buildSamplePayload();
        var activateCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: StudioThemeScope(
              controller: StudioThemeController(),
              child: Scaffold(
                body: Column(
                  children: [
                    Draggable<StudioDragPayload>(
                      data: payload,
                      onDragStarted: () => sessionController.startDrag(payload),
                      feedback: const Material(
                        child: SizedBox(width: 40, height: 24),
                      ),
                      child: const SizedBox(
                        key: Key('drag_source'),
                        width: 120,
                        height: 40,
                        child: Center(child: Text('Drag Track')),
                      ),
                    ),
                    const SizedBox(height: 40),
                    SpringLoadedTabTarget(
                      tabIndex: 1,
                      isActive: true,
                      sessionController: sessionController,
                      onActivateTab: () => activateCount++,
                      child: const SizedBox(
                        key: Key('tab_tuner'),
                        width: 120,
                        height: 32,
                        child: Center(child: Text('Afinador')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        final sourceCenter = tester.getCenter(
          find.byKey(const Key('drag_source')),
        );
        final tunerCenter = tester.getCenter(
          find.byKey(const Key('tab_tuner')),
        );

        final gesture = await tester.startGesture(sourceCenter);
        await tester.pump();
        await gesture.moveTo(tunerCenter);
        await tester.pump(const Duration(milliseconds: 600));

        expect(
          find.byKey(const Key('spring_loaded_tab_progress_1')),
          findsNothing,
        );
        expect(activateCount, equals(0));

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );
  });
}
