import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';

void main() {
  test('grid uses track time and preserves origin when scaled', () {
    const grid = DjBeatGrid(bpm: 120, offsetMs: 125);
    expect(grid.periodMs, 500);
    expect(grid.timeAtBeat(2), 1125);
    expect(grid.timeAtBeat(-1), -375);
    expect(grid.phaseAt(375), 0.5);
    expect(grid.phaseAt(0), 0.75);
    expect(grid.scaled(0.5).bpm, 60);
    expect(grid.scaled(2).offsetMs, 125);
  });

  test('rejects invalid tempo and origin', () {
    expect(const DjBeatGrid(bpm: 0).isValid, isFalse);
    expect(const DjBeatGrid(bpm: double.nan).isValid, isFalse);
    expect(const DjBeatGrid(bpm: 401).isValid, isFalse);
    expect(
      const DjBeatGrid(bpm: 120, offsetMs: double.infinity).isValid,
      isFalse,
    );
    expect(const DjBeatGrid(bpm: 120, offsetMs: 86400001).isValid, isFalse);
    expect(const DjBeatGrid(bpm: 20, offsetMs: -86400000).isValid, isTrue);
  });

  test('tap estimates median, anchors first tap and resets after pause', () {
    final taps = DjBeatGridTapTempo();
    expect(taps.tap(0, 100), isNull);
    expect(taps.tap(500, 600)!.bpm, 120);
    expect(taps.tap(1010, 1110)!.bpm, closeTo(60000 / 505, 0.001));
    final grid = taps.tap(1600, 1700)!;
    expect(grid.bpm, closeTo(60000 / 510, 0.001));
    expect(grid.offsetMs, 100);
    expect(taps.tap(4001, 0), isNull);
    expect(taps.tap(4501, 500)!.bpm, 120);
    expect(taps.tap(4501, 500), isNull);
  });

  test('editing affects only selected deck and resets on track load', () {
    final decks = DjPerformanceOrchestrator();
    final originalB = decks.deckB;
    decks.setBeatGrid('A', const DjBeatGrid(bpm: 95, offsetMs: 240));
    expect(decks.deckA.bpm, 95);
    expect(decks.deckA.beatGridOffsetMs, 240);
    expect(decks.deckA.pitchMultiplier, 1);
    expect(decks.deckB, same(originalB));
    decks.setBeatGrid('A', const DjBeatGrid(bpm: -1));
    decks.setBeatGrid('X', const DjBeatGrid(bpm: 130));
    expect(decks.deckA.bpm, 95);
    decks.loadTrack(
      'A',
      title: 'New',
      artist: 'Artist',
      bpm: 128,
      durationMs: 10000,
    );
    expect(decks.deckA.beatGridOffsetMs, 0);
  });
}
