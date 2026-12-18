import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_loop_and_slip_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_transition_sfx_synthesizer.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_parallel_waveform_painter.dart';
import 'package:tunner/features/dj_console/presentation/vector_jog_wheel.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_hot_cue_pad_grid.dart';

void main() {
  group('DjLoopAndSlipEngine.resolveSlipReleasePositionMs', () {
    test(
      'returns clamped slipPositionMs when active and current otherwise',
      () {
        expect(
          DjLoopAndSlipEngine.resolveSlipReleasePositionMs(
            isSlipModeActive: true,
            slipPositionMs: 12500,
            currentPositionMs: 4000,
            durationMs: 60000,
          ),
          12500,
        );
        expect(
          DjLoopAndSlipEngine.resolveSlipReleasePositionMs(
            isSlipModeActive: true,
            slipPositionMs: 90000,
            currentPositionMs: 4000,
            durationMs: 60000,
          ),
          60000,
        );
        expect(
          DjLoopAndSlipEngine.resolveSlipReleasePositionMs(
            isSlipModeActive: false,
            slipPositionMs: 12500,
            currentPositionMs: 4000,
            durationMs: 60000,
          ),
          4000,
        );
      },
    );
  });

  group('Slip Mode per Deck (Deck A and Deck B)', () {
    test('toggles and tracks ghost playhead independently on Deck A and B', () {
      final orch = DjPerformanceOrchestrator(
        deckA: const DjDeckEntity(
          deckId: 'A',
          bpm: 120,
          durationMs: 60000,
          isPlaying: true,
          currentPositionMs: 5000,
        ),
        deckB: const DjDeckEntity(
          deckId: 'B',
          bpm: 128,
          durationMs: 60000,
          isPlaying: true,
          currentPositionMs: 10000,
        ),
      );

      orch.toggleSlipMode('A');
      expect(orch.deckA.isSlipModeActive, isTrue);
      expect(orch.deckB.isSlipModeActive, isFalse);

      orch.engageAutoLoop('A', 2.0);
      orch.advanceDeckPlayback('A', 1500);
      orch.advanceDeckPlayback('B', 1500);

      expect(orch.deckA.slipPositionMs, 6500);
      expect(orch.deckA.currentPositionMs, lessThan(6000));
      expect(orch.deckB.currentPositionMs, 11500);
      expect(orch.deckB.slipPositionMs, 11500);

      orch.exitLoop('A');
      expect(orch.deckA.currentPositionMs, 6500);
      expect(orch.deckA.isSlipping, isFalse);
    });

    test('scratch preserves ghost playhead and snaps back on release', () {
      final orch = DjPerformanceOrchestrator(
        deckB: const DjDeckEntity(
          deckId: 'B',
          bpm: 120,
          durationMs: 60000,
          isPlaying: true,
          currentPositionMs: 8000,
        ),
      );

      orch.toggleSlipMode('B');
      orch.beginScratch('B');
      expect(orch.deckB.isScratching, isTrue);

      orch.seekDeckPlayback('B', 3000);
      orch.advanceDeckPlayback('B', 1000);

      expect(orch.deckB.currentPositionMs, 3000);
      expect(orch.deckB.slipPositionMs, 9000);
      expect(orch.deckB.isSlipping, isTrue);

      orch.endScratch('B');
      expect(orch.deckB.isScratching, isFalse);
      expect(orch.deckB.currentPositionMs, 9000);
      expect(orch.deckB.isSlipping, isFalse);
    });

    test('scratch without Slip Mode keeps scratched position on release', () {
      final orch = DjPerformanceOrchestrator(
        deckA: const DjDeckEntity(
          deckId: 'A',
          bpm: 120,
          durationMs: 60000,
          isPlaying: true,
          currentPositionMs: 8000,
        ),
      );

      orch.beginScratch('A');
      orch.seekDeckPlayback('A', 3000);
      orch.advanceDeckPlayback('A', 1000);
      orch.endScratch('A');

      expect(orch.deckA.isScratching, isFalse);
      expect(orch.deckA.currentPositionMs, 3000);
    });

    test('hot-cue hold keeps ghost playhead advancing and snaps back', () {
      final orch = DjPerformanceOrchestrator(
        deckA: const DjDeckEntity(
          deckId: 'A',
          bpm: 120,
          durationMs: 60000,
          isPlaying: true,
          currentPositionMs: 12000,
          hotCues: {1: 2000},
        ),
      );

      orch.toggleSlipMode('A');
      orch.beginHotCueHold('A', 1);
      expect(orch.deckA.currentPositionMs, 2000);
      expect(orch.deckA.slipPositionMs, 12000);

      orch.advanceDeckPlayback('A', 800);
      expect(orch.deckA.currentPositionMs, 2800);
      expect(orch.deckA.slipPositionMs, 12800);

      orch.endHotCueHold('A', 1);
      expect(orch.deckA.currentPositionMs, 12800);
      expect(orch.deckA.isPlaying, isTrue);
    });

    test('hot-cue hold from paused deck restores paused state on release', () {
      final orch = DjPerformanceOrchestrator(
        deckB: const DjDeckEntity(
          deckId: 'B',
          bpm: 120,
          durationMs: 60000,
          isPlaying: false,
          currentPositionMs: 15000,
          hotCues: {2: 4000},
        ),
      );

      orch.toggleSlipMode('B');
      orch.beginHotCueHold('B', 2);
      expect(orch.deckB.isPlaying, isTrue);
      expect(orch.deckB.currentPositionMs, 4000);

      orch.advanceDeckPlayback('B', 500);
      orch.endHotCueHold('B', 2);
      expect(orch.deckB.currentPositionMs, 15500);
      expect(orch.deckB.isPlaying, isFalse);
    });
  });

  group('DjConsoleViewModel Slip Mode integration', () {
    test('endScratch seeks audio player back to slipPositionMs', () async {
      final player = MemoryDjDeckAudioPlayer();
      final vm = DjConsoleViewModel(deckAudioPlayer: player);
      addTearDown(vm.dispose);

      vm.orchestrator.loadTrack(
        'A',
        title: 'Slip Test',
        artist: 'Tunner',
        bpm: 120,
        durationMs: 60000,
      );
      vm.seekDeck('A', 10000);
      vm.togglePlay('A');
      vm.toggleSlipMode('A');

      vm.beginScratch('A');
      vm.scratchDeck('A', -2.0);
      expect(vm.deckA.currentPositionMs, lessThan(10000));

      vm.orchestrator.advanceDeckPlayback('A', 500);
      final expectedSlip = vm.deckA.slipPositionMs;

      vm.endScratch('A');
      expect(vm.deckA.currentPositionMs, expectedSlip);
      expect(player.positionA.inMilliseconds, expectedSlip);
    });

    test('auto-release timer snaps back after wheel scratch', () async {
      final player = MemoryDjDeckAudioPlayer();
      final vm = DjConsoleViewModel(deckAudioPlayer: player);
      addTearDown(vm.dispose);

      vm.orchestrator.loadTrack(
        'B',
        title: 'Slip Wheel',
        artist: 'Tunner',
        bpm: 120,
        durationMs: 60000,
      );
      vm.seekDeck('B', 10000);
      vm.toggleSlipMode('B');
      vm.scratchDeck('B', -1.5);
      expect(vm.deckB.currentPositionMs, lessThan(10000));

      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(vm.deckB.isScratching, isFalse);
      expect(vm.deckB.currentPositionMs, 10000);
    });
  });

  group('Slip Mode UI rendering & gestures', () {
    testWidgets('VectorJogWheel fires scratch start/end and paints slip ring', (
      tester,
    ) async {
      var started = false;
      var ended = false;
      var deltas = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VectorJogWheel(
                deckLabel: 'A',
                accentColor: Colors.cyan,
                isPlaying: true,
                rotationAngle: 0.5,
                isSlipModeActive: true,
                slipRotationAngle: 1.5,
                onScratchStart: () => started = true,
                onScratch: (_) => deltas++,
                onScratchEnd: () => ended = true,
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(VectorJogWheel));
      final gesture = await tester.startGesture(center + const Offset(40, 0));
      await tester.pump();
      expect(started, isTrue);

      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      expect(deltas, greaterThan(0));

      await gesture.up();
      await tester.pump();
      expect(ended, isTrue);
    });

    testWidgets('DjHotCuePadGrid supports Slip Mode hold and release', (
      tester,
    ) async {
      int? heldSlot;
      int? releasedSlot;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DjHotCuePadGrid(
              deckId: 'A',
              deck: const DjDeckEntity(
                deckId: 'A',
                isSlipModeActive: true,
                hotCues: {1: 2000},
              ),
              accentColor: Colors.cyan,
              onTriggerHotCue: (_) {},
              onClearHotCue: (_) {},
              onBeginHotCueHold: (slot) => heldSlot = slot,
              onEndHotCueHold: (slot) => releasedSlot = slot,
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('deck_A_hotcue_0'))),
      );
      await tester.pump();
      expect(heldSlot, 1);

      await gesture.up();
      await tester.pump();
      expect(releasedSlot, 1);
    });

    testWidgets(
      'DjHotCuePadGrid supports keyboard hold and release in Slip Mode (TF-DJ02)',
      (tester) async {
        int? heldSlot;
        int? releasedSlot;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DjHotCuePadGrid(
                deckId: 'A',
                deck: const DjDeckEntity(
                  deckId: 'A',
                  isSlipModeActive: true,
                  hotCues: {1: 2000},
                ),
                accentColor: Colors.cyan,
                onTriggerHotCue: (_) {},
                onClearHotCue: (_) {},
                onBeginHotCueHold: (slot) => heldSlot = slot,
                onEndHotCueHold: (slot) => releasedSlot = slot,
              ),
            ),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(heldSlot, 1);
        expect(releasedSlot, isNull);

        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(releasedSlot, 1);
      },
    );

    testWidgets('DjParallelWaveformPainter renders ghost playhead cleanly', (
      tester,
    ) async {
      const deckA = DjDeckEntity(
        deckId: 'A',
        bpm: 120,
        durationMs: 60000,
        currentPositionMs: 10000,
        isSlipModeActive: true,
        slipPositionMs: 18000,
      );
      const deckB = DjDeckEntity(
        deckId: 'B',
        bpm: 124,
        durationMs: 60000,
        currentPositionMs: 20000,
      );
      final waveform = List.generate(
        64,
        (i) => SpectralWaveformBucket(
          lowEnergy: (math.sin(i * 0.2).abs() * 0.7) + 0.1,
          midEnergy: 0.4,
          highEnergy: 0.2,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 120,
              child: CustomPaint(
                painter: DjParallelWaveformPainter(
                  deckA: deckA,
                  deckB: deckB,
                  waveformA: waveform,
                  waveformB: waveform,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(CustomPaint), findsWidgets);
    });

    test(
      'Slip Mode keeps second held hot cue active when first pad is released (TF-DJ04)',
      () {
        final orchestrator = DjPerformanceOrchestrator(
          deckA: const DjDeckEntity(
            deckId: 'A',
            durationMs: 30000,
            currentPositionMs: 5000,
            isPlaying: false,
            isSlipModeActive: true,
            slipPositionMs: 5000,
            hotCues: {1: 1000, 2: 2000},
          ),
        );

        orchestrator.beginHotCueHold('A', 1);
        expect(orchestrator.deckA.currentPositionMs, 1000);
        expect(orchestrator.deckA.isPlaying, isTrue);

        orchestrator.beginHotCueHold('A', 2);
        expect(orchestrator.deckA.currentPositionMs, 2000);
        expect(orchestrator.deckA.isPlaying, isTrue);

        orchestrator.endHotCueHold('A', 1);
        expect(orchestrator.deckA.currentPositionMs, 2000);
        expect(orchestrator.deckA.isPlaying, isTrue);

        orchestrator.endHotCueHold('A', 2);
        expect(orchestrator.deckA.currentPositionMs, 5000);
        expect(orchestrator.deckA.isPlaying, isFalse);
      },
    );
  });
}
