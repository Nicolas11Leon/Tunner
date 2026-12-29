import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../../instrument/domain/procedural_instrument_synthesizer.dart';
import '../../domain/dj_hardware_catalog.dart';
import '../../domain/dj_transition_sfx_synthesizer.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_split_cue_matrix.dart';
import '../../domain/dj_keymap_profile_entity.dart';
import '../../domain/dj_sampler_bank_entity.dart';
import '../../domain/dj_skin_zone_entity.dart';
import '../../domain/dj_smart_automix_engine.dart';
import '../../domain/dj_stem_isolation_entity.dart';
import 'dj_vm_context.dart';
import 'dj_vm_mixer_fx_controller.dart';
import 'dj_vm_deck_transport_controller.dart';

class DjVmHardwareInputController {
  final DjVmContext ctx;
  final DjVmMixerFxController mixerFx;
  final DjVmDeckTransportController deckTransport;

  const DjVmHardwareInputController(this.ctx, this.mixerFx, this.deckTransport);

  void toggleShowKeyBadges([bool? val]) {
    ctx.showKeyBadges = val ?? !ctx.showKeyBadges;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setKeymapProfile(DjKeymapProfileEntity profile) {
    ctx.orchestrator.setKeymapProfile(profile);
    unawaited(ctx.persistenceService.saveProfile(profile));
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  bool handleKeyEvent(KeyEvent event) {
    return handleHardwareKeyEvent(event);
  }

  bool handleHardwareKeyEvent(KeyEvent event) {
    if (ctx.isDisposed || event is! KeyDownEvent) return false;
    final primaryFocus = FocusManager.instance.primaryFocus;
    if (primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return false;
    }

    final keyLabel = event.logicalKey.keyLabel.isNotEmpty
        ? event.logicalKey.keyLabel
        : event.logicalKey.debugName ?? '';

    if (ctx.isLearnModeActive) {
      ctx.inputService.handleInputDown(keyLabel);
      return true;
    }

    final action =
        ctx.orchestrator.keymapProfile.resolveAction(keyLabel) ??
        ctx.orchestrator.keymapProfile.keyBindings[keyLabel];
    if (action != null) {
      executeAction(action);
      return true;
    }
    return ctx.inputService.handleInputDown(keyLabel);
  }

  void handleCapturedInput(String inputToken) {
    ctx.lastCapturedInputToken = inputToken;
    if (ctx.selectedZoneForMapping != null) {
      // Bind input token to selected zone's action
      bindInputToZone(inputToken, ctx.selectedZoneForMapping!);
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void selectSkin(String skinId) {
    ctx.baseActiveSkin = DjHardwareCatalog.findById(skinId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleHardwareView() {
    ctx.isHardwareViewActive = !ctx.isHardwareViewActive;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleProWorkstation() {
    ctx.isProWorkstationActive = !ctx.isProWorkstationActive;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setStemGain(String deckId, DjStemType type, double gain) {
    ctx.orchestrator.setStemGain(deckId, type, gain);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleStem(String deckId, DjStemType type) {
    ctx.orchestrator.toggleStem(deckId, type);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void applyStemPreset(String deckId, String preset) {
    ctx.orchestrator.applyStemPreset(deckId, preset);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleKeyLock(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    ctx.orchestrator.toggleKeyLock(id);
    ctx.syncDeckPlaybackRate(id);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void syncKey(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    ctx.orchestrator.syncKey(id);
    ctx.syncDeckPlaybackRate(id);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setTrim(String deckId, double trim) {
    final id = ctx.normalizeDeckId(deckId);
    ctx.orchestrator.setTrim(id, trim);
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleLoop(String deckId) {
    final before = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final wasActive = before.isLoopActive;
    ctx.orchestrator.toggleLoop(deckId);
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final native = ctx.syncLoopRegion(deckId);
    if (!native &&
        ((!wasActive &&
                deck.isLoopActive &&
                deck.currentPositionMs != before.currentPositionMs) ||
            (wasActive && !deck.isLoopActive && deck.isSlipModeActive))) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          deckId,
          Duration(milliseconds: deck.currentPositionMs),
        ),
      );
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void halveLoop(String deckId) {
    ctx.orchestrator.halveLoop(deckId);
    if ((deckId == 'A' ? ctx.deckA : ctx.deckB).isLoopActive) {
      ctx.syncLoopRegion(deckId);
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void doubleLoop(String deckId) {
    ctx.orchestrator.doubleLoop(deckId);
    if ((deckId == 'A' ? ctx.deckA : ctx.deckB).isLoopActive) {
      ctx.syncLoopRegion(deckId);
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleSlipMode(String deckId) {
    ctx.orchestrator.toggleSlipMode(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void beginHotCueHold(String deckId, int slot) {
    final id = ctx.normalizeDeckId(deckId);
    final before = id == 'A' ? ctx.deckA : ctx.deckB;
    final wasSet = before.hotCues.containsKey(slot);
    ctx.orchestrator.beginHotCueHold(id, slot);
    final deck = id == 'A' ? ctx.deckA : ctx.deckB;
    if (!wasSet && deck.hotCues.containsKey(slot)) {
      ctx.persistHotCues?.call(id, slot);
    }
    if (wasSet) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          id,
          Duration(milliseconds: deck.currentPositionMs),
        ),
      );
      if (deck.isPlaying) {
        unawaited(ctx.deckAudioPlayer.playDeck(id));
      }
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void endHotCueHold(String deckId, int slot) {
    final id = ctx.normalizeDeckId(deckId);
    final before = id == 'A' ? ctx.deckA : ctx.deckB;
    ctx.orchestrator.endHotCueHold(id, slot);
    final deck = id == 'A' ? ctx.deckA : ctx.deckB;
    if (before.isSlipModeActive) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          id,
          Duration(milliseconds: deck.currentPositionMs),
        ),
      );
      if (!deck.isPlaying) {
        unawaited(ctx.deckAudioPlayer.pauseDeck(id));
      }
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setLoopBeats(String deckId, double beats) {
    ctx.orchestrator.setLoopBeats(deckId, beats);
    if ((deckId == 'A' ? ctx.deckA : ctx.deckB).isLoopActive) {
      ctx.syncLoopRegion(deckId);
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void beginLoopRoll(String deckId) {
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    if (ctx.loopRollSnapshots.containsKey(deckId) || deck.durationMs < 1) {
      return;
    }
    ctx.loopRollSnapshots[deckId] = deck;
    if (!deck.isSlipModeActive) ctx.orchestrator.toggleSlipMode(deckId);
    ctx.orchestrator.engageAutoLoop(deckId, deck.loopBeats);
    final active = deckId == 'A' ? ctx.deckA : ctx.deckB;
    if (!ctx.syncLoopRegion(deckId)) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          deckId,
          Duration(milliseconds: active.currentPositionMs),
        ),
      );
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void endLoopRoll(String deckId) {
    final saved = ctx.loopRollSnapshots.remove(deckId);
    if (saved == null) return;
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final origin = saved.isSlipModeActive
        ? saved.slipPositionMs
        : saved.currentPositionMs;
    ctx.orchestrator.restoreLoopRoll(
      deckId,
      saved,
      deck.slipPositionMs - origin,
    );
    final restored = deckId == 'A' ? ctx.deckA : ctx.deckB;
    if (!ctx.syncLoopRegion(deckId)) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          deckId,
          Duration(milliseconds: restored.currentPositionMs),
        ),
      );
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void beatJump(String deckId, double beats) {
    ctx.orchestrator.beatJump(deckId, beats);
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    unawaited(
      ctx.deckAudioPlayer.seekDeck(
        deckId,
        Duration(milliseconds: deck.currentPositionMs),
      ),
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void triggerSamplerPad(DjSamplerPadType pad) {
    ctx.orchestrator.triggerSamplerPad(pad);
    playSamplerPadSound(pad);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Carga y dispara un buffer PCM externo (por ejemplo, desde Media Vault)
  /// a través del banco de Sampler Pads de la Consola DJ.
  void triggerSamplerBuffer(
    Float32List audioSamples, {
    int sampleRate = 44100,
    DjSamplerPadType pad = DjSamplerPadType.stadiumImpact,
  }) {
    ctx.orchestrator.triggerSamplerPad(pad);
    ctx.lastSamplerBuffer = audioSamples;
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      audioSamples,
      sampleRate: sampleRate,
    );
    unawaited(
      ctx.audioSynthesizer.playPcmWav(
        wavBytes,
        volume: ctx.orchestrator.sampler.masterVolume,
      ),
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void playSamplerPadSound(DjSamplerPadType pad) {
    final buffer = DjTransitionSfxSynthesizer.generatePadBuffer(
      pad,
      sampleRate: ctx.audioProcessor.sampleRate,
    );
    ctx.lastSamplerBuffer = buffer;
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      buffer,
      sampleRate: ctx.audioProcessor.sampleRate,
    );
    unawaited(ctx.audioSynthesizer.playPcmWav(wavBytes, volume: 0.85));
  }

  void startSmartAutomix(AutomixDirection dir, {int durationBars = 8}) {
    ctx.orchestrator.startSmartAutomix(dir, durationBars: durationBars);
    ctx.syncAutomixDecks();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void cancelSmartAutomix() {
    ctx.orchestrator.cancelSmartAutomix();
    ctx.syncAutomixDecks();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleCueMonitor(String deckId) {
    ctx.orchestrator.toggleCueMonitor(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleSplitCue() {
    if (!ctx.supportsSplitCue) return;
    ctx.orchestrator.toggleSplitCue();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Genera un búfer estéreo Split-Cue en tiempo real (Izquierda: Cue Monitor PFL, Derecha: Master)
  /// utilizando la matriz de canales de preescucha.
  Float32List generateSplitCueChunk({
    required Float32List sliceA,
    required Float32List sliceB,
  }) {
    final masterMono = ctx.audioProcessor.mixBuffers(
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
      filterA: ctx.fxA.filterPosition,
      filterB: ctx.fxB.filterPosition,
    );

    final cueA = ctx.cueMonitor.cueDeckA ? sliceA : Float32List(sliceA.length);
    final cueB = ctx.cueMonitor.cueDeckB ? sliceB : Float32List(sliceB.length);
    final cueMono = ctx.audioProcessor.mixBuffers(
      bufferA: cueA,
      bufferB: cueB,
      gainA: 1.0,
      gainB: 1.0,
    );

    return DjSplitCueMatrix.encode(masterMono: masterMono, cueMono: cueMono);
  }

  /// Ejecuta una coreografía automatizada de 15 segundos para pruebas integrales de todos los subsistemas.
  void runShowcaseRoutine() {
    if (ctx.isShowcaseRunning) {
      cancelShowcaseRoutine();
      return;
    }
    ctx.isShowcaseRunning = true;
    ctx.showcaseStep = 0;
    ctx.notifyListeners();

    // t = 0s: Configurar Crossfader a Deck A y reproducir Deck A
    mixerFx.setCrossfaderPosition(-1.0);
    if (!ctx.deckA.isPlaying) mixerFx.togglePlay('A');

    ctx.showcaseTimer?.cancel();
    ctx.showcaseTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (ctx.isDisposed || !ctx.isShowcaseRunning) {
        timer.cancel();
        return;
      }
      ctx.showcaseStep++;

      switch (ctx.showcaseStep) {
        case 2:
          // Disparo de Riser
          triggerSamplerPad(DjSamplerPadType.whiteNoiseRiser);
          break;
        case 4:
          // Auto-Loop de 4 beats y disparo de Airhorn
          toggleLoop('A');
          triggerSamplerPad(DjSamplerPadType.clubAirhorn);
          break;
        case 6:
          // Sincronizar BPM y reproducir Deck B
          mixerFx.syncBpm('B');
          if (!ctx.deckB.isPlaying) mixerFx.togglePlay('B');
          break;
        case 8:
          // Salir del bucle en Deck A y mover ctx.crossfader suavemente
          if (ctx.deckA.isLoopActive) toggleLoop('A');
          mixerFx.setCrossfaderPosition(-0.5);
          break;
        case 10:
          // Mezcla en centro
          mixerFx.setCrossfaderPosition(0.0);
          break;
        case 12:
          // Beat jump en Deck B (+4 compases) y desplazar ctx.crossfader hacia B
          beatJump('B', 4.0);
          mixerFx.setCrossfaderPosition(0.5);
          break;
        case 14:
          // Transición total a Deck B y golpe de Sub Bass Drop
          mixerFx.setCrossfaderPosition(1.0);
          triggerSamplerPad(DjSamplerPadType.subBassDrop);
          break;
        case 15:
          // Fin del showcase
          cancelShowcaseRoutine();
          break;
      }
    });
  }

  /// Cancela la rutina de demostración y limpia temporizadores asociados.
  void cancelShowcaseRoutine() {
    ctx.showcaseTimer?.cancel();
    ctx.showcaseTimer = null;
    ctx.isShowcaseRunning = false;
    ctx.showcaseStep = 0;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleLearnMode() {
    ctx.isLearnModeActive = !ctx.isLearnModeActive;
    ctx.inputService.setLearnMode(ctx.isLearnModeActive);
    if (!ctx.isLearnModeActive) {
      ctx.selectedZoneForMapping = null;
      ctx.lastCapturedInputToken = null;
    }
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void selectZoneForMapping(DjSkinZoneEntity? zone) {
    ctx.selectedZoneForMapping = zone;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void bindInputToZone(String inputToken, DjSkinZoneEntity zone) {
    ctx.inputService.bindInput(inputToken, zone.action);
    // Also bind in traditional keymap if applicable
    unawaited(deckTransport.bindKey(inputToken, zone.action));
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void injectGamepadInput(String token, {bool isDown = true}) {
    ctx.inputService.injectGamepadButton(token, isDown: isDown);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void executeAction(DjAction action) {
    if (action == DjAction.toggleSplitCue && !ctx.supportsSplitCue) return;
    ctx.triggerMomentaryPulse(action);
    final hotCueDeck = DjHotCueActions.deck(action);
    final slot = DjHotCueActions.slot(action);
    final wasSet = hotCueDeck == null
        ? false
        : (hotCueDeck == 'A' ? ctx.deckA : ctx.deckB).hotCues.containsKey(slot);
    final wasMixing = ctx.automix.isActive;
    ctx.orchestrator.executeAction(action);
    // Una acción puede empezar o cancelar la mezcla automática.
    if (wasMixing != ctx.automix.isActive) ctx.syncAutomixDecks();
    if (hotCueDeck != null && !wasSet) {
      ctx.persistHotCues?.call(hotCueDeck, slot!);
    }
    if (action == DjAction.deckAPlayPause) {
      if (ctx.deckA.isPlaying) {
        unawaited(ctx.deckAudioPlayer.playDeck('A'));
      } else {
        unawaited(ctx.deckAudioPlayer.pauseDeck('A'));
      }
    } else if (action == DjAction.deckBPlayPause) {
      if (ctx.deckB.isPlaying) {
        unawaited(ctx.deckAudioPlayer.playDeck('B'));
      } else {
        unawaited(ctx.deckAudioPlayer.pauseDeck('B'));
      }
    } else if (action == DjAction.deckACue) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          'A',
          Duration(milliseconds: ctx.deckA.cuePositionMs),
        ),
      );
      if (!ctx.deckA.isPlaying) unawaited(ctx.deckAudioPlayer.pauseDeck('A'));
    } else if (action == DjAction.deckBCue) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          'B',
          Duration(milliseconds: ctx.deckB.cuePositionMs),
        ),
      );
      if (!ctx.deckB.isPlaying) unawaited(ctx.deckAudioPlayer.pauseDeck('B'));
    } else if (action == DjAction.deckALoopToggle ||
        action == DjAction.deckBLoopToggle) {
      final id = action == DjAction.deckALoopToggle ? 'A' : 'B';
      final deck = id == 'A' ? ctx.deckA : ctx.deckB;
      final native = ctx.syncLoopRegion(id);
      if (!native && (deck.isQuantizeActive || deck.isSlipModeActive)) {
        unawaited(
          ctx.deckAudioPlayer.seekDeck(
            id,
            Duration(milliseconds: deck.currentPositionMs),
          ),
        );
      }
    } else if (hotCueDeck != null) {
      final deck = hotCueDeck == 'A' ? ctx.deckA : ctx.deckB;
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          hotCueDeck,
          Duration(milliseconds: deck.currentPositionMs),
        ),
      );
      if (deck.isPlaying) unawaited(ctx.deckAudioPlayer.playDeck(hotCueDeck));
    } else if (action == DjAction.deckABeatJumpForward ||
        action == DjAction.deckABeatJumpBack) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          'A',
          Duration(milliseconds: ctx.deckA.currentPositionMs),
        ),
      );
    } else if (action == DjAction.deckBBeatJumpForward ||
        action == DjAction.deckBBeatJumpBack) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          'B',
          Duration(milliseconds: ctx.deckB.currentPositionMs),
        ),
      );
    } else if (action == DjAction.deckAPitchUp ||
        action == DjAction.deckAPitchDown ||
        action == DjAction.deckAPitchReset ||
        action == DjAction.deckASync ||
        action == DjAction.deckAKeySync) {
      ctx.syncDeckPlaybackRate('A');
    } else if (action == DjAction.deckBPitchUp ||
        action == DjAction.deckBPitchDown ||
        action == DjAction.deckBPitchReset ||
        action == DjAction.deckBSync ||
        action == DjAction.deckBKeySync) {
      ctx.syncDeckPlaybackRate('B');
    } else if (action == DjAction.triggerSamplerRiser) {
      playSamplerPadSound(DjSamplerPadType.whiteNoiseRiser);
    } else if (action == DjAction.triggerSamplerDrop) {
      playSamplerPadSound(DjSamplerPadType.subBassDrop);
    } else if (action == DjAction.triggerSamplerAirhorn) {
      playSamplerPadSound(DjSamplerPadType.clubAirhorn);
    } else if (action == DjAction.triggerSamplerSiren) {
      playSamplerPadSound(DjSamplerPadType.laserDubSiren);
    } else if (action == DjAction.deckAKillLow ||
        action == DjAction.deckAKillMid ||
        action == DjAction.deckAKillHigh ||
        action == DjAction.deckAFilterSweepLeft ||
        action == DjAction.deckAFilterSweepRight ||
        action == DjAction.deckAFilterReset ||
        action == DjAction.deckAToggleDelay) {
      ctx.syncDeckEffects('A');
    } else if (action == DjAction.deckBKillLow ||
        action == DjAction.deckBKillMid ||
        action == DjAction.deckBKillHigh ||
        action == DjAction.deckBFilterSweepLeft ||
        action == DjAction.deckBFilterSweepRight ||
        action == DjAction.deckBFilterReset ||
        action == DjAction.deckBToggleDelay) {
      ctx.syncDeckEffects('B');
    }
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }
}
