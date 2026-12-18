part of 'dj_performance_orchestrator.dart';

/// Actions and automix controls for the performance orchestrator.
extension DjPerformanceActions on DjPerformanceOrchestrator {
  /// Dispatches and executes a discrete [DjAction].
  void executeAction(DjAction action) {
    switch (action) {
      // Deck A
      case DjAction.deckAPlayPause:
        togglePlay('A');
        break;
      case DjAction.deckACue:
        triggerCue('A');
        break;
      case DjAction.deckASync:
        syncBpm('A');
        break;
      case DjAction.deckAPitchUp:
        adjustPitch('A', 0.005);
        break;
      case DjAction.deckAPitchDown:
        adjustPitch('A', -0.005);
        break;
      case DjAction.deckAPitchReset:
        resetPitch('A');
        break;
      case DjAction.deckANudgeForward:
        final nextNudgeAFwd = (_deckA.currentPositionMs + 50).clamp(
          0,
          _deckA.durationMs,
        );
        _deckA = _deckA.copyWith(
          currentPositionMs: nextNudgeAFwd,
          slipPositionMs: _deckA.isSlipModeActive
              ? _deckA.slipPositionMs
              : nextNudgeAFwd,
        );
        break;
      case DjAction.deckANudgeBackward:
        final nextNudgeABack = (_deckA.currentPositionMs - 50).clamp(
          0,
          _deckA.durationMs,
        );
        _deckA = _deckA.copyWith(
          currentPositionMs: nextNudgeABack,
          slipPositionMs: _deckA.isSlipModeActive
              ? _deckA.slipPositionMs
              : nextNudgeABack,
        );
        break;
      case DjAction.deckAHotCue1:
        triggerHotCue('A', 1);
        break;
      case DjAction.deckAHotCue2:
        triggerHotCue('A', 2);
        break;
      case DjAction.deckAHotCue3:
        triggerHotCue('A', 3);
        break;
      case DjAction.deckAHotCue4:
        triggerHotCue('A', 4);
        break;
      case DjAction.deckAHotCue5:
        triggerHotCue('A', 5);
        break;
      case DjAction.deckAHotCue6:
        triggerHotCue('A', 6);
        break;
      case DjAction.deckAHotCue7:
        triggerHotCue('A', 7);
        break;
      case DjAction.deckAHotCue8:
        triggerHotCue('A', 8);
        break;
      case DjAction.deckAKillLow:
        toggleEqKill('A', 'low');
        break;
      case DjAction.deckAKillMid:
        toggleEqKill('A', 'mid');
        break;
      case DjAction.deckAKillHigh:
        toggleEqKill('A', 'high');
        break;

      // Deck B
      case DjAction.deckBPlayPause:
        togglePlay('B');
        break;
      case DjAction.deckBCue:
        triggerCue('B');
        break;
      case DjAction.deckBSync:
        syncBpm('B');
        break;
      case DjAction.deckBPitchUp:
        adjustPitch('B', 0.005);
        break;
      case DjAction.deckBPitchDown:
        adjustPitch('B', -0.005);
        break;
      case DjAction.deckBPitchReset:
        resetPitch('B');
        break;
      case DjAction.deckBNudgeForward:
        final nextNudgeBFwd = (_deckB.currentPositionMs + 50).clamp(
          0,
          _deckB.durationMs,
        );
        _deckB = _deckB.copyWith(
          currentPositionMs: nextNudgeBFwd,
          slipPositionMs: _deckB.isSlipModeActive
              ? _deckB.slipPositionMs
              : nextNudgeBFwd,
        );
        break;
      case DjAction.deckBNudgeBackward:
        final nextNudgeBBack = (_deckB.currentPositionMs - 50).clamp(
          0,
          _deckB.durationMs,
        );
        _deckB = _deckB.copyWith(
          currentPositionMs: nextNudgeBBack,
          slipPositionMs: _deckB.isSlipModeActive
              ? _deckB.slipPositionMs
              : nextNudgeBBack,
        );
        break;
      case DjAction.deckBHotCue1:
        triggerHotCue('B', 1);
        break;
      case DjAction.deckBHotCue2:
        triggerHotCue('B', 2);
        break;
      case DjAction.deckBHotCue3:
        triggerHotCue('B', 3);
        break;
      case DjAction.deckBHotCue4:
        triggerHotCue('B', 4);
        break;
      case DjAction.deckBHotCue5:
        triggerHotCue('B', 5);
        break;
      case DjAction.deckBHotCue6:
        triggerHotCue('B', 6);
        break;
      case DjAction.deckBHotCue7:
        triggerHotCue('B', 7);
        break;
      case DjAction.deckBHotCue8:
        triggerHotCue('B', 8);
        break;
      case DjAction.deckBKillLow:
        toggleEqKill('B', 'low');
        break;
      case DjAction.deckBKillMid:
        toggleEqKill('B', 'mid');
        break;
      case DjAction.deckBKillHigh:
        toggleEqKill('B', 'high');
        break;

      // Crossfader
      case DjAction.crossfaderShiftLeft:
        setCrossfaderPosition(_crossfader.position - 0.1);
        break;
      case DjAction.crossfaderShiftRight:
        setCrossfaderPosition(_crossfader.position + 0.1);
        break;
      case DjAction.crossfaderCenter:
        setCrossfaderPosition(0.0);
        break;
      case DjAction.crossfaderHardLeft:
        setCrossfaderPosition(-1.0);
        break;
      case DjAction.crossfaderHardRight:
        setCrossfaderPosition(1.0);
        break;

      // Master Volume
      case DjAction.masterVolumeUp:
        setMasterVolume(_masterVolume + 0.05);
        break;
      case DjAction.masterVolumeDown:
        setMasterVolume(_masterVolume - 0.05);
        break;

      // FX & Beat Performance: Deck A
      case DjAction.deckAFilterSweepLeft:
        setChannelFilter('A', _fxA.filterPosition - 0.1);
        break;
      case DjAction.deckAFilterSweepRight:
        setChannelFilter('A', _fxA.filterPosition + 0.1);
        break;
      case DjAction.deckAFilterReset:
        setChannelFilter('A', 0.0);
        break;
      case DjAction.deckAToggleDelay:
        toggleChannelDelay('A');
        break;

      // FX & Beat Performance: Deck B
      case DjAction.deckBFilterSweepLeft:
        setChannelFilter('B', _fxB.filterPosition - 0.1);
        break;
      case DjAction.deckBFilterSweepRight:
        setChannelFilter('B', _fxB.filterPosition + 0.1);
        break;
      case DjAction.deckBFilterReset:
        setChannelFilter('B', 0.0);
        break;
      case DjAction.deckBToggleDelay:
        toggleChannelDelay('B');
        break;

      // Live Mixdown Recording
      case DjAction.toggleMixRecording:
        if (_recorder.isRecording) {
          stopRecording();
        } else {
          startRecording(DateTime.now().millisecondsSinceEpoch);
        }
        break;

      // Pro Workstation: 4-Stems Deck A
      case DjAction.deckAToggleVocalStem:
        toggleStem('A', DjStemType.vocals);
        break;
      case DjAction.deckAToggleDrumsStem:
        toggleStem('A', DjStemType.drums);
        break;
      case DjAction.deckAToggleBassStem:
        toggleStem('A', DjStemType.bass);
        break;
      case DjAction.deckAToggleMelodyStem:
        toggleStem('A', DjStemType.melody);
        break;

      // Pro Workstation: 4-Stems Deck B
      case DjAction.deckBToggleVocalStem:
        toggleStem('B', DjStemType.vocals);
        break;
      case DjAction.deckBToggleDrumsStem:
        toggleStem('B', DjStemType.drums);
        break;
      case DjAction.deckBToggleBassStem:
        toggleStem('B', DjStemType.bass);
        break;
      case DjAction.deckBToggleMelodyStem:
        toggleStem('B', DjStemType.melody);
        break;

      // Pro Workstation: Auto-Loops, Slip & Beat Jump Deck A
      case DjAction.deckALoopToggle:
        toggleLoop('A');
        break;
      case DjAction.deckALoopHalve:
        halveLoop('A');
        break;
      case DjAction.deckALoopDouble:
        doubleLoop('A');
        break;
      case DjAction.deckAToggleSlip:
        toggleSlipMode('A');
        break;
      case DjAction.deckABeatJumpForward:
        beatJump('A', 4.0);
        break;
      case DjAction.deckABeatJumpBack:
        beatJump('A', -4.0);
        break;

      // Pro Workstation: Auto-Loops, Slip & Beat Jump Deck B
      case DjAction.deckBLoopToggle:
        toggleLoop('B');
        break;
      case DjAction.deckBLoopHalve:
        halveLoop('B');
        break;
      case DjAction.deckBLoopDouble:
        doubleLoop('B');
        break;
      case DjAction.deckBToggleSlip:
        toggleSlipMode('B');
        break;
      case DjAction.deckBBeatJumpForward:
        beatJump('B', 4.0);
        break;
      case DjAction.deckBBeatJumpBack:
        beatJump('B', -4.0);
        break;

      // Pro Workstation: Harmonic Key-Sync
      case DjAction.deckAKeySync:
        syncKey('A');
        break;
      case DjAction.deckBKeySync:
        syncKey('B');
        break;

      // Pro Workstation: Sampler Pads & Master Automix / Split-Cue
      case DjAction.triggerSamplerRiser:
        triggerSamplerPad(DjSamplerPadType.whiteNoiseRiser);
        break;
      case DjAction.triggerSamplerDrop:
        triggerSamplerPad(DjSamplerPadType.subBassDrop);
        break;
      case DjAction.triggerSamplerAirhorn:
        triggerSamplerPad(DjSamplerPadType.clubAirhorn);
        break;
      case DjAction.triggerSamplerSiren:
        triggerSamplerPad(DjSamplerPadType.laserDubSiren);
        break;
      case DjAction.toggleSmartAutomix:
        if (_automix.isActive) {
          cancelSmartAutomix();
        } else {
          final dir = _crossfader.position <= 0.0
              ? AutomixDirection.deckAToDeckB
              : AutomixDirection.deckBToDeckA;
          startSmartAutomix(dir);
        }
        break;
      case DjAction.toggleSplitCue:
        toggleSplitCue();
        break;
    }
  }

