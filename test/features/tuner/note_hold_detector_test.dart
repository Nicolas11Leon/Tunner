import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/note_hold_detector.dart';

void main() {
  test('confirms only after 600 ms within one cent', () {
    final detector = NoteHoldDetector();
    bool sample(int ms, double cents) => detector.observe(
      note: 'La4',
      cents: cents,
      elapsed: Duration(milliseconds: ms),
    );
    expect(sample(0, -1), isFalse);
    expect(sample(300, 1), isFalse);
    expect(sample(600, 0), isFalse);
    expect(sample(601, 0), isTrue);
    expect(sample(602, 1.01), isFalse);
    expect(detector.isLocked, isFalse);
  });

  test('resets on note change, invalid signal, time reversal and gaps', () {
    final detector = NoteHoldDetector();
    bool sample(String note, int ms, [double cents = 0]) => detector.observe(
      note: note,
      cents: cents,
      elapsed: Duration(milliseconds: ms),
    );
    sample('La4', 0);
    sample('La4', 300);
    expect(sample('La4', 601), isTrue);
    expect(sample('Si4', 602), isFalse);
    sample('Si4', 900);
    expect(sample('Si4', 1300), isFalse);
    expect(sample('Si4', 1200), isFalse);
    expect(sample('--', 1201), isFalse);
    expect(sample('La4', 1202, double.nan), isFalse);
    expect(detector.isLocked, isFalse);
  });
}
