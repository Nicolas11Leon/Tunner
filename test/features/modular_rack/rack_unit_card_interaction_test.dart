import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/modular_rack/presentation/rack_unit_card.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ModularRackViewModel rackViewModel;
  late TunerViewModel tunerViewModel;

  setUp(() {
    tunerViewModel = TunerViewModel(seedDefaults: false);
    rackViewModel = ModularRackViewModel(tunerViewModel: tunerViewModel);
  });

  tearDown(() {
    if (tunerViewModel.isMetronomePlaying) tunerViewModel.stopSong();
    rackViewModel.dispose();
    tunerViewModel.dispose();
  });

  Widget harness() {
    final module = rackViewModel.activeModules.first;
    return ChangeNotifierProvider<TunerViewModel>.value(
      value: tunerViewModel,
      child: MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: rackViewModel,
            builder: (context, _) => SingleChildScrollView(
              child: RackUnitCard(
                module: rackViewModel.activeModules.firstWhere(
                  (item) => item.moduleId == module.moduleId,
                ),
                viewModel: rackViewModel,
                index: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'rack header toggles power and compact mode, then opens a port in the patchbay',
    (tester) async {
      await tester.pumpWidget(harness());
      await tester.pumpAndSettle();

      expect(find.text('IN: '), findsOneWidget);
      expect(find.text('audio_in'), findsOneWidget);
      await tester.tap(find.text('ON'));
      await tester.pumpAndSettle();
      expect(
        find.text('Módulo apagado en standby para ahorrar batería.'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Modo Compacto'));
      await tester.pumpAndSettle();
      expect(find.text('IN: '), findsNothing);
      await tester.tap(find.byTooltip('Modo Expandido'));
      await tester.pumpAndSettle();
      expect(
        find.text('Módulo apagado en standby para ahorrar batería.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('audio_in'));
      await tester.tap(find.text('audio_in'));
      await tester.pumpAndSettle();
      expect(
        find.text('MATRIZ DE CONECTORES Y PATCHBAY VIRTUAL'),
        findsOneWidget,
      );
      expect(
        find.textContaining('FOCO ACTIVO: Entrada Mic / Audio'),
        findsOneWidget,
      );
    },
  );

  testWidgets('rename dialog saves trimmed text and ignores blank names', (
    tester,
  ) async {
    final originalTitle = rackViewModel.activeModules.first.title;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text(originalTitle.toUpperCase()));
    await tester.pumpAndSettle();
    final titleField = find.byType(TextField);
    await tester.enterText(titleField, '  Afinador Principal  ');
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(rackViewModel.activeModules.first.title, 'Afinador Principal');

    await tester.tap(find.text('AFINADOR PRINCIPAL'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(rackViewModel.activeModules.first.title, 'Afinador Principal');
  });

  testWidgets('rename cancel preserves the module title', (tester) async {
    final originalTitle = rackViewModel.activeModules.first.title;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text(originalTitle.toUpperCase()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Cambio descartado');
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();

    expect(rackViewModel.activeModules.first.title, originalTitle);
  });

  testWidgets('remove button removes its module from the rack', (tester) async {
    final module = rackViewModel.activeModules.first;
    await tester.pumpWidget(
      ChangeNotifierProvider<TunerViewModel>.value(
        value: tunerViewModel,
        child: MaterialApp(
          home: Scaffold(
            body: RackUnitCard(
              module: module,
              viewModel: rackViewModel,
              index: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Quitar del Rack'));
    await tester.pumpAndSettle();

    expect(
      rackViewModel.activeModules.any(
        (item) => item.moduleId == module.moduleId,
      ),
      isFalse,
    );
  });

  testWidgets('connected input badge opens patchbay focused on that port', (
    tester,
  ) async {
    final module = rackViewModel.activeModules.first;
    rackViewModel.connectPorts(
      ModularRackViewModel.masterAudioInputPort,
      module.inputPorts.first,
    );
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text(module.inputPorts.first.id));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('FOCO ACTIVO: Entrada Mic / Audio'),
      findsOneWidget,
    );
    expect(
      rackViewModel.signalBus.activeConnections.any(
        (connection) => connection.destinationPort == module.inputPorts.first,
      ),
      isTrue,
    );
  });

  testWidgets('floating rack window can move, resize and dock back', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(
        Key(
          'rack_float_module_btn_${rackViewModel.activeModules.first.moduleId}',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.textContaining('(VENTANA FLOTANTE)');
    expect(title, findsOneWidget);

    final floatingPanel = find
        .ancestor(of: title, matching: find.byType(Material))
        .first;

    await tester.drag(title, const Offset(25, 18));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(GestureDetector).last, const Offset(30, 24));
    await tester.pumpAndSettle();

    await tester.drag(title, const Offset(1000, 1000));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(GestureDetector).last,
      const Offset(500, 500),
    );
    await tester.pumpAndSettle();
    final panelRect = tester.getRect(floatingPanel);
    expect(panelRect.left, greaterThanOrEqualTo(0));
    expect(panelRect.top, greaterThanOrEqualTo(0));
    expect(panelRect.right, lessThanOrEqualTo(tester.view.physicalSize.width));
    expect(
      panelRect.bottom,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );

    expect(find.byTooltip('Acoplar de nuevo al Rack'), findsOneWidget);
    await tester.tap(find.byTooltip('Acoplar de nuevo al Rack'));
    await tester.pumpAndSettle();
    expect(title, findsNothing);
  });

  testWidgets('tool preset export reports successful completion', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Guardar Herramienta como Preset (.tnt)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('exportada como preset (.tnt)'), findsOneWidget);
  });
}