  // --- Pro Workstation Methods ---

  void _updateDeck(
    String deckId,
    DjDeckEntity Function(DjDeckEntity deck) transform,
  ) {
    if (deckId == 'A') {
      _deckA = transform(_deckA);
    } else {
      _deckB = transform(_deckB);
    }
  }

  void setStemGain(String deckId, DjStemType type, double gain) {
    if (!gain.isFinite) return;
    _updateDeck(
      deckId,
      (deck) => deck.copyWith(stems: deck.stems.withGain(type, gain)),
    );
  }

  /// Toggles mute on one of the 4 real-time stems (Vocals, Drums, Bass, Melody).
  void toggleStem(String deckId, DjStemType type) {
    _updateDeck(
      deckId,
      (deck) => deck.copyWith(stems: deck.stems.toggleMute(type)),
    );
  }

  /// Applies a fast stem performance preset ('acapella', 'instrumental', 'rhythm', 'reset').
  void applyStemPreset(String deckId, String preset) {
    _updateDeck(deckId, (deck) {
      switch (preset) {
        case 'acapella':
          return deck.copyWith(stems: deck.stems.isolateAcapella());
        case 'instrumental':
          return deck.copyWith(stems: deck.stems.isolateInstrumental());
        case 'rhythm':
          return deck.copyWith(stems: deck.stems.isolateRhythm());
        default:
          return deck.copyWith(stems: deck.stems.resetAll());
      }
    });
  }

