import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_quantize_button.dart';

class _RecordingPlayer extends MemoryDjDeckAudioPlayer {
  final seeks = <(String, Duration)>[];

  @override
  Future<void> seekDeck(String deckId, Duration position) async {
    seeks.add((deckId, position));
    await super.seekDeck(deckId, position);
  }
}

void main() {
  test('nearest beat respects origin and track boundaries', () {
    const grid = DjBeatGrid(bpm: 120, offsetMs: 125);
    expect(grid.nearestPositionMs(350, 2000), 125);
    expect(grid.nearestPositionMs(400, 2000), 625);
    expect(grid.nearestPositionMs(0, 2000), 125);
    expect(grid.nearestPositionMs(2000, 2000), 1625);
    expect(grid.nearestPositionMs(30, 50), 30);
    expect(const DjBeatGrid(bpm: 0).nearestPositionMs(30, 50), 30);
  });

  test('quantizes cue creation and playback without rewriting saved cues', () {
    final decks = DjPerformanceOrchestrator();
    decks.setBeatGrid('A', const DjBeatGrid(bpm: 120, offsetMs: 125));
    decks.seekDeckPlayback('A', 350);
    decks.triggerHotCue('A', 1);
    expect(decks.deckA.hotCues[1], 350);
    decks.setQuantize('A', true);
    decks.triggerHotCue('A', 1);
    expect(decks.deckA.currentPositionMs, 125);
    expect(decks.deckA.hotCues[1], 350);
    decks.seekDeckPlayback('A', 400);
    decks.triggerHotCue('A', 2);
    expect(decks.deckA.hotCues[2], 625);
    expect(decks.deckB.isQuantizeActive, isFalse);
    decks.loadTrack(
      'A',
      title: 'New',
      artist: 'Artist',
      bpm: 120,
      durationMs: 10000,
    );
    expect(decks.deckA.isQuantizeActive, isTrue);
  });

  test('loop starts on grid in track time even with pitch changed', () {
    final decks = DjPerformanceOrchestrator();
    decks.setBeatGrid('B', const DjBeatGrid(bpm: 120, offsetMs: 125));
    decks.setPitchMultiplier('B', 1.5);
    decks.setQuantize('B', true);
    decks.seekDeckPlayback('B', 350);
    decks.engageAutoLoop('B', 4);
    expect(decks.deckB.loopStartMs, 125);
    expect(decks.deckB.currentPositionMs, 125);
    expect(decks.deckB.loopEndMs, 2125);
    decks.halveLoop('B');
    expect(decks.deckB.loopEndMs, 1125);
    decks.doubleLoop('B');
    expect(decks.deckB.loopEndMs, 2125);
  });

  test(
    'loop and cue seeks reach the audio player from controls and hardware',
    () {
      final player = _RecordingPlayer();
      final vm = DjConsoleViewModel(deckAudioPlayer: player);
      addTearDown(vm.dispose);
      vm.setBeatGrid('A', const DjBeatGrid(bpm: 120, offsetMs: 125));
      vm.seekDeck('A', 350);
      vm.triggerHotCue('A', 1);
      vm.setQuantize('A', true);
      vm.triggerHotCue('A', 1);
      expect(player.seeks.last, ('A', const Duration(milliseconds: 125)));
      vm.seekDeck('A', 400);
      vm.toggleLoop('A');
      expect(player.seeks.last, ('A', const Duration(milliseconds: 625)));
      vm.toggleLoop('A');
      vm.seekDeck('A', 350);
      vm.executeAction(DjAction.deckALoopToggle);
      expect(player.seeks.last, ('A', const Duration(milliseconds: 125)));
    },
  );

  testWidgets('quantize control updates only its deck', (tester) async {
    final vm = DjConsoleViewModel();
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: vm,
            builder: (_, _) => DjQuantizeButton(viewModel: vm, deck: vm.deckB),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Quantize'));
    await tester.pump();
    expect(vm.deckB.isQuantizeActive, isTrue);
    expect(vm.deckA.isQuantizeActive, isFalse);
  });
}
