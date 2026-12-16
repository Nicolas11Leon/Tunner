import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_sequencer_transport_port.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_clock_service.dart';

class _Transport implements ISequencerTransportPort {
  _Transport({this.isAvailable = true});

  @override
  final bool isAvailable;
  final calls = <String>[];

  @override
  int setBpm(double bpm) {
    calls.add('bpm:$bpm');
    return 0;
  }

  @override
  int setMeter(int numerator, int denominator) {
    calls.add('meter:$numerator/$denominator');
    return 0;
  }

  @override
  int play() {
    calls.add('play');
    return 0;
  }

  @override
  int pause() {
    calls.add('pause');
    return 0;
  }

  @override
  int stop() {
    calls.add('stop');
    return 0;
  }
}

void main() {
  test('syncs tempo, meter and transport through the injected port', () {
    final port = _Transport();
    final clock = StudioMasterClockService(nativeSequencer: port);
    clock.setBpm(140);
    clock.setMeter(3, 4);
    clock.startTransport();
    clock.pauseTransport();
    clock.stopTransport();
    expect(port.calls, [
      'bpm:120.0',
      'meter:4/4',
      'bpm:140.0',
      'meter:3/4',
      'play',
      'pause',
      'stop',
    ]);
    clock.dispose();
  });

  test('does not call an unavailable transport', () {
    final port = _Transport(isAvailable: false);
    final clock = StudioMasterClockService(nativeSequencer: port);
    clock.setBpm(140);
    clock.setMeter(3, 4);
    clock.startTransport();
    clock.pauseTransport();
    clock.stopTransport();
    expect(port.calls, isEmpty);
    clock.dispose();
  });
}
