import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/dj_loop_and_slip_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_phase_alignment.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_beat_jump_controls.dart';

void main() {
  test('calcula saltos en tiempo de pista y limita destinos', () {
    int jump(double delta) => DjLoopAndSlipEngine.computeBeatJumpPositionMs(
      currentPositionMs: 5000,
      beatDelta: delta,
      trackBpm: 120,
      durationMs: 10000,
    );
    expect(jump(1), 5500);
    expect(jump(-4), 3000);
    expect(jump(8), 9000);
    expect(jump(16), 10000);
    expect(jump(-16), 0);
    expect(jump(double.nan), 5000);
  });

  test('ambos decks respetan rejilla, velocidad y reloj Slip', () {
    final dj = DjPerformanceOrchestrator();
    dj.setBeatGrid('A', const DjBeatGrid(bpm: 120, offsetMs: 100));
    dj.setPitchMultiplier('A', 1.5);
    dj.setQuantize('A', true);
    dj.seekDeckPlayback('A', 1120);
    dj.beatJump('A', 4);
    expect(dj.deckA.currentPositionMs, 3100);
    dj.toggleSlipMode('A');
    final slip = dj.deckA.slipPositionMs;
    dj.beatJump('A', -1);
    expect(dj.deckA.currentPositionMs, 2600);
    expect(dj.deckA.slipPositionMs, slip);
    dj.setQuantize('B', false);
    dj.setBeatGrid('B', const DjBeatGrid(bpm: 120));
    dj.seekDeckPlayback('B', 5000);
    dj.beatJump('B', -8);
    expect(dj.deckB.currentPositionMs, 1000);
  });

  testWidgets('cada deck elige su distancia y sentido', (tester) async {
    final jumps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DjBeatJumpControls(deckId: 'A', onJump: (n) => jumps.add('A:$n')),
              DjBeatJumpControls(deckId: 'B', onJump: (n) => jumps.add('B:$n')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('deck_A_jump_beats')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('16').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deck_A_jump_back_btn')));
    await tester.tap(find.byKey(const Key('deck_B_jump_fwd_btn')));
    expect(jumps, ['A:-16.0', 'B:4.0']);
  });

  test('saltos enteros preservan sincronia de fase entre ambos decks', () {
    final dj = DjPerformanceOrchestrator();
    dj.setBeatGrid('A', const DjBeatGrid(bpm: 120, offsetMs: 100));
    dj.setBeatGrid('B', const DjBeatGrid(bpm: 120, offsetMs: 100));
    dj.togglePlay('A');
    dj.togglePlay('B');
    dj.seekDeckPlayback('A', 10100);
    dj.seekDeckPlayback('B', 10100);

    for (final delta in const [1.0, -4.0, 8.0, -16.0]) {
      dj.beatJump('A', delta);
      final phaseAfterA = DjPhaseAlignment.between(dj.deckA, dj.deckB);
      expect(phaseAfterA, isNotNull);
      expect(phaseAfterA!.isLocked, isTrue);

      dj.beatJump('B', delta);
      final phaseAfterB = DjPhaseAlignment.between(dj.deckA, dj.deckB);
      expect(phaseAfterB, isNotNull);
      expect(phaseAfterB!.isLocked, isTrue);
    }
  });

  test(
    'ViewModel aplica Beat Jump de +/- 1, 4, 8, 16 beats en ambos decks',
    () {
      final dj = DjPerformanceOrchestrator();
      final vm = DjConsoleViewModel(orchestrator: dj);
      addTearDown(vm.dispose);

      dj.setBeatGrid('A', const DjBeatGrid(bpm: 120));
      dj.setBeatGrid('B', const DjBeatGrid(bpm: 120));
      dj.seekDeckPlayback('A', 10000);
      dj.seekDeckPlayback('B', 10000);

      vm.beatJump('A', 1);
      expect(vm.deckA.currentPositionMs, 10500);
      vm.beatJump('A', -4);
      expect(vm.deckA.currentPositionMs, 8500);

      vm.beatJump('B', 8);
      expect(vm.deckB.currentPositionMs, 14000);
      vm.beatJump('B', -16);
      expect(vm.deckB.currentPositionMs, 6000);
    },
  );
}
