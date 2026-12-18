import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../domain/dj_deck_entity.dart';
import 'dj_vm_context.dart';

class DjVmTickerTelemetryController {
  final DjVmContext ctx;

  const DjVmTickerTelemetryController(this.ctx);

  Future<void> initPersistenceAndKeyHandler() async {
    final profile = await ctx.persistenceService.loadActiveProfile();
    if (ctx.isDisposed) return;
    ctx.orchestrator.setKeymapProfile(profile);
    ctx.notifyListeners();
  }

  void startTicker() {
    // 30 Hz timer to advance jog wheel angle and playback progress deterministically
    ctx.playbackTicker = Timer.periodic(const Duration(milliseconds: 33), (_) {
      bool changed = false;
      if (ctx.deckA.isPlaying) {
        final prevPos = ctx.deckA.currentPositionMs;
        ctx.rotationAngleA += (ctx.deckA.effectiveBpm / 60.0) * 0.15;
        ctx.orchestrator.advanceDeckPlayback('A', 33);
        if (ctx.deckA.isLoopActive &&
            !ctx.nativeLoopRegions.contains('A') &&
            ctx.deckA.currentPositionMs < prevPos) {
          unawaited(
            ctx.deckAudioPlayer.seekDeck(
              'A',
              Duration(milliseconds: ctx.deckA.loopStartMs),
            ),
          );
        }
        changed = true;
      }
      if (ctx.deckB.isPlaying) {
        final prevPos = ctx.deckB.currentPositionMs;
        ctx.rotationAngleB += (ctx.deckB.effectiveBpm / 60.0) * 0.15;
        ctx.orchestrator.advanceDeckPlayback('B', 33);
        if (ctx.deckB.isLoopActive &&
            !ctx.nativeLoopRegions.contains('B') &&
            ctx.deckB.currentPositionMs < prevPos) {
          unawaited(
            ctx.deckAudioPlayer.seekDeck(
              'B',
              Duration(milliseconds: ctx.deckB.loopStartMs),
            ),
          );
        }
        changed = true;
      }
      if (ctx.orchestrator.automix.isActive) {
        ctx.orchestrator.advanceAutomix(33);
        ctx.syncAudioVolumes();
        changed = true;
      }

      // If recording is active (and not paused), capture real audio slice from active decks
      if (ctx.recorder.isActivelyRecording) {
        final sampleRate = ctx.audioProcessor.sampleRate;
        final sliceLength = (sampleRate * 0.033).round();
        final sliceA = Float32List(sliceLength);
        final sliceB = Float32List(sliceLength);

        if (ctx.deckA.isPlaying) {
          final samples =
              ctx.deckSamplesA ??
              (ctx.isExplicitDemoMode
                  ? ctx.audioProcessor.generateDemoGroove(
                      bpm: ctx.deckA.effectiveBpm,
                      frequencyHz: 55.0,
                      durationMs: 4000,
                    )
                  : Float32List(0));
          if (samples.isNotEmpty) {
            final maxStart = math.max(1, samples.length - sliceLength);
            final startSample =
                ((ctx.deckA.currentPositionMs / 1000.0) * sampleRate).round() %
                maxStart;
            for (
              int s = 0;
              s < sliceLength && (startSample + s) < samples.length;
              s++
            ) {
              sliceA[s] = samples[startSample + s];
            }
          }
        }

        if (ctx.deckB.isPlaying) {
          final samples =
              ctx.deckSamplesB ??
              (ctx.isExplicitDemoMode
                  ? ctx.audioProcessor.generateDemoGroove(
                      bpm: ctx.deckB.effectiveBpm,
                      frequencyHz: 65.4,
                      durationMs: 4000,
                    )
                  : Float32List(0));
          if (samples.isNotEmpty) {
            final maxStart = math.max(1, samples.length - sliceLength);
            final startSample =
                ((ctx.deckB.currentPositionMs / 1000.0) * sampleRate).round() %
                maxStart;
            for (
              int s = 0;
              s < sliceLength && (startSample + s) < samples.length;
              s++
            ) {
              sliceB[s] = samples[startSample + s];
            }
          }
        }

        final mixedChunk = ctx.audioProcessor.mixBuffers(
          bufferA: sliceA,
          bufferB: sliceB,
          gainA: ctx.orchestrator.deckAGain,
          gainB: ctx.orchestrator.deckBGain,
          eqLowA: ctx.deckA.isKillLow ? 0.0 : ctx.deckA.gainLow,
          eqMidA: ctx.deckA.isKillMid ? 0.0 : ctx.deckA.gainMid,
          eqHighA: ctx.deckA.isKillHigh ? 0.0 : ctx.deckA.gainHigh,
          eqLowB: ctx.deckB.isKillLow ? 0.0 : ctx.deckB.gainLow,
          eqMidB: ctx.deckB.isKillMid ? 0.0 : ctx.deckB.gainMid,
          eqHighB: ctx.deckB.isKillHigh ? 0.0 : ctx.deckB.gainHigh,
          stemsA: ctx.deckA.stems,
          stemsB: ctx.deckB.stems,
          filterA: ctx.fxA.filterPosition,
          filterB: ctx.fxB.filterPosition,
          delayActiveA: ctx.fxA.isDelayActive,
          delaySamplesA: ctx.fxA.calculateDelaySamples(
            bpm: ctx.deckA.effectiveBpm,
            sampleRate: sampleRate,
          ),
          delayFeedbackA: ctx.fxA.delayFeedback,
          delayDryWetA: ctx.fxA.delayDryWet,
          delayActiveB: ctx.fxB.isDelayActive,
          delaySamplesB: ctx.fxB.calculateDelaySamples(
            bpm: ctx.deckB.effectiveBpm,
            sampleRate: sampleRate,
          ),
          delayFeedbackB: ctx.fxB.delayFeedback,
          delayDryWetB: ctx.fxB.delayDryWet,
          reverbSendA: ctx.fxA.reverbSend,
          reverbSendB: ctx.fxB.reverbSend,
        );

        ctx.orchestrator.appendRecordingChunk(
          mixedChunk,
          DateTime.now().millisecondsSinceEpoch,
        );
        changed = true;
      }

      if (changed && !ctx.isDisposed) {
        publishTelemetrySnapshot();
      }
    });
  }

  double computeBeatPhase(DjDeckEntity deck) {
    final beatMs = 60000.0 / deck.effectiveBpm.clamp(20.0, 300.0);
    return (deck.currentPositionMs % beatMs) / beatMs;
  }

  void publishTelemetrySnapshot() {
    if (ctx.isDisposed || !ctx.isUiTelemetryVisible) return;
    ctx.telemetryNotifier.value = (
      vuA: ctx.getVuLevel('A'),
      vuB: ctx.getVuLevel('B'),
      phaseA: computeBeatPhase(ctx.deckA),
      phaseB: computeBeatPhase(ctx.deckB),
    );
  }
}
