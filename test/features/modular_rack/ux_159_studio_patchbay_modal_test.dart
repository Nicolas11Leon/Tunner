import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/modular_rack/presentation/studio_patchbay_modal.dart';

Widget _buildHost(ModularRackViewModel vm, {StudioDesignTokens? tokens}) {
  return StudioThemeScope(
    controller: StudioThemeController(
      initialTokens: tokens ?? StudioDesignTokens.obsidianPro,
    ),
    child: MaterialApp(
      home: Scaffold(body: StudioPatchbayModal(viewModel: vm)),
    ),
  );
}

void main() {
  group('UX-159 StudioPatchbayModal reactivity & layout', () {
    testWidgets(
      'updates active routes immediately when connecting and disconnecting while open',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = ModularRackViewModel();
        addTearDown(vm.dispose);

        final initialCount = vm.signalBus.activeConnections.length;
        expect(initialCount, greaterThan(0));

        await tester.pumpWidget(_buildHost(vm));
        await tester.pump();

        expect(find.text('$initialCount RUTAS ACTIVAS'), findsOneWidget);

        // Disconnect first active route directly via UI close icon
        final closeBtn = find.byType(IconButton).first;
        await tester.tap(closeBtn);
        await tester.pump();

        expect(vm.signalBus.activeConnections.length, equals(initialCount - 1));
        expect(find.text('${initialCount - 1} RUTAS ACTIVAS'), findsOneWidget);

        // Connect another compatible route via ViewModel while modal stays open
        final recorder = vm.activeModules.firstWhere(
          (m) => m.moduleType == RackModuleType.practiceRecorder,
        );
        final tuner = vm.activeModules.firstWhere(
          (m) => m.moduleType == RackModuleType.strobeTuner,
        );
        vm.connectPorts(recorder.outputPorts.first, tuner.inputPorts.first);
        await tester.pump();

        expect(find.text('$initialCount RUTAS ACTIVAS'), findsOneWidget);

        // Disconnect externally via ViewModel while modal stays open
        final customConnId = vm.signalBus.activeConnections.last.connectionId;
        vm.disconnect(customConnId);
        await tester.pump();

        expect(find.text('${initialCount - 1} RUTAS ACTIVAS'), findsOneWidget);
      },
    );

    testWidgets(
      'auto-connect recommended button restores default hyper-synergy routes in 1 tap',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = ModularRackViewModel();
        addTearDown(vm.dispose);

        // Disconnect all existing connections first
        for (final conn in List.of(vm.signalBus.activeConnections)) {
          vm.disconnect(conn.connectionId);
        }
        expect(vm.signalBus.activeConnections, isEmpty);

        await tester.pumpWidget(_buildHost(vm));
        await tester.pump();

        expect(find.text('0 RUTAS ACTIVAS'), findsOneWidget);

        // Tap Auto-conectar recomendado
        await tester.tap(find.byKey(const Key('patchbay_auto_connect_btn')));
        await tester.pump();

        expect(vm.signalBus.activeConnections.length, greaterThanOrEqualTo(2));
        expect(
          find.text('${vm.signalBus.activeConnections.length} RUTAS ACTIVAS'),
          findsOneWidget,
        );
        expect(find.textContaining('Se conectaron'), findsOneWidget);

        // Second tap reports already connected without duplicating routes
        final countAfterFirst = vm.signalBus.activeConnections.length;
        await tester.tap(find.byKey(const Key('patchbay_auto_connect_btn')));
        await tester.pump();
        expect(vm.signalBus.activeConnections.length, equals(countAfterFirst));
        expect(
          find.text('Todas las rutas recomendadas ya están conectadas.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders header without Spacer truncation or RenderFlex overflow on narrow and desktop widths',
      (tester) async {
        final vm = ModularRackViewModel();
        addTearDown(vm.dispose);

        for (final size in const [
          Size(320, 700),
          Size(390, 844),
          Size(1280, 900),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            _buildHost(vm, tokens: StudioDesignTokens.studioLight),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('patchbay_modal_title')), findsOneWidget);
          expect(
            find.byKey(const Key('patchbay_active_routes_badge')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('patchbay_auto_connect_btn')),
            findsOneWidget,
          );

          // Ensure no Spacer competes with Expanded in the header row
          final headerRow = tester.widget<Row>(
            find
                .ancestor(
                  of: find.byKey(const Key('patchbay_modal_title')),
                  matching: find.byType(Row),
                )
                .first,
          );
          expect(headerRow.children.whereType<Spacer>(), isEmpty);

          if (size.width >= 1000) {
            final titleParagraph = tester.renderObject<RenderParagraph>(
              find.byKey(const Key('patchbay_modal_title')),
            );
            expect(titleParagraph.didExceedMaxLines, isFalse);
          }
        }
        tester.view.resetPhysicalSize();
      },
    );

    test(
      'autoConnectRecommended avoids cross-signal cycles and rejected synergy pairs',
      () {
        final vm = ModularRackViewModel();
        addTearDown(vm.dispose);

        vm.addModule(RackModuleType.earTrainer);
        vm.addModule(RackModuleType.vocalAutoTune);
        vm.addModule(RackModuleType.harmonicDrone);

        for (final conn in List.of(vm.signalBus.activeConnections)) {
          vm.disconnect(conn.connectionId);
        }

        expect(() => vm.autoConnectRecommended(), returnsNormally);
        expect(vm.signalBus.activeConnections, isNotEmpty);

        // Verify rejected SynergyPolicyEngine pair (autotune -> ear_trainer) is absent
        final hasRejected = vm.signalBus.activeConnections.any(
          (c) =>
              c.sourcePort.ownerModuleId.contains('autotune') &&
              (c.destinationPort?.ownerModuleId.contains('ear_trainer') ??
                  false),
        );
        expect(hasRejected, isFalse);
      },
    );
  });
}
