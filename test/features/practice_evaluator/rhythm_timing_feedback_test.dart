import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/practice_evaluator/domain/rhythm_timing_feedback.dart';

void main() {
  test('clasifica adelanto, retraso y tolerancia', () {
    RhythmTimingFeedback? at(double ms) => RhythmTimingFeedback.nearest(
      positionMs: ms,
      msPerTick: 125,
      onsetTicks: [0, 4, 8],
    );
    expect(at(420)?.deltaMs, -80);
    expect(at(420)?.isOnTime, isTrue);
    expect(at(390)?.deltaMs, -110);
    expect(at(390)?.isOnTime, isFalse);
    expect(at(610)?.deltaMs, 110);
    expect(at(2000), isNull);
    expect(
      RhythmTimingFeedback.nearest(
        positionMs: 0,
        msPerTick: 0,
        onsetTicks: [0],
      ),
      isNull,
    );
  });

  test('no repite ataques sostenidos y detecta pausas o cambios', () {
    final tracker = RhythmOnsetTracker();
    expect(tracker.observe('C4', 0), isTrue);
    expect(tracker.observe('C4', 50000), isFalse);
    expect(tracker.observe('C4', 170000), isTrue);
    expect(tracker.observe('D4', 180000), isTrue);
    expect(tracker.observe('--', 190000), isFalse);
    expect(tracker.observe('D4', 200000), isTrue);
  });
}
