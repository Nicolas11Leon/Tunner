import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/modular_rack_headless_controller.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';

void main() {
  test('calentamiento monta afinador, dron y metrónomo sin rutas', () {
    final rack = ModularRackHeadlessController();
    addTearDown(rack.dispose);
    rack.loadPreset('calentamiento');
    expect(rack.activeModules.map((m) => m.moduleType), [
      RackModuleType.strobeTuner,
      RackModuleType.harmonicDrone,
      RackModuleType.metronome,
    ]);
    expect(rack.activeConnections, isEmpty);
    expect(
      rack.nodes.keys,
      unorderedEquals(rack.activeModules.map((m) => m.moduleId)),
    );
  });

  test('rechaza un destino inexistente y permite difusión por ID', () {
    final rack = ModularRackHeadlessController();
    addTearDown(rack.dispose);
    final dj = rack.addModule(RackModuleType.djConsole, customId: 'dj');
    final port = dj.outputPorts.firstWhere(
      (p) => p.signalType == SignalType.audioPcm,
    );
    expect(
      () => rack.connectByPortIds(
        sourceModuleId: dj.moduleId,
        sourcePortId: port.id,
        destinationModuleId: 'missing',
        destinationPortId: 'missing',
      ),
      throwsArgumentError,
    );
    final broadcast = rack.connectByPortIds(
      sourceModuleId: dj.moduleId,
      sourcePortId: port.id,
    );
    expect(broadcast.destinationPort, isNull);
    expect(rack.activeConnections, hasLength(1));
    rack.disconnect(broadcast.connectionId);
    expect(rack.activeConnections, isEmpty);
  });
}