  /// Updates the detected Camelot key for the deck.
  void setDeckCamelotKey(String deckId, String camelotKey) {
    _updateDeck(deckId, (deck) => deck.copyWith(camelotKey: camelotKey));
  }

  /// Toggles Master Tempo / Key-Lock on the deck.
  void toggleKeyLock(String deckId) {
    _updateDeck(
      deckId,
      (deck) => deck.copyWith(isKeyLockEnabled: !deck.isKeyLockEnabled),
    );
  }

  /// Shifts deck musical key by [delta] semitones within [-6, +6].
  void shiftPitchSemitones(String deckId, int delta) {
    _updateDeck(
      deckId,
      (deck) =>
          deck.copyWith(pitchSemitonesShift: deck.pitchSemitonesShift + delta),
    );
  }

  /// Automatically shifts deck key in semitones to match the opposite deck on the Camelot Wheel.
  void syncKey(String deckId) {
    final src = deckId == 'A' ? _deckA : _deckB;
    final dst = deckId == 'A' ? _deckB : _deckA;

    final optimalDelta = DjHarmonicCamelotEngine.calculateOptimalSemitoneShift(
      src.camelotKey,
      dst.effectiveCamelotKey.code,
    );
    _updateDeck(
      deckId,
      (deck) => deck.copyWith(pitchSemitonesShift: optimalDelta),
    );
  }

