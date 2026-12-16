import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/docking/domain/studio_dock_layout_entity.dart';
import 'package:tunner/core/docking/domain/studio_dock_zone.dart';
import 'package:tunner/core/docking/presentation/studio_dockable_panel_entity.dart';
import 'package:tunner/core/docking/presentation/studio_workspace_docking_container.dart';

void main() {
  List<StudioDockablePanelEntity> panels({bool floating = false}) => [
    StudioDockablePanelEntity(
      id: 'panel_a',
      title: 'Panel A',
      icon: Icons.music_note,
      currentZone: floating ? StudioDockZone.floating : StudioDockZone.center,
      builder: (_) => const Center(child: Text('Contenido A')),
    ),
    StudioDockablePanelEntity(
      id: 'panel_extra',
      title: 'Panel adicional',
      icon: Icons.tune,
      currentZone: StudioDockZone.center,
      builder: (_) => const Center(child: Text('Contenido extra')),
    ),
  ];

  Widget app({
    required List<StudioDockablePanelEntity> panels,
    StudioDockLayoutEntity? initialLayout,
    ValueChanged<StudioDockLayoutEntity>? onLayoutChanged,
    VoidCallback? onResetLayout,
  }) => StudioThemeScope(
    controller: StudioThemeController(),
    child: MaterialApp(
      home: Scaffold(
        body: StudioWorkspaceDockingContainer(
          panels: panels,
          initialLayout: initialLayout,
          onLayoutChanged: onLayoutChanged,
          onResetLayout: onResetLayout,
        ),
      ),
    ),
  );

  group('QA-01 StudioWorkspaceDockingContainer', () {
    testWidgets('empty panel list renders no workspace', (tester) async {
      await tester.pumpWidget(app(panels: const []));
      expect(find.byType(StudioWorkspaceDockingContainer), findsOneWidget);
      expect(find.text('DISPOSICIÓN DAW:'), findsNothing);
    });

    testWidgets('presets preserve panels omitted by the preset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      StudioDockLayoutEntity? latest;

      await tester.pumpWidget(
        app(panels: panels(), onLayoutChanged: (value) => latest = value),
      );
      await tester.pumpAndSettle();

      for (final preset in [
        'Club Clásico',
        'Consola Fiel',
        'Estudio Stems',
        '3 Columnas',
      ]) {
        await tester.ensureVisible(find.text(preset));
        await tester.tap(find.text(preset));
        await tester.pumpAndSettle();
        expect(latest, isNotNull, reason: 'preset $preset notifies listeners');
        expect(
          latest!.zonePanelIds.values.expand((ids) => ids),
          contains('panel_extra'),
          reason: 'preset $preset must preserve unknown panels',
        );
      }
    });

    testWidgets(
      'reset restores the explicit initial layout and notifies once',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        const initial = StudioDockLayoutEntity(
          zonePanelIds: {
            StudioDockZone.center: ['panel_a', 'panel_extra'],
            StudioDockZone.left: [],
            StudioDockZone.right: [],
            StudioDockZone.bottom: [],
            StudioDockZone.floating: [],
          },
        );
        StudioDockLayoutEntity? latest;
        var resetCount = 0;

        await tester.pumpWidget(
          app(
            panels: panels(),
            initialLayout: initial,
            onLayoutChanged: (value) => latest = value,
            onResetLayout: () => resetCount++,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('3 Columnas'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('dock_reset_layout_btn')));
        await tester.pumpAndSettle();

        expect(latest?.zonePanelIds, initial.zonePanelIds);
        expect(resetCount, 1);
      },
    );

    testWidgets('maximize and restore return to the workspace layout', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(app(panels: [panels().first]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Panel A'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('Panel A'));
      await tester.pumpAndSettle();
      expect(find.text('Contenido A'), findsOneWidget);
      expect(find.byTooltip('Restaurar'), findsOneWidget);

      await tester.tap(find.text('Panel A'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('Panel A'));
      await tester.pumpAndSettle();
      expect(find.text('DISPOSICIÓN DAW:'), findsOneWidget);
      expect(find.byTooltip('Maximizar (Doble clic en barra)'), findsWidgets);
    });

    testWidgets('floating panel resize handle changes its rendered size', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      const floatingLayout = StudioDockLayoutEntity(
        zonePanelIds: {
          StudioDockZone.center: [],
          StudioDockZone.left: [],
          StudioDockZone.right: [],
          StudioDockZone.bottom: [],
          StudioDockZone.floating: ['panel_a'],
        },
      );

      await tester.pumpWidget(
        app(panels: panels(floating: true), initialLayout: floatingLayout),
      );
      await tester.pumpAndSettle();
      final floating = find.byKey(const ValueKey('floating_panel_panel_a'));
      final before = tester.getSize(floating);
      final handle = find.byKey(
        const ValueKey('floating_resize_handle_panel_a'),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(48, 36));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getSize(floating).width, greaterThan(before.width));
      expect(tester.getSize(floating).height, greaterThan(before.height));
    });
  });
}
