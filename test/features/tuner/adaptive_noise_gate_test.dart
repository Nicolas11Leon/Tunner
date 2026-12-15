import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/adaptive_noise_gate.dart';

void main() {
  test('tracks background while preserving confirmed tones', () {
    final gate = AdaptiveNoiseGate();
    for (var i = 0; i < 600; i++) {
      gate.process(rms: 0.025, tonal: false, elapsedSeconds: 0.02);
    }
    expect(gate.noiseFloor, greaterThan(0.02));
    expect(gate.openThreshold, greaterThan(0.04));
    expect(gate.isOpen, isFalse);
    final floor = gate.noiseFloor;
    for (var i = 0; i < 300; i++) {
      expect(gate.process(rms: 0.1, tonal: true, elapsedSeconds: 0.02), isTrue);
    }
    expect(gate.noiseFloor, floor);
  });

  test('hysteresis, invalid input and calibration reset', () {
    final gate = AdaptiveNoiseGate(minimum: 0.01);
    bool frame(double rms) =>
        gate.process(rms: rms, tonal: true, elapsedSeconds: 0.02);
    expect(frame(0.009), isFalse);
    expect(frame(0.011), isTrue);
    expect(frame(0.009), isTrue);
    expect(frame(0.007), isFalse);
    expect(frame(double.nan), isFalse);
    gate.reset(minimum: 0.02);
    expect(gate.openThreshold, closeTo(0.02, 1e-9));
    expect(gate.isOpen, isFalse);
  });

  test('single transient cannot raise floor by more than the time bound', () {
    final gate = AdaptiveNoiseGate();
    final floor = gate.noiseFloor;
    gate.process(rms: 1, tonal: false, elapsedSeconds: 0.02);
    expect(gate.noiseFloor, lessThan(floor * 1.02));
  });
}