  /// Engages a quantized Auto-Loop of [beats] beats from current position.
  void engageAutoLoop(String deckId, double beats) {
    _updateDeck(deckId, (deck) {
      if (deck.durationMs < 1 ||
          !beats.isFinite ||
          beats < 0.03125 ||
          beats > 128) {
        return deck;
      }
      final startMs = deck.quantizePosition(
        deck.currentPositionMs,
        limitMs: deck.durationMs - 1,
      );
      final loopDuration = DjLoopAndSlipEngine.computeLoopDurationMs(
        beats: beats,
        effectiveBpm: deck.bpm,
      );
      final endMs = (startMs + loopDuration).clamp(
        startMs + 1,
        deck.durationMs,
      );
      return deck.copyWith(
        isLoopActive: true,
        currentPositionMs: startMs,
        loopStartMs: startMs,
        loopEndMs: endMs,
        loopBeats: beats,
      );
    });
  }

  void setLoopBeats(String deckId, double beats) {
    if (!kSupportedLoopBeatFractions.contains(beats)) return;
    _updateDeck(deckId, (deck) {
      if (!deck.isLoopActive) return deck.copyWith(loopBeats: beats);
      final length = DjLoopAndSlipEngine.computeLoopDurationMs(
        beats: beats,
        effectiveBpm: deck.bpm,
      );
      final end = (deck.loopStartMs + length).clamp(
        deck.loopStartMs + 1,
        deck.durationMs,
      );
      return deck.copyWith(loopBeats: beats, loopEndMs: end);
    });
  }

  void restoreLoopRoll(String deckId, DjDeckEntity saved, int elapsedMs) {
    _updateDeck(deckId, (deck) {
      final length = saved.loopEndMs - saved.loopStartMs;
      final position = saved.isLoopActive && length > 0
          ? saved.loopStartMs +
                (saved.currentPositionMs - saved.loopStartMs + elapsedMs) %
                    length
          : deck.slipPositionMs;
      return deck.copyWith(
        isLoopActive: saved.isLoopActive,
        loopStartMs: saved.loopStartMs,
        loopEndMs: saved.loopEndMs,
        loopBeats: saved.loopBeats,
        isSlipModeActive: saved.isSlipModeActive,
        currentPositionMs: position.clamp(0, deck.durationMs),
        slipPositionMs: saved.isSlipModeActive
            ? deck.slipPositionMs
            : position.clamp(0, deck.durationMs),
      );
    });
  }

  /// Toggles active Auto-Loop or exits it (restoring slip position if Slip Mode is active).
  void toggleLoop(String deckId) {
    final deck = deckId == 'A' ? _deckA : _deckB;
    if (deck.isLoopActive) {
      exitLoop(deckId);
    } else {
      engageAutoLoop(deckId, deck.loopBeats);
    }
  }

  /// Exits active Auto-Loop; if Slip Mode is enabled, snaps back to phantom timeline.
  void exitLoop(String deckId) {
    _updateDeck(deckId, (deck) {
      final targetPos = deck.isSlipModeActive
          ? deck.slipPositionMs
          : deck.currentPositionMs;
      return deck.copyWith(
        isLoopActive: false,
        currentPositionMs: targetPos.clamp(0, deck.durationMs),
      );
    });
  }

  /// Halves current loop size (down to 1/32 beat).
  void halveLoop(String deckId) {
    _updateDeck(deckId, (deck) {
      final nextBeats = DjLoopAndSlipEngine.halveBeats(deck.loopBeats);
      final loopDuration = DjLoopAndSlipEngine.computeLoopDurationMs(
        beats: nextBeats,
        effectiveBpm: deck.bpm,
      );
      if (deck.durationMs - deck.loopStartMs < 1) {
        return deck.copyWith(loopBeats: nextBeats);
      }
      final newEnd = (deck.loopStartMs + loopDuration).clamp(
        deck.loopStartMs + 1,
        deck.durationMs,
      );
      return deck.copyWith(loopBeats: nextBeats, loopEndMs: newEnd);
    });
  }

