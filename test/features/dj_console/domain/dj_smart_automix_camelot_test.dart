import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/dj_harmonic_camelot_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_smart_automix_engine.dart';

void main() {
  group('Camelot Wheel Harmonic Scoring & Selection', () {
    test('Scores all Camelot wheel relationships in expected hierarchy', () {
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '8A'),
        equals(1.0),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '9A'),
        equals(0.90),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('12A', '1A'),
        equals(0.90),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '8B'),
        equals(0.85),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '10A'),
        equals(0.75),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '3A'),
        equals(0.75),
      );
      expect(
        DjHarmonicCamelotEngine.compatibilityScore('8A', '2A'),
        equals(0.0),
      );

      expect(DjHarmonicCamelotEngine.isHarmonicMatch('8A', '8B'), isTrue);
      expect(DjHarmonicCamelotEngine.isHarmonicMatch('8A', '2A'), isFalse);
    });

    test('Ranks and selects best harmonic candidate from pool', () {
      final pool = <({String title, String key})>[
        (title: 'Clash', key: '2A'),
        (title: 'Boost', key: '10A'),
        (title: 'Relative', key: '8B'),
        (title: 'Step', key: '7A'),
        (title: 'Unison', key: '8A'),
      ];

      final ranked = DjHarmonicCamelotEngine.scoreAndSortCandidates(
        sourceCode: '8A',
        candidates: pool,
        keyOf: (c) => c.key,
      );

      expect(
        ranked.map((r) => r.item.title).toList(),
        equals(['Unison', 'Step', 'Relative', 'Boost', 'Clash']),
      );

      final best = DjHarmonicCamelotEngine.selectBestCandidate(
        sourceCode: '8A',
        candidates: pool.where((c) => c.title != 'Unison').toList(),
        keyOf: (c) => c.key,
      );
      expect(best?.item.title, equals('Step'));
      expect(best?.compatibility, equals(CamelotCompatibility.harmonicStep));

      final noHarmonic = DjHarmonicCamelotEngine.selectBestCandidate(
        sourceCode: '8A',
        candidates: [(title: 'OnlyClash', key: '2A')],
        keyOf: (c) => c.key,
        includeClashes: false,
      );
      expect(noHarmonic, isNull);
    });
  });

  group('DjSmartAutomixEngine Harmonic Transition & Fallback', () {
    test(
      'Uses harmonicBlend for compatible Camelot keys without pitch shift',
      () {
        final plan = DjSmartAutomixEngine.planTransition(
          outgoingCamelotKey: '8A',
          incomingCamelotKey: '9A',
          requestedDurationBars: 8,
        );

        expect(plan.compatibility, equals(CamelotCompatibility.harmonicStep));
        expect(plan.strategy, equals(AutomixTransitionStrategy.harmonicBlend));
        expect(plan.recommendedSemitoneShift, equals(0));
        expect(plan.effectiveDurationBars, equals(8));
        expect(plan.isHarmonic, isTrue);
      },
    );

    test(
      'Applies automatic pitch-shift alignment for small semitone clashes',
      () {
        // 8A (Am, root 9) vs 1A (Abm, root 8) -> clash on wheel, +1 semitone aligns 1A -> 8A
        final orch = DjPerformanceOrchestrator();
        orch.setDeckCamelotKey('A', '8A');
        orch.setDeckCamelotKey('B', '1A');
        expect(
          orch.harmonicCompatibility,
          equals(CamelotCompatibility.harmonicClash),
        );

        orch.startSmartAutomix(AutomixDirection.deckAToDeckB, durationBars: 8);

        expect(
          orch.automix.strategy,
          equals(AutomixTransitionStrategy.harmonicPitchAligned),
        );
        expect(orch.automix.appliedSemitoneShift, equals(1));
        expect(orch.deckB.pitchSemitonesShift, equals(1));
        expect(
          orch.harmonicCompatibility,
          equals(CamelotCompatibility.perfectUnison),
        );
      },
    );

    test(
      'Falls back to fast-cut nonHarmonicFallback when clash exceeds safe shift',
      () {
        // 8A (Am, root 9) vs 2A (Ebm, root 3) -> tritone (6 semitones > max 2)
        final engine = const DjSmartAutomixEngine().start(
          direction: AutomixDirection.deckAToDeckB,
          durationBars: 16,
          outgoingCamelotKey: '8A',
          incomingCamelotKey: '2A',
        );

        expect(
          engine.compatibility,
          equals(CamelotCompatibility.harmonicClash),
        );
        expect(
          engine.strategy,
          equals(AutomixTransitionStrategy.nonHarmonicFallback),
        );
        expect(engine.appliedSemitoneShift, equals(0));
        expect(engine.durationBars, equals(4));

        // Verify fast-center-cut crossfader curve minimizes overlap at 35% and 65%
        // At 120 BPM, 4 bars = 8000 ms. 35% = 2800 ms, 65% = 5200 ms.
        final at35 = engine.advance(elapsedMs: 2800, referenceBpm: 120.0);
        expect(at35.crossfaderPosition, closeTo(-0.70, 0.02));

        final at50 = engine.advance(elapsedMs: 4000, referenceBpm: 120.0);
        expect(at50.crossfaderPosition, closeTo(0.0, 0.02));

        final at65 = engine.advance(elapsedMs: 5200, referenceBpm: 120.0);
        expect(at65.crossfaderPosition, closeTo(0.70, 0.02));
      },
    );

    test('Falls back to nonHarmonicFallback when allowPitchAlign is false', () {
      final plan = DjSmartAutomixEngine.planTransition(
        outgoingCamelotKey: '8A',
        incomingCamelotKey: '1A',
        requestedDurationBars: 8,
        allowPitchAlign: false,
      );

      expect(
        plan.strategy,
        equals(AutomixTransitionStrategy.nonHarmonicFallback),
      );
      expect(plan.recommendedSemitoneShift, equals(0));
      expect(plan.effectiveDurationBars, equals(4));
      expect(plan.isHarmonic, isFalse);
    });
  });

  group('DjSmartAutomixEngine Phrase Sync & Tempo Ramp', () {
    test('Computes phrase boundaries and waits before starting crossfade', () {
      // 120 BPM -> 500ms/beat -> 2000ms/bar -> 16000ms per 8-bar phrase
      const grid = DjBeatGrid(bpm: 120.0, offsetMs: 0.0);
      expect(
        DjSmartAutomixEngine.computeNextPhraseBoundaryMs(
          beatGrid: grid,
          currentPositionMs: 10000,
          phraseBars: 8,
        ),
        equals(16000),
      );
      expect(
        DjSmartAutomixEngine.computePhraseWaitMs(
          beatGrid: grid,
          currentPositionMs: 10000,
          phraseBars: 8,
        ),
        equals(6000),
      );

      var engine = const DjSmartAutomixEngine().start(
        direction: AutomixDirection.deckAToDeckB,
        durationBars: 4,
        outgoingBeatGrid: grid,
        outgoingPositionMs: 10000,
        phraseBars: 8,
        alignToPhrase: true,
      );

      expect(engine.isWaitingForPhrase, isTrue);
      expect(engine.phraseWaitRemainingMs, equals(6000));
      expect(engine.progress, equals(0.0));

      // Advance 4000ms: still waiting 2000ms for phrase boundary
      engine = engine.advance(elapsedMs: 4000, referenceBpm: 120.0);
      expect(engine.isWaitingForPhrase, isTrue);
      expect(engine.phraseWaitRemainingMs, equals(2000));
      expect(engine.progress, equals(0.0));

      // Advance 6000ms: 2000ms finishes wait, remaining 4000ms = 50% of 4-bar (8000ms) transition
      engine = engine.advance(elapsedMs: 6000, referenceBpm: 120.0);
      expect(engine.isWaitingForPhrase, isFalse);
      expect(engine.phraseWaitRemainingMs, equals(0));
      expect(engine.progress, closeTo(0.5, 0.001));
    });

    test('Orchestrator aligns incoming cue to phrase and ramps tempo', () {
      final orch = DjPerformanceOrchestrator();
      orch.loadTrack(
        'A',
        title: 'Track A',
        artist: 'Artist A',
        bpm: 120.0,
        durationMs: 180000,
        camelotKey: '8A',
      );
      orch.loadTrack(
        'B',
        title: 'Track B',
        artist: 'Artist B',
        bpm: 126.0,
        durationMs: 180000,
        camelotKey: '9A',
      );
      // Place Deck B at an off-phrase cue (3000ms at 126 BPM)
      orch.seekDeckPlayback('B', 3000);

      orch.startSmartAutomix(
        AutomixDirection.deckAToDeckB,
        durationBars: 4,
        alignToPhrase: true,
        enableTempoRamp: true,
        phraseBars: 4,
      );

      // Deck B should have snapped forward to the next 4-bar phrase boundary
      final expectedBeatMsB = 60000.0 / 126.0;
      final expectedPhraseMsB = (16 * expectedBeatMsB).round();
      expect(orch.deckB.currentPositionMs, equals(expectedPhraseMsB));

      // At 50% of 4-bar transition (4000ms at 120 BPM), Deck A tempo ramps halfway 120 -> 126 (123 BPM)
      orch.advanceAutomix(4000);
      expect(orch.automix.progress, closeTo(0.5, 0.001));
      expect(orch.automix.currentTransitionBpm, closeTo(123.0, 0.05));
      expect(orch.deckA.effectiveBpm, closeTo(123.0, 0.05));

      // Complete transition -> Deck A reaches 126 BPM
      orch.advanceAutomix(4000);
      expect(orch.automix.isActive, isFalse);
      expect(orch.deckA.effectiveBpm, closeTo(126.0, 0.05));
    });
  });
}
