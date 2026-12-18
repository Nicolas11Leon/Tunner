import 'dart:async';
import 'dart:math' as math;
import '../../domain/dj_fader_law.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_jog_wheel_physics.dart';
import '../../domain/dj_keymap_profile_entity.dart';
import '../../domain/dj_skin_zone_entity.dart';
import 'dj_vm_context.dart';
import 'dj_vm_mixer_fx_controller.dart';

class DjVmDeckTransportController {
  final DjVmContext ctx;
  final DjVmMixerFxController mixerFx;

  const DjVmDeckTransportController(this.ctx, this.mixerFx);

  void setDeckVolume(String deckId, double volume) {
    ctx.orchestrator.setDeckVolume(deckId, volume);
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Seeks deck playback to a target position in milliseconds.
  void seekDeck(String deckId, int positionMs) {
    ctx.orchestrator.seekDeckPlayback(deckId, positionMs);
    unawaited(
      ctx.deckAudioPlayer.seekDeck(deckId, Duration(milliseconds: positionMs)),
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setJogMode(DjJogMode mode) {
    if (ctx.jogMode == mode) return;
    ctx.jogMode = mode;
    ctx.jogStateA.reset();
    ctx.jogStateB.reset();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setJogTorque(double torque) {
    final clamped = DjJogWheelPhysics.clampTorque(torque);
    if (ctx.jogTorque == clamped) return;
    ctx.jogTorque = clamped;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setJogSensitivity(double sensitivity) {
    final clamped = DjJogWheelPhysics.clampSensitivity(sensitivity);
    if (ctx.jogSensitivity == clamped) return;
    ctx.jogSensitivity = clamped;
    final persist = ctx.onJogSensitivityChanged;
    if (persist != null) {
      unawaited(persist(clamped));
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void beginJogTouch(String deckId) {
    final normalized = ctx.normalizeDeckId(deckId);
    final isDeckA = normalized == 'A';
    final deck = isDeckA ? ctx.deckA : ctx.deckB;
    final state = ctx.jogStateFor(normalized);
    DjJogWheelPhysics.beginTouch(
      state,
      mode: ctx.jogMode,
      isPlaying: deck.isPlaying,
    );
    if (state.heldPlaybackOnTouch) {
      unawaited(ctx.deckAudioPlayer.pauseDeck(normalized));
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void endJogTouch(String deckId, {double angularVelocity = 0.0}) {
    final normalized = ctx.normalizeDeckId(deckId);
    final isDeckA = normalized == 'A';
    final deck = isDeckA ? ctx.deckA : ctx.deckB;
    final state = ctx.jogStateFor(normalized);
    final wasHolding = state.heldPlaybackOnTouch;

    DjJogWheelPhysics.endTouch(
      state,
      releaseAngularVelocityRadPerSec: angularVelocity,
      mode: ctx.jogMode,
      sensitivity: ctx.jogSensitivity,
    );

    if (wasHolding && deck.isPlaying) {
      unawaited(ctx.deckAudioPlayer.playDeck(normalized));
    }
    if (!state.isCoasting) {
      ctx.syncDeckPlaybackRate(normalized);
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void beginScratch(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    if (id == 'A') {
      ctx.scratchTimerA?.cancel();
    } else {
      ctx.scratchTimerB?.cancel();
    }
    ctx.orchestrator.beginScratch(id);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void endScratch(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    final isDeckA = id == 'A';
    if (isDeckA) {
      ctx.scratchTimerA?.cancel();
      ctx.scratchTimerA = null;
    } else {
      ctx.scratchTimerB?.cancel();
      ctx.scratchTimerB = null;
    }
    final before = isDeckA ? ctx.deckA : ctx.deckB;
    final shouldSnap = before.isSlipModeActive;
    ctx.orchestrator.endScratch(id);
    final updated = isDeckA ? ctx.deckA : ctx.deckB;
    unawaited(
      ctx.deckAudioPlayer.setDeckPlaybackRate(id, updated.pitchMultiplier),
    );
    if (shouldSnap) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          id,
          Duration(milliseconds: updated.currentPositionMs),
        ),
      );
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void scratchDeck(String deckId, double deltaRadians) {
    final scaledDelta = DjJogWheelPhysics.scaleDelta(
      deltaRadians,
      sensitivity: ctx.jogSensitivity,
    );
    applyJogDelta(deckId, scaledDelta);
  }

  /// Applies an already-scaled angular displacement [deltaRadians] to [deckId],
  /// updating platter angle, track position (nudge or scrub), and playback rate.
  void applyJogDelta(String deckId, double deltaRadians) {
    final normalized = ctx.normalizeDeckId(deckId);
    final isDeckA = normalized == 'A';

    // 1. Desplazamiento angular visual continuo
    if (isDeckA) {
      ctx.rotationAngleA += deltaRadians;
    } else {
      ctx.rotationAngleB += deltaRadians;
    }

    // 2. Rebobinado / Avance temporal: Nudge fino en micropulsos (<=0.6 rad) y Scrub continuo en giros
    var deck = isDeckA ? ctx.deckA : ctx.deckB;
    if (!deck.isScratching) {
      ctx.orchestrator.beginScratch(normalized);
      deck = isDeckA ? ctx.deckA : ctx.deckB;
    }
    if (deltaRadians.abs() <= DjJogWheelPhysics.nudgeThresholdRadians) {
      ctx.orchestrator.executeAction(
        deltaRadians > 0
            ? (isDeckA
                  ? DjAction.deckANudgeForward
                  : DjAction.deckBNudgeForward)
            : (isDeckA
                  ? DjAction.deckANudgeBackward
                  : DjAction.deckBNudgeBackward),
      );
    } else {
      final scrubMs = (deltaRadians * DjJogWheelPhysics.scrubMsPerRadian)
          .round();
      final newPos = (deck.currentPositionMs + scrubMs).clamp(
        0,
        deck.durationMs,
      );
      ctx.orchestrator.seekDeckPlayback(normalized, newPos);
    }

    final updatedDeck = isDeckA ? ctx.deckA : ctx.deckB;
    unawaited(
      ctx.deckAudioPlayer.seekDeck(
        normalized,
        Duration(milliseconds: updatedDeck.currentPositionMs),
      ),
    );

    // 3. Modulación táctil de velocidad de reproducción (scrub / pitch-bend)
    final scrubRate = DjJogWheelPhysics.computePlaybackRate(
      basePitchMultiplier: deck.pitchMultiplier,
      deltaRadians: deltaRadians,
      mode: ctx.jogMode,
      isPlaying: deck.isPlaying,
    );
    unawaited(ctx.deckAudioPlayer.setDeckPlaybackRate(normalized, scrubRate));

    if (isDeckA) {
      ctx.scratchTimerA?.cancel();
      ctx.scratchTimerA = Timer(const Duration(milliseconds: 140), () {
        if (!ctx.isDisposed && !ctx.jogStateA.isCoasting) {
          endScratch('A');
        }
      });
    } else {
      ctx.scratchTimerB?.cancel();
      ctx.scratchTimerB = Timer(const Duration(milliseconds: 140), () {
        if (!ctx.isDisposed && !ctx.jogStateB.isCoasting) {
          endScratch('B');
        }
      });
    }

    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Rebobina rápidamente la pista de forma suave e intuitiva (por defecto 5 segundos).
  void rewindDeck(String deckId, {int milliseconds = 5000}) {
    final deck = deckId.toUpperCase() == 'A' ? ctx.deckA : ctx.deckB;
    final newPos = (deck.currentPositionMs - milliseconds).clamp(
      0,
      deck.durationMs,
    );
    seekDeck(deckId, newPos);
    if (deckId.toUpperCase() == 'A') {
      ctx.rotationAngleA -= 1.8;
    } else {
      ctx.rotationAngleB -= 1.8;
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Avanza rápidamente la pista de forma suave e intuitiva (por defecto 5 segundos).
  void fastForwardDeck(String deckId, {int milliseconds = 5000}) {
    final deck = deckId.toUpperCase() == 'A' ? ctx.deckA : ctx.deckB;
    final newPos = (deck.currentPositionMs + milliseconds).clamp(
      0,
      deck.durationMs,
    );
    seekDeck(deckId, newPos);
    if (deckId.toUpperCase() == 'A') {
      ctx.rotationAngleA += 1.8;
    } else {
      ctx.rotationAngleB += 1.8;
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Salta instantáneamente al inicio de la pista (00:00).
  void jumpToStart(String deckId) {
    seekDeck(deckId, 0);
    if (deckId.toUpperCase() == 'A') {
      ctx.rotationAngleA = 0.0;
    } else {
      ctx.rotationAngleB = 0.0;
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Ajusta el volumen de un deck de forma incremental (+ / - delta) para control por botones táctiles o scroll.
  void adjustDeckVolume(String deckId, double delta) {
    final deck = deckId.toUpperCase() == 'A' ? ctx.deckA : ctx.deckB;
    final newVol = (deck.volume + delta).clamp(0.0, 1.0);
    setDeckVolume(deckId, newVol);
  }

  /// Devuelve el nivel de fader formateado en decibelios para el deck indicado.
  String formatDeckVolumeDb(String deckId) {
    final deck = ctx.normalizeDeckId(deckId) == 'A' ? ctx.deckA : ctx.deckB;
    return DjFaderLaw.formatDb(deck.volumeDb);
  }

  Future<void> bindKey(String keyLabel, DjAction action) async {
    final updated = ctx.orchestrator.keymapProfile.bindKey(keyLabel, action);
    ctx.orchestrator.setKeymapProfile(updated);
    await ctx.persistenceService.saveProfile(updated);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  Future<void> resetKeymapToDefault() async {
    await ctx.persistenceService.resetToDefault();
    final def = DjKeymapProfileEntity.defaultErgonomic();
    ctx.orchestrator.setKeymapProfile(def);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Retorna el valor acustico o visual normalizado [0.0, 1.0] asociado a una zona del hardware.
  double getControlValue(DjSkinZoneEntity zone) {
    final lowerId = zone.id.toLowerCase();
    final deckId = zone.deckId?.toLowerCase();
    final isDeckB =
        deckId == 'deckb' ||
        deckId == 'b' ||
        lowerId.contains('_b_') ||
        lowerId.contains('_b');
    final deck = isDeckB ? ctx.deckB : ctx.deckA;
    final fx = isDeckB ? ctx.fxB : ctx.fxA;

    switch (zone.controlType) {
      case DjControlType.jogWheel:
        final rawAngle = isDeckB ? ctx.rotationAngleB : ctx.rotationAngleA;
        return ((rawAngle % (2.0 * math.pi)) / (2.0 * math.pi)).clamp(0.0, 1.0);

      case DjControlType.fader:
        if (lowerId.contains('ctx.crossfader') ||
            zone.action == DjAction.crossfaderCenter) {
          // Bipolar [-1.0, 1.0] -> [0.0, 1.0]
          return ((ctx.crossfader.position + 1.0) / 2.0).clamp(0.0, 1.0);
        }
        if (lowerId.contains('pitch') ||
            lowerId.contains('tempo') ||
            zone.action == DjAction.deckAPitchUp ||
            zone.action == DjAction.deckBPitchUp) {
          // pitchMultiplier [0.84, 1.16], 1.0 -> 0.5
          return ((deck.pitchMultiplier - 0.84) / (1.16 - 0.84)).clamp(
            0.0,
            1.0,
          );
        }
        // Channel fader
        return deck.volume.clamp(0.0, 1.0);

      case DjControlType.knob:
        if (lowerId.contains('filter') ||
            zone.action == DjAction.deckAFilterSweepRight ||
            zone.action == DjAction.deckBFilterSweepRight ||
            zone.action == DjAction.deckAFilterReset ||
            zone.action == DjAction.deckBFilterReset) {
          // Bipolar filter [-1.0, 1.0] -> [0.0, 1.0]
          return ((fx.filterPosition + 1.0) / 2.0).clamp(0.0, 1.0);
        }
        if (lowerId.contains('high') ||
            lowerId.contains('_hi') ||
            zone.action == DjAction.deckAKillHigh ||
            zone.action == DjAction.deckBKillHigh) {
          return (deck.effectiveGainHigh / 1.5).clamp(0.0, 1.0);
        }
        if (lowerId.contains('mid') ||
            zone.action == DjAction.deckAKillMid ||
            zone.action == DjAction.deckBKillMid) {
          return (deck.effectiveGainMid / 1.5).clamp(0.0, 1.0);
        }
        if (lowerId.contains('low') ||
            zone.action == DjAction.deckAKillLow ||
            zone.action == DjAction.deckBKillLow) {
          return (deck.effectiveGainLow / 1.5).clamp(0.0, 1.0);
        }
        if (lowerId.contains('master') ||
            zone.action == DjAction.masterVolumeUp) {
          return ctx.masterVolume.clamp(0.0, 1.0);
        }
        return 0.5;

      case DjControlType.pad:
      case DjControlType.button:
        return 1.0;
    }
  }

  /// Modifica de forma continua y suave un parametro analogico (fader, knob o jog wheel).
  void updateContinuousControl(DjSkinZoneEntity zone, double delta) {
    final lowerId = zone.id.toLowerCase();
    final deckId = zone.deckId?.toLowerCase();
    final isDeckB =
        deckId == 'deckb' ||
        deckId == 'b' ||
        lowerId.contains('_b_') ||
        lowerId.contains('_b');
    final targetDeck = isDeckB ? 'B' : 'A';
    final deck = isDeckB ? ctx.deckB : ctx.deckA;
    final fx = isDeckB ? ctx.fxB : ctx.fxA;

    switch (zone.controlType) {
      case DjControlType.jogWheel:
        scratchDeck(targetDeck, delta * 2.0);
        break;

      case DjControlType.fader:
        if (lowerId.contains('ctx.crossfader') ||
            zone.action == DjAction.crossfaderCenter) {
          final nextPos = (ctx.crossfader.position + (delta * 2.0)).clamp(
            -1.0,
            1.0,
          );
          mixerFx.setCrossfaderPosition(nextPos);
        } else if (lowerId.contains('pitch') ||
            lowerId.contains('tempo') ||
            zone.action == DjAction.deckAPitchUp ||
            zone.action == DjAction.deckBPitchUp) {
          mixerFx.adjustPitch(targetDeck, -delta * 0.32);
        } else {
          // Channel fader: subir arrastrando hacia arriba (-delta)
          final newVol = (deck.volume - delta).clamp(0.0, 1.0);
          setDeckVolume(targetDeck, newVol);
        }
        break;

      case DjControlType.knob:
        if (lowerId.contains('filter') ||
            zone.action == DjAction.deckAFilterSweepRight ||
            zone.action == DjAction.deckBFilterSweepRight ||
            zone.action == DjAction.deckAFilterReset ||
            zone.action == DjAction.deckBFilterReset) {
          final nextFilter = (fx.filterPosition - (delta * 2.0)).clamp(
            -1.0,
            1.0,
          );
          mixerFx.setChannelFilter(targetDeck, nextFilter);
        } else if (lowerId.contains('high') ||
            lowerId.contains('_hi') ||
            zone.action == DjAction.deckAKillHigh ||
            zone.action == DjAction.deckBKillHigh) {
          final nextGain = (deck.gainHigh - (delta * 1.5)).clamp(0.0, 1.5);
          mixerFx.setEqGains(targetDeck, high: nextGain);
        } else if (lowerId.contains('mid') ||
            zone.action == DjAction.deckAKillMid ||
            zone.action == DjAction.deckBKillMid) {
          final nextGain = (deck.gainMid - (delta * 1.5)).clamp(0.0, 1.5);
          mixerFx.setEqGains(targetDeck, mid: nextGain);
        } else if (lowerId.contains('low') ||
            zone.action == DjAction.deckAKillLow ||
            zone.action == DjAction.deckBKillLow) {
          final nextGain = (deck.gainLow - (delta * 1.5)).clamp(0.0, 1.5);
          mixerFx.setEqGains(targetDeck, low: nextGain);
        } else if (lowerId.contains('master') ||
            zone.action == DjAction.masterVolumeUp) {
          final nextVol = (ctx.masterVolume - delta).clamp(0.0, 1.0);
          mixerFx.setMasterVolume(nextVol);
        }
        break;

      case DjControlType.pad:
      case DjControlType.button:
        break;
    }
  }
}