  /// Doubles current loop size (up to 128 beats).
  void doubleLoop(String deckId) {
    _updateDeck(deckId, (deck) {
      final nextBeats = DjLoopAndSlipEngine.doubleBeats(deck.loopBeats);
      final loopDuration = DjLoopAndSlipEngine.computeLoopDurationMs(
        beats: nextBeats,
        effectiveBpm: deck.bpm,
      );
      if (deck.durationMs - deck.loopStartMs < 1) {
        return deck.copyWith(loopBeats: nextBeats);
      }
      final newEnd = (deck.loopStartMs + loopDuration).clamp(
        deck.loopStartMs + 1,
        deck.durationMs,
      );
      return deck.copyWith(loopBeats: nextBeats, loopEndMs: newEnd);
    });
  }

  /// Jumps playback forward or backward by quantized [beatDelta] beats.
  void beatJump(String deckId, double beatDelta) {
    _updateDeck(deckId, (deck) {
      final nextPos = DjLoopAndSlipEngine.computeBeatJumpPositionMs(
        currentPositionMs: deck.currentPositionMs,
        beatDelta: beatDelta,
        trackBpm: deck.bpm,
        durationMs: deck.durationMs,
      );
      final target =
          beatDelta == 0 || !beatDelta.isFinite || !deck.beatGrid.isValid
          ? deck.currentPositionMs
          : deck.quantizePosition(nextPos);
      return deck.copyWith(
        currentPositionMs: target,
        slipPositionMs: deck.isSlipModeActive ? deck.slipPositionMs : target,
      );
    });
  }

  /// Toggles Slip Mode (maintains phantom background timeline during loops/scratches).
  void toggleSlipMode(String deckId) {
    _updateDeck(deckId, (deck) {
      final enabling = !deck.isSlipModeActive;
      return deck.copyWith(
        isSlipModeActive: enabling,
        slipPositionMs: deck.currentPositionMs,
      );
    });
  }

  /// Marks the start of a manual platter scratch gesture on [deckId].
  void beginScratch(String deckId) {
    _updateDeck(deckId, (deck) => deck.copyWith(isScratching: true));
  }

  /// Ends a manual platter scratch gesture and snaps to the Slip Mode ghost playhead if active.
  void endScratch(String deckId) {
    _updateDeck(deckId, (deck) {
      final target = DjLoopAndSlipEngine.resolveSlipReleasePositionMs(
        isSlipModeActive: deck.isSlipModeActive,
        slipPositionMs: deck.slipPositionMs,
        currentPositionMs: deck.currentPositionMs,
        durationMs: deck.durationMs,
      );
      return deck.copyWith(isScratching: false, currentPositionMs: target);
    });
  }

  /// Advances deterministic playback for a playing deck, honoring Auto-Loops and Slip Mode.
  void advanceDeckPlayback(String deckId, int elapsedMs) {
    _updateDeck(deckId, (deck) {
      if (!deck.isPlaying) return deck;
      final scaledDelta = (elapsedMs * deck.pitchMultiplier).round();
      final nextSlip = (deck.slipPositionMs + scaledDelta).clamp(
        0,
        deck.durationMs,
      );
      if (deck.isScratching) {
        return deck.copyWith(
          slipPositionMs: deck.isSlipModeActive
              ? nextSlip
              : deck.currentPositionMs,
        );
      }
      var nextPos = (deck.currentPositionMs + scaledDelta).clamp(
        0,
        deck.durationMs,
      );

      if (deck.isLoopActive) {
        nextPos = DjLoopAndSlipEngine.wrapLoopPosition(
          nextPositionMs: nextPos,
          loopStartMs: deck.loopStartMs,
          loopEndMs: deck.loopEndMs,
        );
      }

      return deck.copyWith(
        currentPositionMs: nextPos,
        slipPositionMs: deck.isSlipModeActive ? nextSlip : nextPos,
      );
    });
  }

  /// Triggers a performance SFX pad on the 8-pad Sampler bank.
  void triggerSamplerPad(DjSamplerPadType pad) {
    _sampler = _sampler.triggerPad(pad);
  }

  /// Updates Sampler bank output volume in range [0.0, 1.0].
  void setSamplerVolume(double volume) {
    _sampler = _sampler.copyWith(masterVolume: volume.clamp(0.0, 1.0));
  }

