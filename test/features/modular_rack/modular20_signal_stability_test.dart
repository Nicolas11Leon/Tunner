import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/atomic_signal_event.dart';
import 'package:tunner/features/modular_rack/domain/module_connection.dart';
import 'package:tunner/features/modular_rack/domain/port_id.dart';
import 'package:tunner/features/modular_rack/domain/signal_bus.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';

PortId _port(String owner, PortDirection direction) => PortId(
  id: direction == PortDirection.input ? 'in' : 'out',
  displayName: direction.name,
  signalType: SignalType.audioPcm,
  direction: direction,
  ownerModuleId: owner,
);

void main() {
  test(
    'three connections preserve bounded PCM and RMS across repeated blocks',
    () async {
      final bus = SignalBus();
      final a = _port('a', PortDirection.output);
      final bIn = _port('b', PortDirection.input);
      final bOut = _port('b', PortDirection.output);
      final cIn = _port('c', PortDirection.input);
      final cOut = _port('c', PortDirection.output);
      final dIn = _port('d', PortDirection.input);
      final connections = [
        ModuleConnection.pointToPoint(source: a, destination: bIn, gain: 0.5),
        ModuleConnection.pointToPoint(
          source: bOut,
          destination: cIn,
          gain: 0.75,
        ),
        ModuleConnection.pointToPoint(
          source: cOut,
          destination: dIn,
          gain: 0.8,
        ),
      ];
      for (final connection in connections) {
        bus.addConnection(connection);
      }
      expect(
        () => bus.addConnection(
          ModuleConnection.pointToPoint(
            source: _port('d', PortDirection.output),
            destination: _port('a', PortDirection.input),
          ),
        ),
        throwsArgumentError,
      );

      void forward(AudioPcmEvent event, PortId output) {
        bus.emitAtomicEvent(
          AudioPcmEvent(
            eventId: event.eventId,
            sourcePort: output,
            timestampMicros: event.timestampMicros,
            samples: event.samples,
            sampleRate: event.sampleRate,
            rmsLevel: event.rmsLevel,
          ),
        );
      }

      final bSub = bus
          .subscribe<AudioPcmEvent>(bIn)
          .listen((e) => forward(e, bOut));
      final cSub = bus
          .subscribe<AudioPcmEvent>(cIn)
          .listen((e) => forward(e, cOut));
      final received = <AudioPcmEvent>[];
      final done = Completer<void>();
      final dSub = bus.subscribe<AudioPcmEvent>(dIn).listen((e) {
        received.add(e);
        if (received.length == 128) done.complete();
      });
      final samples = List<double>.generate(
        64,
        (i) => 0.8 * math.sin(2 * math.pi * i / 64),
      );
      final rms = math.sqrt(
        samples.fold<double>(0, (sum, x) => sum + x * x) / samples.length,
      );
      for (var i = 0; i < 128; i++) {
        bus.emitAtomicEvent(
          AudioPcmEvent(
            eventId: 'block_$i',
            sourcePort: a,
            timestampMicros: i * 1000,
            samples: samples,
            sampleRate: 48000,
            rmsLevel: rms,
          ),
        );
      }
      await done.future.timeout(const Duration(seconds: 5));
      for (final event in received) {
        expect(event.rmsLevel, closeTo(rms * 0.3, 1e-10));
        for (var i = 0; i < samples.length; i++) {
          expect(event.samples[i], closeTo(samples[i] * 0.3, 1e-10));
          expect(event.samples[i].isFinite, isTrue);
        }
      }
      bus.updateConnection(connections.first.connectionId, isMuted: true);
      bus.emitAtomicEvent(
        AudioPcmEvent(
          eventId: 'muted',
          sourcePort: a,
          timestampMicros: 0,
          samples: samples,
          sampleRate: 48000,
          rmsLevel: rms,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received.length, 128);
      await bSub.cancel();
      await cSub.cancel();
      await dSub.cancel();
      bus.dispose();
    },
  );
}
