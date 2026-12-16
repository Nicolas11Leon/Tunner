import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_loop_and_slip_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_loop_region_port.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_loop_roll_controls.dart';

class _RegionPlayer extends MemoryDjDeckAudioPlayer
    implements IDjLoopRegionPlayer {
  final List<(String, int?, double?)> regions = [];
  @override
  bool setDeckLoopRegion(String deckId, int? startMs, double? endMs) {
    regions.add((deckId, startMs, endMs));
    return true;
  }
}

void main() {
  test('loop sizes cover 1/32 beat through 32 bars', () {
    expect(kSupportedLoopBeatFractions.first, 1 / 32);
    expect(kSupportedLoopBeatFractions.last, 128);
    expect(DjLoopAndSlipEngine.doubleBeats(64), 128);
    expect(DjLoopAndSlipEngine.doubleBeats(128), 128);
    expect(
      DjLoopAndSlipEngine.computeLoopDurationMs(beats: 128, effectiveBpm: 120),
      64000,
    );
    expect(
      DjLoopAndSlipEngine.computeLoopDurationMs(
        beats: 1 / 32,
        effectiveBpm: 240,
      ),
      8,
    );
  });

  test('roll restores the previous loop and slip state', () {
    final engine = DjPerformanceOrchestrator(
      deckA: const DjDeckEntity(
        deckId: 'A',
        bpm: 120,
        durationMs: 120000,
        isPlaying: true,
        currentPositionMs: 1000,
      ),
    );
    engine.engageAutoLoop('A', 4);
    final saved = engine.deckA;
    engine.toggleSlipMode('A');
    engine.engageAutoLoop('A', 0.25);
    engine.advanceDeckPlayback('A', 750);
    engine.restoreLoopRoll('A', saved, 750);
    expect(engine.deckA.isLoopActive, isTrue);
    expect(engine.deckA.isSlipModeActive, isFalse);
    expect(engine.deckA.loopBeats, 4);
    expect(engine.deckA.currentPositionMs, 1750);
  });

  testWidgets(
    'holding roll sets a native region and release restores playback',
    (tester) async {
      final player = _RegionPlayer();
      final vm = DjConsoleViewModel(deckAudioPlayer: player);
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DjLoopRollControls(viewModel: vm, deckId: 'A', beats: 4),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('deck_A_loop_roll'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(vm.isLoopRollActive('A'), isTrue);
      expect(player.regions.last.$2, isNotNull);
      await gesture.up();
      await tester.pump();
      expect(vm.isLoopRollActive('A'), isFalse);
      expect(player.regions.last.$2, isNull);
      expect(vm.deckA.isLoopActive, isFalse);
    },
  );
}
