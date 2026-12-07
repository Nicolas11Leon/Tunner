import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/modular_rack/presentation/modular_studio_rack_view.dart';

void main() {
  group('DND-US-6.3 Modular Rack Drop & Patchbay Auto-Connect Tests (#522)', () {
    Widget buildHarness({
      required ModularRackViewModel rackVm,
      required StudioDragDropRouter router,
      required StudioDragSessionController sessionController,
      required StudioDragPayload dragPayload,
    }) {
      return MultiProvider(
        providers: [
          Provider<StudioDragDropRouter>.value(value: router),
          Provider<StudioDragSessionController>.value(value: sessionController),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: 60,
                  child: Center(
                    child: StudioDraggableCard(
                      key: const Key('test_rack_drag_source'),
                      payload: dragPayload,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(dragPayload.title),
                      ),
                    ),
                  ),
                ),
                Expanded(child: ModularStudioRackView(viewModel: rackVm)),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets(
      'dropping a rackTool inserts module at targetIndex and auto-registers in StudioPatchbayRoutingService',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final patchbay = StudioPatchbayRoutingService();
        final rackVm = ModularRackViewModel(patchbayService: patchbay);
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          rackVm.dispose();
          patchbay.dispose();
        });

        final initialCount = rackVm.activeModules.length;
        final initialPlugCount = patchbay.plugs.length;

        final payload = StudioDragPayload(
          id: 'tool_drone_drop',
          kind: StudioDragPayloadKind.rackTool,
          title: 'Dron Armónico Custom',
          toolId: 'harmonic_drone',
          metadata: const <String, Object?>{'targetIndex': 0},
        );

        await tester.pumpWidget(
          buildHarness(
            rackVm: rackVm,
            router: router,
            sessionController: session,
            dragPayload: payload,
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_rack_drag_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_modular_rack'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(rackVm.activeModules.length, initialCount + 1);
        final inserted = rackVm.activeModules.first;
        expect(inserted.moduleType, RackModuleType.harmonicDrone);
        expect(inserted.title, 'Dron Armónico Custom');
        expect(inserted.orderIndex, 0);

        // Auto-registered and connected in Patchbay
        expect(patchbay.plugs.length, initialPlugCount + 1);
        final registeredPlug = patchbay.plugs.values.firstWhere(
          (p) => p.toolId == inserted.moduleId,
        );
        expect(registeredPlug.isConnected, isTrue);
      },
    );

    testWidgets(
      'dropping an audioFile creates a rack player/recorder module and auto-connects in patchbay',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final patchbay = StudioPatchbayRoutingService();
        final rackVm = ModularRackViewModel(patchbayService: patchbay);
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          rackVm.dispose();
          patchbay.dispose();
        });

        final initialCount = rackVm.activeModules.length;
        final payload = StudioDragPayload(
          id: 'audio_backing_track',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Jazz_Backing.wav',
          extension: 'wav',
        );

        await tester.pumpWidget(
          buildHarness(
            rackVm: rackVm,
            router: router,
            sessionController: session,
            dragPayload: payload,
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_rack_drag_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_modular_rack'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(rackVm.activeModules.length, initialCount + 1);
        final inserted = rackVm.activeModules.last;
        expect(inserted.moduleType, RackModuleType.practiceRecorder);
        expect(inserted.title, 'Jazz_Backing.wav');
        expect(
          patchbay.plugs.values.any(
            (p) => p.toolId == inserted.moduleId && p.isConnected,
          ),
          isTrue,
        );

        // Verify reordering works cleanly after drop
        final firstIdBefore = rackVm.activeModules.first.moduleId;
        rackVm.reorderModules(0, 2);
        expect(rackVm.activeModules[1].moduleId, firstIdBefore);
        expect(rackVm.activeModules[0].orderIndex, 0);
        expect(rackVm.activeModules[1].orderIndex, 1);
      },
    );
  });
}
