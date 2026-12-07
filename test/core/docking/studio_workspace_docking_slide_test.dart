import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/docking/domain/studio_dock_layout_entity.dart';
import 'package:tunner/core/docking/domain/studio_dock_zone.dart';
import 'package:tunner/core/docking/presentation/studio_dock_drop_zone_target.dart';
import 'package:tunner/core/docking/presentation/studio_dockable_panel_entity.dart';
import 'package:tunner/core/docking/presentation/studio_workspace_docking_container.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';

void main() {
  group('DND-US-2.4 Fluid Sliding & Docking Modules', () {
    List<StudioDockablePanelEntity> buildSamplePanels() {
      return <StudioDockablePanelEntity>[
        StudioDockablePanelEntity(
          id: 'panel_a',
          title: 'Panel A',
          icon: Icons.album,
          currentZone: StudioDockZone.center,
          builder: (_) => const Center(child: Text('Body A')),
        ),
        StudioDockablePanelEntity(
          id: 'panel_b',
          title: 'Panel B',
          icon: Icons.tune,
          currentZone: StudioDockZone.center,
          builder: (_) => const Center(child: Text('Body B')),
        ),
        StudioDockablePanelEntity(
          id: 'panel_c',
          title: 'Panel C',
          icon: Icons.equalizer,
          currentZone: StudioDockZone.right,
          builder: (_) => const Center(child: Text('Body C')),
        ),
      ];
    }

    testWidgets(
      'horizontal module slide moves panel across zones and reorders tabs horizontally',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final panels = buildSamplePanels();
        const initialLayout = StudioDockLayoutEntity(
          zonePanelIds: <StudioDockZone, List<String>>{
            StudioDockZone.center: <String>['panel_a', 'panel_b'],
            StudioDockZone.left: <String>[],
            StudioDockZone.right: <String>['panel_c'],
            StudioDockZone.bottom: <String>[],
            StudioDockZone.floating: <String>[],
          },
        );

        StudioDockLayoutEntity? latestLayout;

        await tester.pumpWidget(
          StudioThemeScope(
            controller: StudioThemeController(),
            child: MaterialApp(
              home: Scaffold(
                body: StudioWorkspaceDockingContainer(
                  panels: panels,
                  initialLayout: initialLayout,
                  onLayoutChanged: (layout) => latestLayout = layout,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Horizontal tab reorder inside center zone: drag Panel A tab onto Panel B tab.
        final tabAFinder = find.byKey(
          const ValueKey('dock_tab_drag_center_panel_a'),
        );
        final tabBFinder = find.byKey(
          const ValueKey('dock_tab_drag_center_panel_b'),
        );
        expect(tabAFinder, findsOneWidget);
        expect(tabBFinder, findsOneWidget);

        final tabAGesture = await tester.startGesture(
          tester.getCenter(tabAFinder),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tabAGesture.moveTo(tester.getCenter(tabBFinder));
        await tester.pump(const Duration(milliseconds: 100));
        await tabAGesture.up();
        await tester.pumpAndSettle();

        expect(
          latestLayout?.zonePanelIds[StudioDockZone.center],
          equals(<String>['panel_b', 'panel_a']),
        );

        // 2. Horizontal slide from right zone to left zone via drag handle.
        final handleCFinder = find.byKey(
          const ValueKey('dock_drag_handle_panel_c'),
        );
        expect(handleCFinder, findsOneWidget);

        final slideGesture = await tester.startGesture(
          tester.getCenter(handleCFinder),
        );
        // Move past kTouchSlop so Draggable starts dragging and reveals drop zones.
        await slideGesture.moveBy(const Offset(-30, 0));
        await tester.pump(const Duration(milliseconds: 80));

        // While dragging, left drop zone appears on the left edge of the workspace.
        final leftTargetFinder = find.byWidgetPredicate(
          (w) => w is StudioDockDropZoneTarget && w.zone == StudioDockZone.left,
        );
        expect(leftTargetFinder, findsOneWidget);

        await slideGesture.moveTo(tester.getCenter(leftTargetFinder));
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.text('Acoplar a la izquierda'), findsOneWidget);

        await slideGesture.up();
        await tester.pumpAndSettle();

        expect(
          latestLayout?.findZoneOfPanel('panel_c'),
          equals(StudioDockZone.left),
        );
      },
    );

    testWidgets(
      'directional drop preview renders AnimatedContainer and Spanish labels for all 5 directions',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final expectedLabels = <StudioDockDropDirection, String>{
          StudioDockDropDirection.left: 'Acoplar a la izquierda',
          StudioDockDropDirection.right: 'Acoplar a la derecha',
          StudioDockDropDirection.top: 'Acoplar arriba',
          StudioDockDropDirection.bottom: 'Acoplar abajo',
          StudioDockDropDirection.center: 'Reemplazar / Apilar',
        };

        final draggedPanel = StudioDockablePanelEntity(
          id: 'drag_src',
          title: 'Módulo Fuente',
          icon: Icons.music_note,
          currentZone: StudioDockZone.floating,
        );

        for (final entry in expectedLabels.entries) {
          final direction = entry.key;
          final expectedText = entry.value;
          StudioDockDropDirection? acceptedDirection;

          await tester.pumpWidget(
            StudioThemeScope(
              controller: StudioThemeController(),
              child: MaterialApp(
                home: Scaffold(
                  body: Row(
                    children: [
                      SizedBox(
                        width: 140,
                        height: 300,
                        child: Center(
                          child: Draggable<StudioDockablePanelEntity>(
                            key: ValueKey('src_${direction.name}'),
                            data: draggedPanel,
                            feedback: const SizedBox(width: 40, height: 40),
                            child: const Text('Drag Source'),
                          ),
                        ),
                      ),
                      Expanded(
                        child: SizedBox(
                          height: 300,
                          child: StudioDockDropZoneTarget(
                            zone: StudioDockZone.center,
                            preferredDirection: direction,
                            onPanelDropped: (_) {},
                            onPanelDroppedWithDirection: (_, dir) {
                              acceptedDirection = dir;
                            },
                            child: const Center(child: Text('Drop Surface')),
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

          final srcFinder = find.byKey(ValueKey('src_${direction.name}'));
          final targetFinder = find.byType(StudioDockDropZoneTarget);

          final gesture = await tester.startGesture(
            tester.getCenter(srcFinder),
          );
          await tester.pump(const Duration(milliseconds: 50));
          await gesture.moveTo(tester.getCenter(targetFinder));
          await tester.pump(const Duration(milliseconds: 120));

          expect(find.text(expectedText), findsOneWidget);
          expect(
            find.byKey(ValueKey('dock_drop_preview_center_${direction.name}')),
            findsOneWidget,
          );
          expect(find.byType(AnimatedContainer), findsWidgets);

          await gesture.up();
          await tester.pumpAndSettle();

          expect(acceptedDirection, equals(direction));
        }
      },
    );

    testWidgets(
      'reset button restores initial layout and invokes onResetLayout callback',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final panels = buildSamplePanels();
        const initialLayout = StudioDockLayoutEntity(
          zonePanelIds: <StudioDockZone, List<String>>{
            StudioDockZone.center: <String>['panel_a'],
            StudioDockZone.left: <String>[],
            StudioDockZone.right: <String>['panel_b'],
            StudioDockZone.bottom: <String>['panel_c'],
            StudioDockZone.floating: <String>[],
          },
        );

        StudioDockLayoutEntity? latestLayout;
        var resetCallCount = 0;

        await tester.pumpWidget(
          StudioThemeScope(
            controller: StudioThemeController(),
            child: MaterialApp(
              home: Scaffold(
                body: StudioWorkspaceDockingContainer(
                  panels: panels,
                  initialLayout: initialLayout,
                  onLayoutChanged: (layout) => latestLayout = layout,
                  onResetLayout: () => resetCallCount++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Move a panel to left via 1-click button so layout diverges.
        await tester.tap(find.byTooltip('Mover al Panel Izquierdo').first);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(latestLayout?.zonePanelIds[StudioDockZone.left], isNotEmpty);

        // Tap reset button.
        final resetBtn = find.byKey(const ValueKey('dock_reset_layout_btn'));
        expect(resetBtn, findsOneWidget);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();

        expect(resetCallCount, equals(1));
        expect(
          latestLayout?.zonePanelIds[StudioDockZone.center],
          equals(<String>['panel_a']),
        );
        expect(
          latestLayout?.zonePanelIds[StudioDockZone.right],
          equals(<String>['panel_b']),
        );
        expect(
          latestLayout?.zonePanelIds[StudioDockZone.bottom],
          equals(<String>['panel_c']),
        );
        expect(latestLayout?.zonePanelIds[StudioDockZone.left], isEmpty);
      },
    );

    testWidgets(
      'syncs dockable panel drag lifecycle with StudioDragSessionController in Provider tree',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        addTearDown(sessionController.dispose);

        final panels = <StudioDockablePanelEntity>[
          StudioDockablePanelEntity(
            id: 'panel_main',
            title: 'Consola Principal',
            icon: Icons.album,
            currentZone: StudioDockZone.center,
            builder: (_) => const Center(child: Text('Main')),
          ),
          StudioDockablePanelEntity(
            id: 'panel_mixer',
            title: 'Mezclador',
            icon: Icons.tune,
            currentZone: StudioDockZone.right,
            builder: (_) => const Center(child: Text('Mixer')),
          ),
        ];

        const initialLayout = StudioDockLayoutEntity(
          zonePanelIds: <StudioDockZone, List<String>>{
            StudioDockZone.center: <String>['panel_main'],
            StudioDockZone.left: <String>[],
            StudioDockZone.right: <String>['panel_mixer'],
            StudioDockZone.bottom: <String>[],
            StudioDockZone.floating: <String>[],
          },
        );

        await tester.pumpWidget(
          Provider<StudioDragSessionController>.value(
            value: sessionController,
            child: StudioThemeScope(
              controller: StudioThemeController(),
              child: MaterialApp(
                home: Scaffold(
                  body: StudioWorkspaceDockingContainer(
                    panels: panels,
                    initialLayout: initialLayout,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(sessionController.state.phase, StudioDragSessionPhase.idle);

        final mixerHandle = find.byKey(
          const ValueKey('dock_drag_handle_panel_mixer'),
        );
        expect(mixerHandle, findsOneWidget);

        // Start drag -> StudioDragSessionController enters dragging with dockPanel payload.
        final gesture = await tester.startGesture(
          tester.getCenter(mixerHandle),
        );
        // Move past kTouchSlop so Draggable invokes onDragStarted.
        await gesture.moveBy(const Offset(-30, 20));
        await tester.pump(const Duration(milliseconds: 60));

        expect(sessionController.state.isActive, isTrue);
        expect(
          sessionController.state.activePayload?.kind,
          equals(StudioDragPayloadKind.dockPanel),
        );
        expect(
          sessionController.state.activePayload?.panelId,
          equals('panel_mixer'),
        );

        // Hover over bottom drop zone -> hoveringTarget with bottom preview label.
        final bottomTarget = find.byWidgetPredicate(
          (w) =>
              w is StudioDockDropZoneTarget && w.zone == StudioDockZone.bottom,
        );
        expect(bottomTarget, findsOneWidget);

        await gesture.moveTo(tester.getCenter(bottomTarget));
        await tester.pump(const Duration(milliseconds: 120));

        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.hoveringTarget),
        );
        expect(
          sessionController.state.hoveredTargetId,
          equals('dock_zone_bottom'),
        );
        expect(find.text('Acoplar abajo'), findsOneWidget);

        // Drop -> commits cleanly.
        await gesture.up();
        await tester.pumpAndSettle();

        expect(
          sessionController.state.phase,
          equals(StudioDragSessionPhase.committed),
        );
        expect(sessionController.state.lastResult?.success, isTrue);
      },
    );
  });
}
