import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_phase_alignment.dart';

void main() {
  const a = DjDeckEntity(deckId: 'A', bpm: 120, isPlaying: true);
  const b = DjDeckEntity(deckId: 'B', bpm: 120, isPlaying: true);

  test('signed phase wraps and converts to audible time', () {
    final ahead = DjPhaseAlignment.between(
      a,
      b.copyWith(currentPositionMs: 100, pitchMultiplier: 2),
    )!;
    expect(ahead.differenceBeats, closeTo(0.2, 0.0001));
    expect(ahead.differenceMs, closeTo(50, 0.0001));
    final wrapped = DjPhaseAlignment.between(
      a,
      b.copyWith(currentPositionMs: 450),
    )!;
    expect(wrapped.differenceMs, closeTo(-50, 0.0001));
    expect(wrapped.isLocked, isFalse);
    expect(
      DjPhaseAlignment.between(a, b.copyWith(currentPositionMs: 480))!.isLocked,
      isTrue,
    );
    final offset = DjPhaseAlignment.between(
      a,
      b.copyWith(beatGridOffsetMs: 100),
    )!;
    expect(offset.differenceMs, closeTo(-100, 0.0001));
  });

  test('unavailable when stopped or invalid', () {
    expect(DjPhaseAlignment.between(a, b.copyWith(isPlaying: false)), isNull);
    expect(DjPhaseAlignment.between(a, b.copyWith(bpm: 0)), isNull);
    expect(DjPhaseAlignment.between(a, b.copyWith(pitchMultiplier: 0)), isNull);
  });
}
