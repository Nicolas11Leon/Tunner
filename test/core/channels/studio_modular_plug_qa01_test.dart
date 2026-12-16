import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/channels/domain/studio_modular_plug.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/channels/domain/studio_plug_type.dart';
import 'package:tunner/core/channels/presentation/studio_modular_plug_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('plug connects to a channel and can be disconnected', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final routing = StudioPatchbayRoutingService();
    addTearDown(routing.dispose);
    const plug = StudioModularPlug(
      id: 'qa-plug',
      label: 'Salida de prueba',
      toolId: 'qa-tool',
      type: StudioPlugType.audioOutput,
    );
    routing.registerPlug(plug);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioModularPlugWidget(plug: plug, routingService: routing),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('DESCONECTADO'), findsOneWidget);
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('CONECTAR PLUG: Salida de prueba'), findsOneWidget);
    await tester.tap(find.textContaining('Canal A (Melodía & Score)'));
    await tester.pumpAndSettle();
    expect(routing.plugs[plug.id]?.connectedChannelId, 'canal_a');
    expect(find.text('CH A'), findsOneWidget);

    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Desconectar Plug'));
    await tester.pumpAndSettle();
    expect(routing.plugs[plug.id]?.isConnected, isFalse);
    expect(find.text('DESCONECTADO'), findsOneWidget);
  });
}
