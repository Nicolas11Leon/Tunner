import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/atomic_signal_event.dart';
import 'package:tunner/features/modular_rack/domain/modular_rack_headless_controller.dart';
import 'package:tunner/features/modular_rack/domain/module_connection.dart';
import 'package:tunner/features/modular_rack/domain/port_id.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/domain/signal_bus.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';

PortId _audioOut(String moduleId) => PortId(
  id: 'audio_out',
  displayName: 'Out',
  signalType: SignalType.audioPcm,
  direction: PortDirection.output,
  ownerModuleId: moduleId,
);

PortId _audioIn(String moduleId) => PortId(
  id: 'audio_in',
  displayName: 'In',
  signalType: SignalType.audioPcm,
  direction: PortDirection.input,
  ownerModuleId: moduleId,
);

void main() {
  group(
    'SignalBus DAG cycle detection, updateConnection and JSON serialization',
    () {
      test(
        'rejects multi-hop cycles (A -> B -> C -> A) while allowing DAG diamonds',
        () {
          final bus = SignalBus();

          // A -> B -> C
          bus.addConnection(
            ModuleConnection.pointToPoint(
              source: _audioOut('mod_a'),
              destination: _audioIn('mod_b'),
            ),
          );
          bus.addConnection(
            ModuleConnection.pointToPoint(
              source: _audioOut('mod_b'),
              destination: _audioIn('mod_c'),
            ),
          );

          // Closing the loop C -> A must throw ArgumentError
          expect(
            () => bus.addConnection(
              ModuleConnection.pointToPoint(
                source: _audioOut('mod_c'),
                destination: _audioIn('mod_a'),
              ),
            ),
            throwsArgumentError,
          );

          // Direct 2-hop feedback B -> A must also throw ArgumentError
          expect(
            () => bus.addConnection(
              ModuleConnection.pointToPoint(
                source: _audioOut('mod_b'),
                destination: _audioIn('mod_a'),
              ),
            ),
            throwsArgumentError,
          );

          // Acyclic diamond A -> D and B -> D must succeed
          bus.addConnection(
            ModuleConnection.pointToPoint(
              source: _audioOut('mod_a'),
              destination: _audioIn('mod_d'),
            ),
          );
          bus.addConnection(
            ModuleConnection.pointToPoint(
              source: _audioOut('mod_b'),
              destination: _audioIn('mod_d'),
            ),
          );

          expect(bus.activeConnections.length, equals(4));
          bus.dispose();
        },
      );

      test(
        'updateConnection mutates gain and mute state and affects emitted signals',
        () async {
          final bus = SignalBus();
          final outA = _audioOut('mod_a');
          final inB = _audioIn('mod_b');

          final conn = ModuleConnection.pointToPoint(
            source: outA,
            destination: inB,
          );
          bus.addConnection(conn);

          final received = <AudioPcmEvent>[];
          final sub = bus.subscribe<AudioPcmEvent>(inB).listen(received.add);

          // Mutate gain to 0.5
          final updated = bus.updateConnection(conn.connectionId, gain: 0.5);
          expect(updated, isNotNull);
          expect(updated!.gain, closeTo(0.5, 1e-6));

          bus.emitAtomicEvent(
            AudioPcmEvent(
              eventId: 'e1',
              sourcePort: outA,
              timestampMicros: 1000,
              samples: const [0.8, -0.4],
              sampleRate: 44100,
              rmsLevel: 0.6,
            ),
          );
          await Future<void>.delayed(Duration.zero);

          expect(received.length, equals(1));
          expect(received.first.samples[0], closeTo(0.4, 1e-6));
          expect(received.first.samples[1], closeTo(-0.2, 1e-6));

          // Mute the connection and verify no further events are delivered
          bus.updateConnection(conn.connectionId, isMuted: true);
          bus.emitAtomicEvent(
            AudioPcmEvent(
              eventId: 'e2',
              sourcePort: outA,
              timestampMicros: 2000,
              samples: const [0.8],
              sampleRate: 44100,
              rmsLevel: 0.8,
            ),
          );
          await Future<void>.delayed(Duration.zero);
          expect(received.length, equals(1));

          await sub.cancel();
          bus.dispose();
        },
      );

      test('toJson / fromJson round-trips SignalBus connection topology', () {
        final bus = SignalBus();
        final conn = ModuleConnection.pointToPoint(
          source: _audioOut('mod_dj'),
          destination: _audioIn('mod_mix'),
          gain: 1.4,
          isMuted: true,
        );
        bus.addConnection(conn);

        final serialized = bus.toJson();
        final restored = SignalBus.fromJson(serialized);

        expect(restored.activeConnections.length, equals(1));
        final restoredConn = restored.activeConnections.first;
        expect(restoredConn.connectionId, equals(conn.connectionId));
        expect(restoredConn.gain, closeTo(1.4, 1e-6));
        expect(restoredConn.isMuted, isTrue);

        bus.dispose();
        restored.dispose();
      });
    },
  );

  group('RackModuleType & ModularRackHeadlessController', () {
    test('every module type declares supported signal kinds', () {
      for (final type in RackModuleType.values) {
        expect(
          ModularRackHeadlessController.acceptedSignalsForType(type),
          isNotEmpty,
          reason: type.code,
        );
      }
    });

    test('default rack and generated ids remain unique', () {
      final controller = ModularRackHeadlessController(
        initializeDefaultRack: true,
      );
      expect(controller.activeModules, hasLength(3));
      expect(
        controller.activeModules.first.moduleType,
        RackModuleType.strobeTuner,
      );
      final extra = controller.addModule(RackModuleType.strobeTuner);
      expect(extra.moduleId, 'mod_strobe_tuner_3');
      controller.dispose();

      final ids = ModularRackHeadlessController();
      final first = ids.addModule(RackModuleType.metronome);
      final second = ids.addModule(RackModuleType.scoreNotation);
      final third = ids.addModule(RackModuleType.metronome);
      ids.removeModule(second.moduleId);
      final next = ids.addModule(RackModuleType.metronome);
      expect(
        [first.moduleId, third.moduleId, next.moduleId],
        ['mod_metronome_0', 'mod_metronome_2', 'mod_metronome_3'],
      );
      ids.dispose();
    });

    test('headless node exposes fallback and inactive state in telemetry', () {
      RackModuleEntity? resolved;
      var callbackCount = 0;
      final node = HeadlessRackNode(
        nodeId: 'node_1',
        moduleType: RackModuleType.metronome,
        moduleResolver: (_) => resolved,
        acceptedTypes: const {SignalType.transportControl},
        onSignal: (receivedNode, receivedEvent) {
          expect(receivedNode.nodeId, 'node_1');
          expect(receivedEvent.eventId, 'transport_1');
          callbackCount++;
        },
      );
      expect(node.isProcessingActive, isTrue);
      expect(node.declaredInputPorts, isA<List<PortId>>());
      expect(node.declaredOutputPorts, isA<List<PortId>>());
      expect(node.acceptedSignalTypes, {SignalType.transportControl});
      expect(node.toTelemetryJson(), containsPair('lastSignalType', isNull));

      const event = TransportControlEvent(
        eventId: 'transport_1',
        sourcePort: PortId(
          id: 'transport',
          displayName: 'Transport',
          signalType: SignalType.transportControl,
          direction: PortDirection.output,
          ownerModuleId: 'master',
        ),
        timestampMicros: 10,
        command: TransportCommand.play,
      );
      node.onReceiveAtomicSignal(event);
      expect(node.processedEventsCount, 1);
      expect(node.lastReceivedEvent, same(event));
      expect(callbackCount, 1);
      expect(
        node.toTelemetryJson(),
        containsPair('lastSignalType', 'transport_control'),
      );
      resolved = RackModuleEntity.standard(
        RackModuleType.metronome,
        0,
        customId: 'node_1',
      ).copyWith(isPoweredOn: false);
      node.onReceiveAtomicSignal(event);
      expect(node.processedEventsCount, 1);
      expect(callbackCount, 1);
      expect(node.toTelemetryJson()['isProcessingActive'], isFalse);
    });

    test(
      'supports djConsole and stemMixer modules with standard ports and dj_studio preset',
      () {
        final controller = ModularRackHeadlessController();
        controller.loadPreset('dj_studio');

        expect(controller.activeModules.length, equals(3));
        expect(
          controller.activeModules[0].moduleType,
          equals(RackModuleType.djConsole),
        );
        expect(
          controller.activeModules[1].moduleType,
          equals(RackModuleType.stemMixer),
        );
        expect(
          controller.activeModules[2].moduleType,
          equals(RackModuleType.spectrogram),
        );
        expect(controller.activeConnections.length, equals(2));

        // Round-trip topology serialization
        final jsonStr = controller.toJsonString();
        final restored = ModularRackHeadlessController();
        restored.loadTopologyFromJsonString(jsonStr);

        expect(restored.activeModules.length, equals(3));
        expect(
          restored.activeModules[0].moduleType,
          equals(RackModuleType.djConsole),
        );
        expect(restored.activeConnections.length, equals(2));

        controller.dispose();
        restored.dispose();
      },
    );

    test(
      'connectByPortIds, updateConnection, and power toggle work headless',
      () {
        final controller = ModularRackHeadlessController();
        final dj = controller.addModule(
          RackModuleType.djConsole,
          customId: 'dj_1',
        );
        final mixer = controller.addModule(
          RackModuleType.stemMixer,
          customId: 'mix_1',
        );

        final conn = controller.connectByPortIds(
          sourceModuleId: dj.moduleId,
          sourcePortId: 'master_audio_out',
          destinationModuleId: mixer.moduleId,
          destinationPortId: 'stem_audio_in',
          gain: 0.75,
        );
        expect(conn.gain, closeTo(0.75, 1e-6));

        final mutated = controller.updateConnection(
          conn.connectionId,
          gain: 1.2,
          isMuted: true,
        );
        expect(mutated?.gain, closeTo(1.2, 1e-6));
        expect(mutated?.isMuted, isTrue);
        expect(controller.updateConnection('missing'), isNull);

        controller.setModulePower(dj.moduleId, false);
        expect(controller.findModule(dj.moduleId)?.isPoweredOn, isFalse);
        expect(controller.nodes[dj.moduleId]?.isProcessingActive, isFalse);

        controller.dispose();
      },
    );

    test('module lifecycle operations preserve order and remove routes', () {
      final controller = ModularRackHeadlessController();
      final first = controller.addModule(RackModuleType.metronome);
      final second = controller.addModule(RackModuleType.scoreNotation);
      final third = controller.addModule(RackModuleType.strobeTuner);

      expect(controller.findModule('missing'), isNull);
      expect(controller.renameModule('missing', 'Ignored'), isNull);
      expect(controller.toggleModulePower('missing'), isNull);
      expect(controller.setModulePower('missing', false), isNull);
      expect(
        controller.renameModule(second.moduleId, 'Custom score')?.title,
        'Custom score',
      );
      expect(
        controller.toggleModulePower(first.moduleId)?.isPoweredOn,
        isFalse,
      );
      controller.reorderModules(0, 3);
      expect(controller.activeModules.map((module) => module.moduleId), [
        second.moduleId,
        third.moduleId,
        first.moduleId,
      ]);
      expect(controller.activeModules.map((module) => module.orderIndex), [
        0,
        1,
        2,
      ]);
      controller.reorderModules(-1, 0);
      controller.reorderModules(99, 0);
      expect(controller.removeModule('missing'), isFalse);
      expect(controller.removeModule(third.moduleId), isTrue);
      expect(controller.nodes.containsKey(third.moduleId), isFalse);

      expect(
        () => controller.connectByPortIds(
          sourceModuleId: first.moduleId,
          sourcePortId: 'unknown',
        ),
        throwsArgumentError,
      );
      expect(
        () => controller.connectByPortIds(
          sourceModuleId: first.moduleId,
          sourcePortId: 'master_audio_out',
          destinationModuleId: second.moduleId,
          destinationPortId: 'unknown',
        ),
        throwsArgumentError,
      );
      controller.dispose();
    });

    test('patch validation distinguishes permitted and unsafe port pairs', () {
      const pitchOut = PortId(
        id: 'pitch_out',
        displayName: 'Pitch out',
        signalType: SignalType.pitchEvents,
        direction: PortDirection.output,
        ownerModuleId: 'metronome',
      );
      const pitchIn = PortId(
        id: 'pitch_in',
        displayName: 'Pitch in',
        signalType: SignalType.pitchEvents,
        direction: PortDirection.input,
        ownerModuleId: 'score',
      );
      const audioIn = PortId(
        id: 'audio_in',
        displayName: 'Audio in',
        signalType: SignalType.audioPcm,
        direction: PortDirection.input,
        ownerModuleId: 'score',
      );
      final controller = ModularRackHeadlessController();
      expect(controller.validatePatch(pitchOut, pitchIn).isApproved, isTrue);
      expect(controller.validatePatch(pitchOut, audioIn).isApproved, isFalse);
      expect(controller.validatePatch(pitchIn, pitchOut).isApproved, isFalse);
      controller.dispose();
    });

    test(
      'global control broadcasts and explicit event dispatch are callable',
      () async {
        final events = <AtomicSignalEvent>[];
        final controller = ModularRackHeadlessController(
          onNodeSignal: (_, event) => events.add(event),
        );
        controller.addModule(RackModuleType.metronome);
        controller.addModule(RackModuleType.scoreNotation);
        final source = controller.addModule(
          RackModuleType.djConsole,
          customId: 'source',
        );
        final destination = controller.addModule(
          RackModuleType.stemMixer,
          customId: 'destination',
        );
        final audioOut = source.outputPorts.firstWhere(
          (port) => port.signalType == SignalType.audioPcm,
        );
        final audioIn = destination.inputPorts.firstWhere(
          (port) => port.signalType == SignalType.audioPcm,
        );
        final pointToPoint = controller.connectPorts(audioOut, audioIn);
        final broadcast = controller.connectPorts(audioOut, null);
        final audioEvents = <AudioPcmEvent>[];
        final subscription = controller.signalBus
            .subscribe<AudioPcmEvent>(audioIn)
            .listen(audioEvents.add);

        const transport = TransportControlEvent(
          eventId: 'global_1',
          sourcePort: PortId(
            id: 'transport',
            displayName: 'Transport',
            signalType: SignalType.transportControl,
            direction: PortDirection.output,
            ownerModuleId: 'master',
          ),
          timestampMicros: 1,
          command: TransportCommand.pause,
        );
        controller.broadcastGlobalSignal(transport);
        expect(events.whereType<TransportControlEvent>(), hasLength(4));
        controller.emitAtomicEvent(
          AudioPcmEvent(
            eventId: 'audio_1',
            sourcePort: audioOut,
            timestampMicros: 2,
            samples: const [0.2],
            sampleRate: 48000,
            rmsLevel: 0.2,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(audioEvents, hasLength(1));
        controller.disconnect(pointToPoint.connectionId);
        controller.disconnect(broadcast.connectionId);
        controller.emitAtomicEvent(
          AudioPcmEvent(
            eventId: 'audio_2',
            sourcePort: audioOut,
            timestampMicros: 3,
            samples: const [0.1],
            sampleRate: 48000,
            rmsLevel: 0.1,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(audioEvents, hasLength(1));
        await subscription.cancel();
        controller.dispose();
      },
    );

    test('recording and session changes emit expected transport state', () {
      final events = <AtomicSignalEvent>[];
      final controller = ModularRackHeadlessController(
        onNodeSignal: (_, event) => events.add(event),
      );
      controller.addModule(RackModuleType.metronome);
      controller.setSessionRunning(true);
      expect(controller.isSessionRunning, isTrue);
      expect(
        (events.last as TransportControlEvent).command,
        TransportCommand.play,
      );
      controller.setRecording(true);
      expect(controller.isRecording, isTrue);
      expect(
        (events.last as TransportControlEvent).command,
        TransportCommand.record,
      );
      controller.setSessionRunning(false);
      expect(controller.isRecording, isFalse);
      expect(
        (events.last as TransportControlEvent).command,
        TransportCommand.pause,
      );
      controller.setRecording(false);
      expect(
        (events.last as TransportControlEvent).command,
        TransportCommand.stop,
      );
      controller.dispose();
    });

    test(
      'alternative presets restore connected workflows from legacy JSON',
      () {
        final controller = ModularRackHeadlessController();
        controller.loadPreset('transcripcion_partitura');
        expect(controller.activeModules, hasLength(3));
        expect(
          controller.activeConnections.single.signalType,
          SignalType.pitchEvents,
        );
        controller.loadPreset('produccion_vocal');
        expect(controller.activeModules, hasLength(3));
        expect(
          controller.activeConnections.single.signalType,
          SignalType.audioPcm,
        );
        controller.loadPreset('unknown preset');
        expect(
          controller.activeModules.first.moduleType,
          RackModuleType.strobeTuner,
        );

        final source = controller.addModule(
          RackModuleType.djConsole,
          customId: 'source',
        );
        final destination = controller.addModule(
          RackModuleType.stemMixer,
          customId: 'destination',
        );
        controller.connectPorts(
          source.outputPorts.firstWhere(
            (port) => port.signalType == SignalType.audioPcm,
          ),
          destination.inputPorts.firstWhere(
            (port) => port.signalType == SignalType.audioPcm,
          ),
        );
        final encoded = controller.toJson();
        final legacy = <String, dynamic>{
          'isSessionRunning': true,
          'isRecording': true,
          'modules': encoded['modules'],
          'connections':
              (encoded['signalBus'] as Map<String, dynamic>)['connections'],
        };
        final restored = ModularRackHeadlessController();
        restored.loadTopologyFromJson(legacy);
        expect(restored.isSessionRunning, isTrue);
        expect(restored.isRecording, isTrue);
        expect(
          restored.activeModules.map((module) => module.moduleId),
          containsAll(['source', 'destination']),
        );
        expect(restored.activeConnections, hasLength(1));
        final count = restored.activeModules.length;
        restored.loadTopologyFromJsonString('[]');
        expect(restored.activeModules, hasLength(count));
        restored.dispose();
        controller.dispose();
      },
    );
  });
}
