import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/native_sequencer_ffi.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_sample_accurate_sequencer.dart';
import 'package:tunner/features/sheet_music/domain/score_sequencer_adapter.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final idx = ((sorted.length - 1) * p).ceil().clamp(0, sorted.length - 1);
  return sorted[idx];
}

int? _findFirstOnsetSample(
  Float32List buffer,
  int startSearch,
  int endSearch, {
  double threshold = 1e-4,
}) {
  final lo = math.max(0, startSearch);
  final hi = math.min(buffer.length, endSearch);
  for (int i = lo; i < hi; i++) {
    if (buffer[i].abs() > threshold) {
      return i;
    }
  }
  return null;
}

void main() {
  group('A2-US-4.3 Native Sequencer Artifacts & Zero-Allocation Guarantees', () {
    test(
      'tunner_sequencer sources are registered in CMakeLists.txt and hook/build.dart',
      () {
        expect(File('native/engine/tunner_sequencer.h').existsSync(), isTrue);
        expect(File('native/engine/tunner_sequencer.c').existsSync(), isTrue);

        final cmakeContent = File(
          'native/engine/CMakeLists.txt',
        ).readAsStringSync();
        expect(cmakeContent, contains('tunner_sequencer.c'));
        expect(cmakeContent, contains('tunner_sequencer.h'));

        final hookContent = File('hook/build.dart').readAsStringSync();
        expect(hookContent, contains('native/engine/tunner_sequencer.c'));
      },
    );

    test(
      'sequencer real-time process_block path contains zero dynamic allocations or mutexes',
      () {
        final cSource = File(
          'native/engine/tunner_sequencer_render.c',
        ).readAsStringSync();

        final rtIdx = cSource.indexOf(
          'void tunner_sequencer_process_with_gain_state(',
        );
        expect(rtIdx, greaterThan(-1));
        final rtSection = cSource.substring(rtIdx);

        expect(rtSection.contains('malloc('), isFalse);
        expect(rtSection.contains('calloc('), isFalse);
        expect(rtSection.contains('realloc('), isFalse);
        expect(rtSection.contains('free('), isFalse);
        expect(rtSection.contains('pthread_mutex_lock'), isFalse);
      },
    );
  });

  group('A2-US-4.3 Metronome Graph Source & Continuous Phase Double BPM', () {
    test(
      'metronome operates as miniaudio graph source and switches 120.0 -> 137.5 BPM without phase reset or clicks',
      () {
        const sampleRate = 48000;
        const blockSize = 128;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockSize,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), equals(0));

        final seq = NativeSequencerFfi.attach(
          engine,
          metronomeTrackIndex: 1,
          scoreTrackIndex: 0,
        );
        addTearDown(seq.dispose);

        expect(seq.isAvailable, isTrue);
        expect(engine.setTrackGainDb(1, 0.0, rampMs: 0.0), equals(0));
        expect(engine.setTrackPan(1, -1.0, rampMs: 0.0), equals(0));
        expect(engine.setBusPan(0, -1.0, rampMs: 0.0), equals(0));

        expect(seq.setMeter(4, 4), equals(0));
        expect(seq.setMetronomeEnabled(true), equals(0));
        expect(seq.setScoreEnabled(false), equals(0));
        expect(seq.setBpm(120.0), equals(0));
        expect(seq.play(), equals(0));

        final outL = Float32List(blockSize);
        final outR = Float32List(blockSize);
        final allAudio = <double>[];
        final beatSamples = <int>[];

        // Phase 1: Render 0.75s at 120.0 BPM (36000 samples = 1.5 beats).
        // Beats should occur at sample 0 and sample 24000; at 36000 phase is ~0.5.
        const blocksPhase1 = 36000 ~/ blockSize; // 281 blocks = 35968 samples
        for (int b = 0; b < blocksPhase1; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          allAudio.addAll(outL);
          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.metronomeBeat ||
                evt.type == SequencerEventType.metronomeDownbeat) {
              beatSamples.add(evt.samplePosition);
            }
          }
        }

        final snapMid = seq.readSnapshot();
        expect(snapMid.currentBpm, closeTo(120.0, 1e-6));
        expect(snapMid.beatPhase, closeTo(0.4986, 0.02));
        expect(beatSamples.length, equals(2));
        expect(beatSamples[0], equals(0));
        expect((beatSamples[1] - 24000).abs(), lessThanOrEqualTo(1));

        // Change BPM mid-beat from 120.0 -> 137.5 BPM!
        final sampleAtChange = snapMid.samplePosition;
        final phaseBeforeChange = snapMid.beatPhase;
        expect(seq.setBpm(137.5), equals(0));

        // Render 1 more block and confirm phase was NOT reset to 0.0
        expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        allAudio.addAll(outL);
        for (final evt in seq.drainEmittedEvents()) {
          if (evt.type == SequencerEventType.metronomeBeat ||
              evt.type == SequencerEventType.metronomeDownbeat) {
            beatSamples.add(evt.samplePosition);
          }
        }

        final snapAfterChange = seq.readSnapshot();
        expect(snapAfterChange.currentBpm, closeTo(137.5, 1e-6));
        expect(
          snapAfterChange.beatPhase,
          greaterThan(phaseBeforeChange),
          reason: 'Phase must continue forward smoothly without resetting to 0',
        );
        expect(
          beatSamples.length,
          equals(2),
          reason: 'No spurious beat should fire immediately on BPM change',
        );

        // Render another 2.0 seconds (96000 samples) at 137.5 BPM
        const blocksPhase2 = 96000 ~/ blockSize;
        for (int b = 0; b < blocksPhase2; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          allAudio.addAll(outL);
          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.metronomeBeat ||
                evt.type == SequencerEventType.metronomeDownbeat) {
              beatSamples.add(evt.samplePosition);
            }
          }
        }

        // Verify next beat landed at the exact remaining fractional beat at 137.5 BPM
        final expectedRemainingSamples =
            ((1.0 - phaseBeforeChange) * 60.0 * sampleRate) / 137.5;
        final expectedThirdBeat = sampleAtChange + expectedRemainingSamples;
        expect(beatSamples.length, greaterThanOrEqualTo(6));
        expect(
          (beatSamples[2] - expectedThirdBeat).abs(),
          lessThanOrEqualTo(2),
        );

        // Subsequent intervals must match 48000 * 60 / 137.5 = 20945.4545 samples
        const expectedPeriod1375 = (60.0 * sampleRate) / 137.5;
        for (int i = 3; i < beatSamples.length; i++) {
          final delta = beatSamples[i] - beatSamples[i - 1];
          expect(
            (delta - expectedPeriod1375).abs(),
            lessThanOrEqualTo(1.5),
            reason: 'Interval $i drifted from 137.5 BPM period',
          );
        }

        // Verify no digital click/discontinuity at the BPM change boundary
        final changeSampleIdx = sampleAtChange;
        for (int s = changeSampleIdx - 4; s < changeSampleIdx + 128; s++) {
          final step = (allAudio[s] - allAudio[s - 1]).abs();
          expect(
            step,
            lessThan(0.05),
            reason: 'Discontinuity detected around BPM change at sample $s',
          );
        }

        // Verify graph routing: muting metronome track silences master output
        expect(engine.setTrackMute(1, true), equals(0));
        for (int b = 0; b < 30; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        }
        final mutedMeters = engine.readMeters();
        expect(mutedMeters.masterPeakL, closeTo(0.0, 1e-6));
      },
    );
  });

  group('A2-US-4.3 Score Sequencer with TempoMap & Unified Transport', () {
    test(
      'sequences HierarchicalScore with TempoMap step & linear tempo changes sample-accurately',
      () {
        const sampleRate = 48000;
        const blockSize = 128;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockSize,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), equals(0));

        final seq = NativeSequencerFfi.attach(
          engine,
          metronomeTrackIndex: 1,
          scoreTrackIndex: 0,
        );
        addTearDown(seq.dispose);

        // TempoMap:
        // [0..1920): 120.0 BPM constant (2 beats = 1.0s = 48000 samples)
        // [1920..3840): linear ramp 120.0 -> 240.0 BPM
        // [3840..): 240.0 BPM constant
        final tempoMap = theory.TempoMap.fromEvents([
          theory.TempoEvent(
            tick: 0,
            bpm: 120.0,
            curve: theory.TempoCurveType.step,
          ),
          theory.TempoEvent(
            tick: 1920,
            bpm: 120.0,
            curve: theory.TempoCurveType.linear,
          ),
          theory.TempoEvent(
            tick: 3840,
            bpm: 240.0,
            curve: theory.TempoCurveType.step,
          ),
        ]);

        // Measure 0 (4/4 in PPQ 960): notes at ticks 0, 960, 1920, 2880
        // Measure 1 (4/4 in PPQ 960): note at tick 0 of measure 1 (abs tick 3840)
        final score = HierarchicalScore(
          title: 'TempoMap Test',
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          tempoMap: tempoMap,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 480,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 960,
                  durationTicks: 480,
                  noteName: 'Mi4',
                ),
                HierarchicalNote.note(
                  startTick: 1920,
                  durationTicks: 480,
                  noteName: 'Sol4',
                ),
                HierarchicalNote.note(
                  startTick: 2880,
                  durationTicks: 480,
                  noteName: 'Do5',
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 960,
                  noteName: 'La4',
                ),
              ],
            ),
          ],
        );

        expect(ScoreSequencerAdapter.loadScore(seq, score), equals(0));
        expect(seq.setMetronomeEnabled(true), equals(0));
        expect(seq.setScoreEnabled(true), equals(0));
        expect(seq.play(), equals(0));

        final totalSamplesToRender =
            ((tempoMap.ticksToMs(4800) / 1000.0) * sampleRate).ceil() + 1024;
        final outL = Float32List(blockSize);
        final outR = Float32List(blockSize);
        final noteOns = <SequencerEmittedEvent>[];
        final beats = <SequencerEmittedEvent>[];

        double maxScorePeak = 0.0;
        for (int s = 0; s < totalSamplesToRender; s += blockSize) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          final m = engine.readMeters();
          if (m.trackPeaks[0] > maxScorePeak) {
            maxScorePeak = m.trackPeaks[0];
          }
          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.noteOn) {
              noteOns.add(evt);
            } else if (evt.type == SequencerEventType.metronomeBeat ||
                evt.type == SequencerEventType.metronomeDownbeat) {
              beats.add(evt);
            }
          }
        }

        expect(maxScorePeak, greaterThan(0.1));
        expect(noteOns.length, equals(5));
        expect(beats.length, greaterThanOrEqualTo(5));

        // Verify each noteOn matches exact TempoMap logarithmic integral within <= 2 samples
        final expectedTicks = [0, 960, 1920, 2880, 3840];
        final expectedMidi = [60, 64, 67, 72, 69];
        for (int i = 0; i < expectedTicks.length; i++) {
          final idealSample =
              (tempoMap.ticksToMs(expectedTicks[i]) / 1000.0) * sampleRate;
          expect(noteOns[i].tick, equals(expectedTicks[i]));
          expect(noteOns[i].midiNote, equals(expectedMidi[i]));
          expect(
            (noteOns[i].samplePosition - idealSample).abs(),
            lessThanOrEqualTo(2.0),
            reason:
                'Note $i at tick ${expectedTicks[i]} missed TempoMap sample position',
          );
          // Metronome beat and noteOn at the exact same tick must fire on the exact same sample!
          expect(beats[i].samplePosition, equals(noteOns[i].samplePosition));
        }
      },
    );

    test(
      'unified transport supports play, pause, seek and sample-accurate loop without drift',
      () {
        const sampleRate = 48000;
        const blockSize = 128;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockSize,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), equals(0));

        final seq = NativeSequencerFfi.attach(engine);
        addTearDown(seq.dispose);

        expect(seq.setTempoMap(theory.TempoMap.constant(120.0)), equals(0));
        expect(seq.setMeter(4, 4), equals(0));
        expect(
          seq.setScoreNotes([
            const SequencerNoteEvent(
              startTick: 0,
              durationTicks: 480,
              midiNote: 60,
            ),
            const SequencerNoteEvent(
              startTick: 1920,
              durationTicks: 480,
              midiNote: 67,
            ),
          ], totalTicks: 3840),
          equals(0),
        );
        expect(seq.setMetronomeEnabled(true), equals(0));
        expect(seq.setScoreEnabled(true), equals(0));

        final outL = Float32List(blockSize);
        final outR = Float32List(blockSize);

        // 1. Play 0.25s (12000 samples = 480 ticks) then Pause
        expect(seq.play(), equals(0));
        for (int b = 0; b < 93; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        }
        seq.drainEmittedEvents();
        expect(seq.pause(), equals(0));

        // Render blocks while paused: tick must freeze and audio must fade to silence cleanly
        expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        final pausedSnap = seq.readSnapshot();
        expect(pausedSnap.state, equals(SequencerTransportState.paused));
        final pausedTick = pausedSnap.currentTick;
        final pausedSample = pausedSnap.samplePosition;

        for (int b = 0; b < 20; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        }
        final stillPausedSnap = seq.readSnapshot();
        expect(stillPausedSnap.currentTick, equals(pausedTick));
        expect(stillPausedSnap.samplePosition, equals(pausedSample));
        expect(outL[blockSize - 1].abs(), lessThan(1e-5));

        // 2. Resume play and verify next beat arrives at sample 24000 (no lost or duplicate beat)
        expect(seq.play(), equals(0));
        final resumedBeats = <int>[];
        for (int b = 0; b < 120; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.metronomeBeat ||
                evt.type == SequencerEventType.metronomeDownbeat) {
              resumedBeats.add(evt.samplePosition);
            }
          }
        }
        expect(resumedBeats.first, equals(24000));

        // 3. Seek directly to tick 1920 (sample 48000) and verify MIDI 67 fires immediately
        expect(seq.seekToTick(1920), equals(0));
        expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        final seekSnap = seq.readSnapshot();
        expect(seekSnap.currentBeat, equals(2));
        final seekEvents = seq.drainEmittedEvents();
        expect(
          seekEvents.any(
            (e) => e.type == SequencerEventType.noteOn && e.midiNote == 67,
          ),
          isTrue,
        );
        expect(
          seekEvents.any(
            (e) =>
                e.type == SequencerEventType.metronomeBeat &&
                e.samplePosition == 48000,
          ),
          isTrue,
        );

        // 4. Sample-accurate Loop [0 .. 3840) (1 measure = 96000 samples at 120 BPM)
        expect(seq.stop(), equals(0));
        expect(
          seq.setLoop(enabled: true, startTick: 0, endTick: 3840),
          equals(0),
        );
        expect(seq.play(), equals(0));

        final loopWraps = <int>[];
        final downbeats = <int>[];
        // Render 3.25 measures = 312000 samples
        const totalLoopBlocks = 312000 ~/ blockSize;
        for (int b = 0; b < totalLoopBlocks; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.loopWrap) {
              loopWraps.add(evt.samplePosition);
            } else if (evt.type == SequencerEventType.metronomeDownbeat) {
              downbeats.add(evt.samplePosition);
            }
          }
        }

        expect(loopWraps.length, equals(3));
        expect(loopWraps[0], equals(96000));
        expect(loopWraps[1], equals(192000));
        expect(loopWraps[2], equals(288000));
        expect(downbeats.length, equals(4));
        expect(downbeats, equals([0, 96000, 192000, 288000]));
      },
    );
  });

  group('Spike 004: Deterministic Jitter Verification (p99 <= 1.0 ms)', () {
    test(
      'p99 jitter across >= 120 events at 137.5 BPM with blockSize 512 is <= 1.0 ms (<= 48 samples at 48 kHz)',
      () {
        const sampleRate = 48000;
        // Intentionally large block size (512 = 10.67 ms) + non-divisible BPM (137.5)
        // to prove true sample-accurate scheduling rather than block-boundary quantization.
        const blockSize = 512;
        const bpm = 137.5;

        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockSize,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), equals(0));

        final seq = NativeSequencerFfi.attach(
          engine,
          metronomeTrackIndex: 1,
          scoreTrackIndex: 0,
        );
        addTearDown(seq.dispose);

        expect(engine.setTrackPan(1, -1.0, rampMs: 0.0), equals(0));
        expect(engine.setTrackPan(0, 1.0, rampMs: 0.0), equals(0));
        expect(engine.setBusPan(0, 0.0, rampMs: 0.0), equals(0));

        expect(seq.setTempoMap(theory.TempoMap.constant(bpm)), equals(0));
        expect(seq.setMeter(4, 4), equals(0));

        // Load 64 quarter-note events (ticks 0, 960, ..., 63 * 960)
        final scoreNotes = List<SequencerNoteEvent>.generate(
          64,
          (i) => SequencerNoteEvent(
            startTick: i * theory.ppq,
            durationTicks: 240,
            midiNote: 60 + (i % 12),
          ),
        );
        expect(
          seq.setScoreNotes(scoreNotes, totalTicks: 64 * theory.ppq),
          equals(0),
        );
        expect(seq.setMetronomeEnabled(true), equals(0));
        expect(seq.setScoreEnabled(true), equals(0));
        expect(seq.play(), equals(0));

        // 64 beats at 137.5 BPM = ~27.93 seconds = ~1,340,510 samples
        const totalSamplesNeeded = 1360000;
        final numBlocks = (totalSamplesNeeded / blockSize).ceil();
        final outL = Float32List(blockSize);
        final outR = Float32List(blockSize);

        // Record first 16 blocks' PCM on L channel to cross-check real acoustic onset sample
        final pcmLeftCheck = Float32List(blockSize * 100);
        int pcmOffset = 0;

        final jittersSamples = <double>[];
        final beatOnsetJittersPcm = <double>[];
        int beatEventIdx = 0;

        for (int b = 0; b < numBlocks; b++) {
          expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
          if (pcmOffset + blockSize <= pcmLeftCheck.length) {
            pcmLeftCheck.setRange(pcmOffset, pcmOffset + blockSize, outL);
            pcmOffset += blockSize;
          }

          for (final evt in seq.drainEmittedEvents()) {
            if (evt.type == SequencerEventType.metronomeBeat ||
                evt.type == SequencerEventType.metronomeDownbeat) {
              final idealSample = (beatEventIdx * 60.0 * sampleRate) / bpm;
              final errSamples = (evt.samplePosition - idealSample).abs();
              jittersSamples.add(errSamples);

              // Also check actual PCM waveform onset in left channel (for first 2 beats inside pcmLeftCheck)
              if (beatEventIdx < 2 &&
                  evt.samplePosition + 32 < pcmLeftCheck.length) {
                final onset = _findFirstOnsetSample(
                  pcmLeftCheck,
                  math.max(0, evt.samplePosition - 4),
                  evt.samplePosition + 16,
                  threshold: 1e-4,
                );
                expect(onset, isNotNull);
                beatOnsetJittersPcm.add((onset! - idealSample).abs());
              }
              beatEventIdx++;
            } else if (evt.type == SequencerEventType.noteOn) {
              final idealSample =
                  ((evt.tick / theory.ppq) * 60.0 * sampleRate) / bpm;
              jittersSamples.add((evt.samplePosition - idealSample).abs());
            }
          }
        }

        expect(jittersSamples.length, greaterThanOrEqualTo(120));
        jittersSamples.sort();

        final p99Samples = _percentile(jittersSamples, 0.99);
        final p99Ms = (p99Samples / sampleRate) * 1000.0;
        final maxSamples = jittersSamples.last;

        // Spike 004 acceptance: p99 <= 1.0 ms (<= 48 samples at 48 kHz)
        // Sample-accurate engine must achieve <= 1.0 sample (<= 0.021 ms)
        expect(p99Samples, lessThanOrEqualTo(48.0));
        expect(p99Ms, lessThanOrEqualTo(1.0));
        expect(p99Samples, lessThanOrEqualTo(1.5));
        expect(maxSamples, lessThanOrEqualTo(2.0));

        for (final pcmErr in beatOnsetJittersPcm) {
          expect(pcmErr, lessThanOrEqualTo(3.0));
        }
      },
    );
  });
}