  /// Starts Smart Automix with Camelot harmonic alignment, phrase sync, and Bass-Swap.
  void startSmartAutomix(
    AutomixDirection direction, {
    int durationBars = 8,
    bool enableBassSwap = true,
    bool allowPitchAlign = true,
    bool alignToPhrase = false,
    bool enableTempoRamp = false,
    int phraseBars = 8,
  }) {
    final isAToB = direction == AutomixDirection.deckAToDeckB;
    final outgoing = isAToB ? _deckA : _deckB;
    final incoming = isAToB ? _deckB : _deckA;
    final incomingId = isAToB ? 'B' : 'A';

    _automix = _automix.start(
      direction: direction,
      durationBars: durationBars,
      enableBassSwap: enableBassSwap,
      outgoingCamelotKey: outgoing.effectiveCamelotKey.code,
      incomingCamelotKey: incoming.effectiveCamelotKey.code,
      allowPitchAlign: allowPitchAlign,
      outgoingBeatGrid: outgoing.beatGrid,
      outgoingPositionMs: outgoing.currentPositionMs,
      phraseBars: phraseBars,
      alignToPhrase: alignToPhrase,
      startBpm: outgoing.effectiveBpm,
      targetBpm: incoming.effectiveBpm,
      enableTempoRamp: enableTempoRamp,
    );

    if (_automix.strategy == AutomixTransitionStrategy.harmonicPitchAligned &&
        _automix.appliedSemitoneShift != 0) {
      _updateDeck(
        incomingId,
        (d) => d.copyWith(
          pitchSemitonesShift:
              d.pitchSemitonesShift + _automix.appliedSemitoneShift,
        ),
      );
    }

    if (alignToPhrase && !incoming.isPlaying && incoming.beatGrid.isValid) {
      final alignedCue = DjSmartAutomixEngine.alignIncomingCueToPhrase(
        incomingGrid: incoming.beatGrid,
        currentCueMs: incoming.currentPositionMs,
        phraseBars: phraseBars,
        trackDurationMs: incoming.durationMs,
      );
      _updateDeck(incomingId, (d) => d.copyWith(currentPositionMs: alignedCue));
    }

    if (!_deckA.isPlaying) togglePlay('A');
    if (!_deckB.isPlaying) togglePlay('B');
  }

  /// Cancels active Smart Automix.
  void cancelSmartAutomix() {
    _automix = _automix.cancel();
  }

  /// Advances Smart Automix timeline, updating crossfader, tempo ramp, and Bass-Swap low EQ.
  void advanceAutomix(int elapsedMs) {
    if (!_automix.isActive) return;
    final isAToB = _automix.direction == AutomixDirection.deckAToDeckB;
    final refBpm = isAToB ? _deckA.effectiveBpm : _deckB.effectiveBpm;
    _automix = _automix.advance(elapsedMs: elapsedMs, referenceBpm: refBpm);

    if (_automix.isWaitingForPhrase) return;

    setCrossfaderPosition(_automix.crossfaderPosition, fromAutomix: true);
    if (_automix.enableBassSwap) {
      _deckA = _deckA.copyWith(gainLow: _automix.bassSwapGainLowA);
      _deckB = _deckB.copyWith(gainLow: _automix.bassSwapGainLowB);
    }
    if (_automix.enableTempoRamp) {
      final outgoingId = isAToB ? 'A' : 'B';
      _updateDeck(outgoingId, (d) {
        if (d.bpm <= 0) return d;
        final nextPitch = (_automix.currentTransitionBpm / d.bpm).clamp(
          0.5,
          2.0,
        );
        return d.copyWith(pitchMultiplier: nextPitch);
      });
    }
  }

  /// Toggles PFL Headphone Cue monitoring on Deck A or B.
  void toggleCueMonitor(String deckId) {
    _cueMonitor = deckId == 'A'
        ? _cueMonitor.toggleCueA()
        : _cueMonitor.toggleCueB();
  }

  /// Toggles PC Split-Cue Mono mode (Master L / Cue R).
  void toggleSplitCue() {
    _cueMonitor = _cueMonitor.toggleSplitCue();
  }

  /// Sets headphone monitor blend between Cue (0.0) and Master (1.0).
  void setCueMasterMix(double mix) {
    _cueMonitor = _cueMonitor.copyWith(cueMasterMix: mix);
  }
}
