import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/module_connection.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/project_format/domain/patchbay_routing_connection.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';

void main() {
  test('conserva identidades, parámetros y estado de conexiones en JSON', () {
    final vm = ModularRackViewModel();
    addTearDown(vm.dispose);
    final original = TunnerProjectPackage(
      projectId: 'patch',
      projectName: 'Patch',
      tools: [
        TunnerToolPreset(
          moduleId: 'custom_tuner',
          moduleTypeCode: 'strobe_tuner',
          customTitle: 'Afinador',
          toolParameters: {'window': 42},
          savedAtMicros: 1,
        ),
        TunnerToolPreset(
          moduleId: 'custom_score',
          moduleTypeCode: 'score_notation',
          customTitle: 'Partitura',
          isPoweredOn: false,
          savedAtMicros: 1,
        ),
      ],
      patchConnections: const [
        PatchbayRoutingConnection(
          connectionId: 'custom_route',
          sourceModuleId: 'custom_tuner',
          sourcePortId: 'pitch_out',
          destinationModuleId: 'custom_score',
          destinationPortId: 'pitch_in',
          signalType: SignalType.pitchEvents,
          gain: 0.4,
          isMuted: true,
          isEnabled: false,
        ),
      ],
      createdAtMicros: 1,
      updatedAtMicros: 1,
    );
    final decoded = TunnerProjectPackage.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    vm.loadProjectPackage(decoded);
    final saved = vm.createProjectPackage();
    expect(saved.tools.first.moduleId, 'custom_tuner');
    expect(saved.tools.first.toolParameters['window'], 42);
    expect(saved.tools.last.isPoweredOn, isFalse);
    final route = saved.patchConnections.single;
    expect(route.connectionId, 'custom_route');
    expect(route.gain, 0.4);
    expect(route.isMuted, isTrue);
    expect(route.isEnabled, isFalse);
    expect(
      vm.signalBus.activeConnections.single.scope,
      ConnectionScope.pointToPoint,
    );
  });

  test('lee presets y rutas anteriores sin campos nuevos', () {
    final preset = TunnerToolPreset.fromJson({
      'moduleTypeCode': 'metronome',
      'customTitle': 'Reloj',
    });
    expect(preset.toModuleEntity(0).moduleId, 'mod_metronome_0');
    final route = PatchbayRoutingConnection.fromJson({
      'connectionId': 'r',
      'sourceModuleId': 'a',
      'sourcePortId': 'out',
      'signalType': 'audioPcm',
    });
    expect(route.gain, 1);
    expect(route.isEnabled, isTrue);
    expect(route.isMuted, isFalse);
  });
  test('restaura los ajustes activos del afinador vinculado', () async {
    final tuner = TunerViewModel();
    final rack = ModularRackViewModel(tunerViewModel: tuner);
    addTearDown(() {
      rack.dispose();
      tuner.dispose();
    });
    rack.addModule(RackModuleType.vocalAutoTune);
    rack.addModule(RackModuleType.harmonicDrone);
    await tuner.loadPersistedState();
    await tuner.setDroneConfig(tuner.droneConfig.copyWith(volume: 0.23));
    tuner.updateBpm(148);
    tuner.setReferencePitch(432);
    tuner.updateAutoTuneConfig(
      tuner.autoTuneConfig.copyWith(retuneSpeedMs: 42),
    );
    final saved = TunnerProjectPackage.fromJson(
      jsonDecode(jsonEncode(rack.createProjectPackage().toJson()))
          as Map<String, dynamic>,
    );
    expect(saved.masterBpm, 148, reason: "tempo al guardar");
    tuner.updateBpm(100);
    tuner.setReferencePitch(440);
    tuner.updateAutoTuneConfig(
      tuner.autoTuneConfig.copyWith(retuneSpeedMs: 10),
    );
    await tuner.setDroneConfig(tuner.droneConfig.copyWith(volume: 0.8));
    rack.loadProjectPackage(saved);
    expect(tuner.bpm, 148);
    expect(tuner.referencePitch, 432);
    expect(tuner.autoTuneConfig.retuneSpeedMs, 42);
    expect(tuner.droneConfig.volume, 0.23);
  });
}
