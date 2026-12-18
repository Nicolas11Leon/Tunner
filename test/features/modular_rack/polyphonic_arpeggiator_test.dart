import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/polyphonic_arpeggiator.dart';

void main() {
  group('PolyphonicArpeggiator (MODULAR-04)', () {
    test('generates Up, Down, Up-Down, and multi-octave sequences', () {
      final arp = PolyphonicArpeggiator(
        pattern: ArpeggiatorPattern.up,
        octaves: 2,
      );
      arp.noteOn(60);
      arp.noteOn(64);
      arp.noteOn(67);

      final upSteps = List.generate(6, (_) => arp.nextStep());
      expect(upSteps, [60, 64, 67, 72, 76, 79]);

      arp.pattern = ArpeggiatorPattern.down;
      arp.octaves = 1;
      expect(arp.buildSequence(), [67, 64, 60]);

      arp.pattern = ArpeggiatorPattern.upDown;
      expect(arp.buildSequence(), [60, 64, 67, 64]);

      arp.pattern = ArpeggiatorPattern.random;
      final randNote = arp.nextStep();
      expect([60, 64, 67].contains(randNote), isTrue);
    });
  });
}
