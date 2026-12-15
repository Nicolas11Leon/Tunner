import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/pitch_history_buffer.dart';

void main() {
  test('retains ten seconds and bounds memory', () {
    final history = PitchHistoryBuffer();
    for (var i = 0; i < 1000; i++) {
      history.record(
        time: Duration(milliseconds: i * 34),
        note: 'La4',
        cents: i.toDouble(),
      );
    }
    expect(
      history.samples.length,
      lessThanOrEqualTo(PitchHistoryBuffer.maxSamples),
    );
    expect(history.latestTime, const Duration(milliseconds: 33966));
    expect(
      history.samples.first.time,
      greaterThanOrEqualTo(const Duration(milliseconds: 23966)),
    );
  });

  test('represents silence and resets on time reversal', () {
    final history = PitchHistoryBuffer();
    history.record(time: const Duration(seconds: 1), note: 'La4', cents: 2);
    history.record(
      time: const Duration(seconds: 2),
      note: 'La4',
      cents: double.nan,
    );
    expect(history.samples.last.note, isNull);
    expect(history.samples.last.cents, isNull);
    history.record(time: Duration.zero, note: 'Si4', cents: -3);
    expect(history.samples.length, 1);
    expect(history.samples.single.note, 'Si4');
    history.clear();
    expect(history.latestTime, isNull);
  });
}
