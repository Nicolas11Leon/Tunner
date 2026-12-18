import 'dart:typed_data';
import 'dj_action.dart';
import 'dj_track_history.dart';
import 'dj_channel_fx_entity.dart';
import 'dj_beatgrid.dart';
import 'dj_crossfader_entity.dart';
import 'dj_cue_monitor_entity.dart';
import 'dj_deck_entity.dart';
import 'dj_fader_law.dart';
import 'dj_harmonic_camelot_engine.dart';
import 'dj_hot_cue_bank.dart';
import 'dj_keymap_profile_entity.dart';
import 'dj_live_mix_recorder_entity.dart';
import 'dj_loop_and_slip_engine.dart';
import 'dj_sampler_bank_entity.dart';
import 'dj_session_cue_sheet.dart';
import 'dj_smart_automix_engine.dart';
import 'dj_stem_isolation_entity.dart';

part 'dj_performance_actions.dart';

/// Pure Dart orchestrator responsible for managing the active state of both DJ decks,
/// the crossfader, volume balances, performance FX, 4-Stems, Camelot harmonic sync,
/// auto-loops with Slip Mode, Sampler bank, Smart Automix, Split-Cue, and live recording.
class DjPerformanceOrchestrator {
  final DjTrackHistory trackHistory = DjTrackHistory();
  final Map<String, bool> _hotCueHoldWasPlaying = {};
  DjDeckEntity _deckA;
  DjDeckEntity _deckB;
  DjCrossfaderEntity _crossfader;
  DjKeymapProfileEntity _keymapProfile;
  double _masterVolume;
  DjChannelFxEntity _fxA;
  DjChannelFxEntity _fxB;
  DjLiveMixRecorderEntity _recorder;
  DjSamplerBankEntity _sampler;
  DjSmartAutomixEngine _automix;
  DjCueMonitorEntity _cueMonitor;
  final int Function() _recordingClock;
  String? _lastRecordedDominantDeckId;

  static int _defaultRecordingClock() => DateTime.now().millisecondsSinceEpoch;

  DjPerformanceOrchestrator({
    DjDeckEntity? deckA,
    DjDeckEntity? deckB,
    DjCrossfaderEntity? crossfader,
    DjKeymapProfileEntity? keymapProfile,
    double masterVolume = 1.0,
    DjChannelFxEntity? fxA,
    DjChannelFxEntity? fxB,
    DjLiveMixRecorderEntity? recorder,
    DjSamplerBankEntity? sampler,
    DjSmartAutomixEngine? automix,
    DjCueMonitorEntity? cueMonitor,
    int Function()? recordingClock,
  }) : _deckA =
           deckA ??
           const DjDeckEntity(
             deckId: 'A',
             trackTitle: 'Demo Groove A',
             bpm: 124.0,
             camelotKey: '8A',
           ),
       _deckB =
           deckB ??
           const DjDeckEntity(
             deckId: 'B',
             trackTitle: 'Demo Synthwave B',
             bpm: 128.0,
             camelotKey: '9A',
           ),
       _crossfader = crossfader ?? const DjCrossfaderEntity(),
       _keymapProfile =
           keymapProfile ?? DjKeymapProfileEntity.defaultErgonomic(),
       _masterVolume = masterVolume.clamp(0.0, 1.0),
       _fxA = fxA ?? const DjChannelFxEntity(),
       _fxB = fxB ?? const DjChannelFxEntity(),
       _recorder = recorder ?? const DjLiveMixRecorderEntity(),
       _sampler = sampler ?? const DjSamplerBankEntity(),
       _automix = automix ?? const DjSmartAutomixEngine(),
       _cueMonitor = cueMonitor ?? const DjCueMonitorEntity(),
       _recordingClock = recordingClock ?? _defaultRecordingClock;

  DjDeckEntity get deckA => _deckA;
  DjDeckEntity get deckB => _deckB;
  DjCrossfaderEntity get crossfader => _crossfader;
  DjKeymapProfileEntity get keymapProfile => _keymapProfile;
  double get masterVolume => _masterVolume;
  DjChannelFxEntity get fxA => _fxA;
  DjChannelFxEntity get fxB => _fxB;
  DjLiveMixRecorderEntity get recorder => _recorder;
  DjSamplerBankEntity get sampler => _sampler;
  DjSmartAutomixEngine get automix => _automix;
  DjCueMonitorEntity get cueMonitor => _cueMonitor;

  /// Evaluates real-time harmonic compatibility between Deck A and Deck B on the Camelot Wheel.
  CamelotCompatibility get harmonicCompatibility {
    return DjHarmonicCamelotEngine.analyzeCompatibility(
      _deckA.effectiveCamelotKey.code,
      _deckB.effectiveCamelotKey.code,
    );
  }

  double get deckAGain =>
      (_crossfader.calculateGains().gainA * _deckA.trim).clamp(0.0, 2.0);
  double get deckBGain =>
      (_crossfader.calculateGains().gainB * _deckB.trim).clamp(0.0, 2.0);
  Float32List consolidateRecordingBuffer() => _recorder.consolidateBuffer();

  /// Returns effective output gains for both decks after factoring channel volume,
  /// trim preamplification, crossfader position, and master volume.
  ({double effectiveGainA, double effectiveGainB}) getEffectiveGains() {
    final xfader = _crossfader.calculateGains();
    final gA = (_deckA.volume * _deckA.trim * xfader.gainA * _masterVolume)
        .clamp(0.0, 1.0);
    final gB = (_deckB.volume * _deckB.trim * xfader.gainB * _masterVolume)
        .clamp(0.0, 1.0);
    return (effectiveGainA: gA, effectiveGainB: gB);
  }

  /// Effective gain in decibels for a deck combining logarithmic dB fader law,
  /// trim, crossfader attenuation, and master fader.
  double getEffectiveGainDb(String deckId) {
    final isA = deckId.toUpperCase() == 'A';
    final deck = isA ? _deckA : _deckB;
    final xfader = _crossfader.calculateGains();
    final xfaderGain = isA ? xfader.gainA : xfader.gainB;
    if (deck.volume <= 0.004 ||
        deck.trim <= 0.001 ||
        xfaderGain <= 0.0001 ||
        _masterVolume <= 0.004) {
      return DjFaderLaw.silenceDb;
    }
    final double faderDb = DjFaderLaw.faderPositionToDb(deck.volume);
    final double masterDb = DjFaderLaw.faderPositionToDb(_masterVolume);
    final double auxDb = DjFaderLaw.linearToDb(deck.trim * xfaderGain);
    return (faderDb + masterDb + auxDb).clamp(DjFaderLaw.silenceDb, 24.0);
  }

  /// Sets the active keymap profile.
  void setKeymapProfile(DjKeymapProfileEntity profile) {
    _keymapProfile = profile;
  }

  /// Updates crossfader position in range [-1.0, 1.0].
  /// Automatically cancels Smart Automix if user takes manual control.
  void setCrossfaderPosition(double position, {bool fromAutomix = false}) {
    if (!fromAutomix && _automix.isActive) {
      _automix = _automix.cancel();
    }
    _crossfader = _crossfader.copyWith(position: position);
    if (_recorder.isActivelyRecording) {
      final pos = _crossfader.position;
      if (pos >= 0.25 && _lastRecordedDominantDeckId != 'B') {
        _lastRecordedDominantDeckId = 'B';
        _recordDeckCueMarker(_deckB, source: 'crossfader');
      } else if (pos <= -0.25 && _lastRecordedDominantDeckId != 'A') {
        _lastRecordedDominantDeckId = 'A';
        _recordDeckCueMarker(_deckA, source: 'crossfader');
      }
    }
  }

  /// Updates crossfader attenuation curve.
  void setCrossfaderCurve(CrossfaderCurve curve) {
    _crossfader = _crossfader.copyWith(curve: curve);
  }

  /// Updates master output volume in range [0.0, 1.0].
  void setMasterVolume(double volume) {
    _masterVolume = volume.clamp(0.0, 1.0);
  }

  /// Sets individual channel volume for a deck in range [0.0, 1.0].
  void setDeckVolume(String deckId, double volume) {
    _updateDeck(deckId, (deck) {
      return deck.copyWith(volume: volume.clamp(0.0, 1.0));
    });
  }

  /// Seeks deck playback to a target position in milliseconds.
  void seekDeckPlayback(String deckId, int targetPositionMs) {
    _updateDeck(deckId, (deck) {
      final clampedPos = targetPositionMs.clamp(0, deck.durationMs);
      return deck.copyWith(
        currentPositionMs: clampedPos,
        slipPositionMs: deck.isSlipModeActive
            ? deck.slipPositionMs
            : clampedPos,
      );
    });
  }

  void setQuantize(String deckId, bool active) {
    if (deckId != 'A' && deckId != 'B') return;
    _updateDeck(deckId, (deck) => deck.copyWith(isQuantizeActive: active));
  }

  void setBeatGrid(String deckId, DjBeatGrid grid) {
    if (!grid.isValid || (deckId != 'A' && deckId != 'B')) return;
    _updateDeck(
      deckId,
      (deck) => deck.copyWith(
        bpm: grid.bpm,
        beatGridOffsetMs: grid.offsetMs,
        isSyncActive: false,
      ),
    );
  }

  /// Loads a track into the specified deck ('A' or 'B').
  void loadTrack(
    String deckId, {
    required String title,
    required String artist,
    required double bpm,
    required int durationMs,
    String? audioPath,
    String camelotKey = '8A',
  }) {
    trackHistory.trackLoaded(deckId);
    _hotCueHoldWasPlaying.remove(deckId);
    final newDeck = DjDeckEntity(
      deckId: deckId,
      trackTitle: title,
      artist: artist,
      bpm: bpm,
      durationMs: durationMs,
      audioPath: audioPath,
      camelotKey: camelotKey,
      isQuantizeActive: (deckId == 'A' ? _deckA : _deckB).isQuantizeActive,
      currentPositionMs: 0,
      isPlaying: false,
    );
    if (deckId == 'A') {
      _deckA = newDeck;
    } else {
      _deckB = newDeck;
    }
    if (_recorder.isActivelyRecording) {
      final isAudible = deckId == 'A'
          ? (_crossfader.position <= 0.5 || !_deckB.isPlaying)
          : (_crossfader.position >= -0.5 || !_deckA.isPlaying);
      if (isAudible) {
        _lastRecordedDominantDeckId = deckId;
        _recordDeckCueMarker(newDeck, source: 'track_load');
      }
    }
  }

  /// Toggles playback for the specified deck.
  void togglePlay(String deckId) {
    if (deckId == 'A') {
      _deckA = _deckA.copyWith(isPlaying: !_deckA.isPlaying);
      if (_deckA.isPlaying) trackHistory.started(_deckA);
    } else {
      _deckB = _deckB.copyWith(isPlaying: !_deckB.isPlaying);
      if (_deckB.isPlaying) trackHistory.started(_deckB);
    }
  }

  /// Executes standard Cue behavior:
  /// - If playing: pauses and seeks to active Cue point.
  /// - If paused: sets Cue point to current position.
  void triggerCue(String deckId) {
    if (deckId == 'A') {
      if (_deckA.isPlaying) {
        _deckA = _deckA.copyWith(
          isPlaying: false,
          currentPositionMs: _deckA.cuePositionMs,
        );
      } else {
        _deckA = _deckA.copyWith(cuePositionMs: _deckA.currentPositionMs);
      }
    } else {
      if (_deckB.isPlaying) {
        _deckB = _deckB.copyWith(
          isPlaying: false,
          currentPositionMs: _deckB.cuePositionMs,
        );
      } else {
        _deckB = _deckB.copyWith(cuePositionMs: _deckB.currentPositionMs);
      }
    }
  }

  /// Synchronizes target deck BPM to the opposite deck's effective BPM.
  void syncBpm(String targetDeckId) {
    if (targetDeckId == 'A') {
      final targetBpm = _deckB.effectiveBpm;
      if (_deckA.bpm > 0) {
        final multiplier = (targetBpm / _deckA.bpm).clamp(0.5, 2.0);
        _deckA = _deckA.copyWith(
          pitchMultiplier: multiplier,
          isSyncActive: true,
        );
      }
    } else {
      final targetBpm = _deckA.effectiveBpm;
      if (_deckB.bpm > 0) {
        final multiplier = (targetBpm / _deckB.bpm).clamp(0.5, 2.0);
        _deckB = _deckB.copyWith(
          pitchMultiplier: multiplier,
          isSyncActive: true,
        );
      }
    }
  }

  /// Adjusts pitch multiplier relative to current value.
  void adjustPitch(String deckId, double delta) {
    if (deckId == 'A') {
      final newMult = (_deckA.pitchMultiplier + delta).clamp(0.5, 2.0);
      _deckA = _deckA.copyWith(pitchMultiplier: newMult, isSyncActive: false);
    } else {
      final newMult = (_deckB.pitchMultiplier + delta).clamp(0.5, 2.0);
      _deckB = _deckB.copyWith(pitchMultiplier: newMult, isSyncActive: false);
    }
  }

  /// Resets pitch multiplier to unity (1.0).
  void resetPitch(String deckId) {
    if (deckId == 'A') {
      _deckA = _deckA.copyWith(pitchMultiplier: 1.0, isSyncActive: false);
    } else {
      _deckB = _deckB.copyWith(pitchMultiplier: 1.0, isSyncActive: false);
    }
  }

  /// Sets preamplification TRIM gain [0.0, 2.0] for the specified deck.
  void setTrim(String deckId, double trim) {
    final clamped = trim.clamp(0.0, 2.0);
    if (deckId == 'A') {
      _deckA = _deckA.copyWith(trim: clamped);
    } else {
      _deckB = _deckB.copyWith(trim: clamped);
    }
  }

  /// Sets pitch multiplier directly for master clock / BPM sync.
  void setPitchMultiplier(String deckId, double multiplier) {
    final clamped = multiplier.clamp(0.5, 2.0);
    if (deckId == 'A') {
      _deckA = _deckA.copyWith(pitchMultiplier: clamped, isSyncActive: true);
    } else {
      _deckB = _deckB.copyWith(pitchMultiplier: clamped, isSyncActive: true);
    }
  }

  /// Sets or jumps to a Hot Cue point (slot 1..8).
  void triggerHotCue(String deckId, int cueIndex) {
    if ((deckId != 'A' && deckId != 'B') ||
        cueIndex < 1 ||
        cueIndex > DjHotCueBank.slotCount) {
      return;
    }
    final wasPlaying = (deckId == 'A' ? _deckA : _deckB).isPlaying;
    _updateDeck(deckId, (deck) {
      final existing = deck.hotCues[cueIndex];
      if (existing != null) {
        return deck.copyWith(
          currentPositionMs: deck.quantizePosition(existing),
          isPlaying: true,
        );
      }
      final cues = Map<int, int>.of(deck.hotCues);
      cues[cueIndex] = deck.quantizePosition(deck.currentPositionMs);
      return deck.copyWith(hotCues: cues);
    });
    final deck = deckId == 'A' ? _deckA : _deckB;
    if (!wasPlaying && deck.isPlaying) trackHistory.started(deck);
  }

  /// Engages a Hot Cue hold; when Slip Mode is active, releasing restores the ghost timeline.
  void beginHotCueHold(String deckId, int cueIndex) {
    if ((deckId != 'A' && deckId != 'B') ||
        cueIndex < 1 ||
        cueIndex > DjHotCueBank.slotCount) {
      return;
    }
    final deck = deckId == 'A' ? _deckA : _deckB;
    if (!deck.hotCues.containsKey(cueIndex)) {
      triggerHotCue(deckId, cueIndex);
      return;
    }
    _hotCueHoldWasPlaying.putIfAbsent(deckId, () => deck.isPlaying);
    triggerHotCue(deckId, cueIndex);
  }

  /// Releases a Hot Cue hold and snaps back to the Slip Mode ghost playhead if active.
  void endHotCueHold(String deckId, int cueIndex) {
    final wasPlaying = _hotCueHoldWasPlaying.remove(deckId);
    if (wasPlaying == null) return;
    _updateDeck(deckId, (deck) {
      if (!deck.isSlipModeActive) return deck;
      final target = DjLoopAndSlipEngine.resolveSlipReleasePositionMs(
        isSlipModeActive: true,
        slipPositionMs: deck.slipPositionMs,
        currentPositionMs: deck.currentPositionMs,
        durationMs: deck.durationMs,
      );
      return deck.copyWith(currentPositionMs: target, isPlaying: wasPlaying);
    });
  }

  /// Clears a Hot Cue point.
  void clearHotCue(String deckId, int cueIndex) {
    if (deckId == 'A') {
      final updated = Map<int, int>.from(_deckA.hotCues);
      updated.remove(cueIndex);
      _deckA = _deckA.copyWith(
        hotCues: updated,
        hotCueStyles: Map.of(_deckA.hotCueStyles)..remove(cueIndex),
      );
    } else {
      final updated = Map<int, int>.from(_deckB.hotCues);
      updated.remove(cueIndex);
      _deckB = _deckB.copyWith(
        hotCues: updated,
        hotCueStyles: Map.of(_deckB.hotCueStyles)..remove(cueIndex),
      );
    }
  }

  /// Toggles an EQ kill switch (low, mid, high).
  void toggleEqKill(String deckId, String band) {
    if (deckId == 'A') {
      switch (band.toLowerCase()) {
        case 'low':
          _deckA = _deckA.copyWith(isKillLow: !_deckA.isKillLow);
          break;
        case 'mid':
          _deckA = _deckA.copyWith(isKillMid: !_deckA.isKillMid);
          break;
        case 'high':
          _deckA = _deckA.copyWith(isKillHigh: !_deckA.isKillHigh);
          break;
      }
    } else {
      switch (band.toLowerCase()) {
        case 'low':
          _deckB = _deckB.copyWith(isKillLow: !_deckB.isKillLow);
          break;
        case 'mid':
          _deckB = _deckB.copyWith(isKillMid: !_deckB.isKillMid);
          break;
        case 'high':
          _deckB = _deckB.copyWith(isKillHigh: !_deckB.isKillHigh);
          break;
      }
    }
  }

  /// Updates EQ band gains.
  void setEqGains(String deckId, {double? low, double? mid, double? high}) {
    if (deckId == 'A') {
      _deckA = _deckA.copyWith(
        gainLow: low?.clamp(0.0, 1.5),
        gainMid: mid?.clamp(0.0, 1.5),
        gainHigh: high?.clamp(0.0, 1.5),
      );
    } else {
      _deckB = _deckB.copyWith(
        gainLow: low?.clamp(0.0, 1.5),
        gainMid: mid?.clamp(0.0, 1.5),
        gainHigh: high?.clamp(0.0, 1.5),
      );
    }
  }

  /// Sets bipolar filter position [-1.0, 1.0] for the specified deck.
  void setChannelFilter(String deckId, double position) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(filterPosition: position);
    } else {
      _fxB = _fxB.copyWith(filterPosition: position);
    }
  }

  /// Toggles delay effect on/off for the specified deck.
  void toggleChannelDelay(String deckId) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(isDelayActive: !_fxA.isDelayActive);
    } else {
      _fxB = _fxB.copyWith(isDelayActive: !_fxB.isDelayActive);
    }
  }

  /// Sets delay division for the specified deck.
  void setChannelDelayDivision(String deckId, DjDelayDivision division) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(delayDivision: division);
    } else {
      _fxB = _fxB.copyWith(delayDivision: division);
    }
  }

  /// Sets delay feedback and dry/wet balance.
  void setChannelDelayParams(
    String deckId, {
    double? feedback,
    double? dryWet,
  }) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(delayFeedback: feedback, delayDryWet: dryWet);
    } else {
      _fxB = _fxB.copyWith(delayFeedback: feedback, delayDryWet: dryWet);
    }
  }

  /// Toggles the BPM-synced Beat FX unit on/off for [deckId].
  void toggleBeatFx(String deckId) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(isBeatFxActive: !_fxA.isBeatFxActive);
    } else {
      _fxB = _fxB.copyWith(isBeatFxActive: !_fxB.isBeatFxActive);
    }
  }

  /// Selects the active Beat FX algorithm for [deckId].
  void setBeatFxType(String deckId, DjBeatFxType type) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(beatFxType: type);
    } else {
      _fxB = _fxB.copyWith(beatFxType: type);
    }
  }

  /// Sets the rhythmic beat division for Beat FX on [deckId].
  void setBeatFxDivision(String deckId, DjBeatFxDivision division) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(beatFxDivision: division);
    } else {
      _fxB = _fxB.copyWith(beatFxDivision: division);
    }
  }

  /// Adjusts Beat FX dry/wet mix and algorithm parameter [0.0, 1.0].
  void setBeatFxParams(String deckId, {double? dryWet, double? param}) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(beatFxDryWet: dryWet, beatFxParam: param);
    } else {
      _fxB = _fxB.copyWith(beatFxDryWet: dryWet, beatFxParam: param);
    }
  }

  /// Sets stereo reverb aux send level [0.0, 1.0] for the specified deck.
  void setDeckReverbSend(String deckId, double sendLevel) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(reverbSend: sendLevel);
    } else {
      _fxB = _fxB.copyWith(reverbSend: sendLevel);
    }
  }

  /// Sets soft-crossfaded EQ bypass for the specified deck.
  void setEqBypass(String deckId, bool bypassed) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(isEqBypassed: bypassed);
    } else {
      _fxB = _fxB.copyWith(isEqBypassed: bypassed);
    }
  }

  /// Sets soft-crossfaded bipolar filter bypass for the specified deck.
  void setFilterBypass(String deckId, bool bypassed) {
    if (deckId == 'A') {
      _fxA = _fxA.copyWith(isFilterBypassed: bypassed);
    } else {
      _fxB = _fxB.copyWith(isFilterBypassed: bypassed);
    }
  }

  DjDeckEntity _resolveDominantDeck() {
    if (_deckA.isPlaying && !_deckB.isPlaying) return _deckA;
    if (_deckB.isPlaying && !_deckA.isPlaying) return _deckB;
    return _crossfader.position > 0.0 ? _deckB : _deckA;
  }

  void _recordDeckCueMarker(
    DjDeckEntity deck, {
    required String source,
    int? nowMs,
  }) {
    _recorder = _recorder.recordCueMarker(
      deckId: deck.deckId,
      title: deck.trackTitle,
      performer: deck.artist,
      nowMs: nowMs ?? _recordingClock(),
      source: source,
    );
  }

  /// Starts live mix recording session and logs the initial cue marker.
  void startRecording(int nowMs, {DjSessionRecordingFormat? format}) {
    _recorder = _recorder.start(nowMs, format: format);
    final dominant = _resolveDominantDeck();
    _lastRecordedDominantDeckId = dominant.deckId;
    _recordDeckCueMarker(dominant, source: 'initial', nowMs: nowMs);
  }

  /// Pauses active live mix recording without closing the session.
  void pauseRecording(int nowMs) => _recorder = _recorder.pause(nowMs);

  /// Resumes a paused live mix recording session.
  void resumeRecording(int nowMs) => _recorder = _recorder.resume(nowMs);

  /// Updates the target lossless recording format.
  void setRecordingFormat(DjSessionRecordingFormat format) =>
      _recorder = _recorder.withFormat(format);

  /// Appends a cue sheet marker at the current recording offset.
  void addRecordingCueMarker({
    required String title,
    required String performer,
    String deckId = '',
    int? nowMs,
    String source = 'manual',
  }) {
    _recorder = _recorder.recordCueMarker(
      deckId: deckId,
      title: title,
      performer: performer,
      nowMs: nowMs ?? _recordingClock(),
      source: source,
    );
  }

  /// Builds a standard `.cue` sheet string for the current/completed recording.
  String buildRecordingCueSheet({
    required String audioFileName,
    String sessionTitle = 'Tunner Live DJ Set',
    String sessionPerformer = 'Tunner DJ',
  }) => DjSessionCueSheet(
    audioFileName: audioFileName,
    audioFileType: _recorder.format.cueFileType,
    sessionTitle: sessionTitle,
    sessionPerformer: sessionPerformer,
    markers: _recorder.cueMarkers,
  ).render();

  /// Appends an audio chunk to the active recording session.
  void appendRecordingChunk(Float32List chunk, int nowMs) {
    if (_recorder.isActivelyRecording) {
      _recorder = _recorder.appendChunk(chunk, nowMs);
    }
  }

  /// Stops live mix recording.
  void stopRecording() {
    _lastRecordedDominantDeckId = null;
    _recorder = _recorder.stop();
  }

  /// Clears recorded session.
  void clearRecording() {
    _lastRecordedDominantDeckId = null;
    _recorder = _recorder.clear();
  }

  /// Replaces the cue bank after restoring a track.
  void restoreHotCues(String deckId, DjHotCueBank bank) {
    final deck = deckId == 'A' ? _deckA : _deckB;
    final positions = Map<int, int>.fromEntries(
      bank.positions.entries.where(
        (entry) =>
            entry.key >= 1 &&
            entry.key <= DjHotCueBank.slotCount &&
            entry.value >= 0 &&
            entry.value <= deck.durationMs,
      ),
    );
    final updated = deck.copyWith(
      hotCues: positions,
      hotCueStyles: bank.styles,
    );
    if (deckId == 'A') {
      _deckA = updated;
    } else {
      _deckB = updated;
    }
  }

  /// Changes the appearance of an existing cue.
  void setHotCueStyle(String deckId, int slot, DjHotCueStyle style) {
    final deck = deckId == 'A' ? _deckA : _deckB;
    if (!deck.hotCues.containsKey(slot) ||
        slot < 1 ||
        slot > DjHotCueBank.slotCount) {
      return;
    }
    final styles = Map<int, DjHotCueStyle>.from(deck.hotCueStyles);
    final label = style.label.trim();
    if (label.isEmpty || style.color < 0 || style.color > 0xffffffff) return;
    styles[slot] = DjHotCueStyle(
      label: label.substring(0, label.length.clamp(0, 40)),
      color: style.color,
    );
    final updated = deck.copyWith(hotCueStyles: styles);
    if (deckId == 'A') {
      _deckA = updated;
    } else {
      _deckB = updated;
    }
  }

  void executeAction(DjAction action) =>
      DjPerformanceActions(this).executeAction(action);
  void setStemGain(String deck, DjStemType type, double gain) =>
      DjPerformanceActions(this).setStemGain(deck, type, gain);
  void toggleStem(String deck, DjStemType type) =>
      DjPerformanceActions(this).toggleStem(deck, type);
  void applyStemPreset(String deck, String preset) =>
      DjPerformanceActions(this).applyStemPreset(deck, preset);
  void setDeckCamelotKey(String deck, String key) =>
      DjPerformanceActions(this).setDeckCamelotKey(deck, key);
  void toggleKeyLock(String deck) =>
      DjPerformanceActions(this).toggleKeyLock(deck);
  void shiftPitchSemitones(String deck, int delta) =>
      DjPerformanceActions(this).shiftPitchSemitones(deck, delta);
  void syncKey(String deck) => DjPerformanceActions(this).syncKey(deck);
  void engageAutoLoop(String deck, double beats) =>
      DjPerformanceActions(this).engageAutoLoop(deck, beats);
  void setLoopBeats(String deck, double beats) =>
      DjPerformanceActions(this).setLoopBeats(deck, beats);
  void restoreLoopRoll(String deck, DjDeckEntity saved, int elapsedMs) =>
      DjPerformanceActions(this).restoreLoopRoll(deck, saved, elapsedMs);
  void toggleLoop(String deck) => DjPerformanceActions(this).toggleLoop(deck);
  void exitLoop(String deck) => DjPerformanceActions(this).exitLoop(deck);
  void halveLoop(String deck) => DjPerformanceActions(this).halveLoop(deck);
  void doubleLoop(String deck) => DjPerformanceActions(this).doubleLoop(deck);
  void beatJump(String deck, double beats) =>
      DjPerformanceActions(this).beatJump(deck, beats);
  void toggleSlipMode(String deck) =>
      DjPerformanceActions(this).toggleSlipMode(deck);
  void beginScratch(String deck) =>
      DjPerformanceActions(this).beginScratch(deck);
  void endScratch(String deck) => DjPerformanceActions(this).endScratch(deck);
  void advanceDeckPlayback(String deck, int ms) =>
      DjPerformanceActions(this).advanceDeckPlayback(deck, ms);
  void triggerSamplerPad(DjSamplerPadType pad) =>
      DjPerformanceActions(this).triggerSamplerPad(pad);
  void setSamplerVolume(double volume) =>
      DjPerformanceActions(this).setSamplerVolume(volume);
  void startSmartAutomix(
    AutomixDirection direction, {
    int durationBars = 8,
    bool enableBassSwap = true,
    bool allowPitchAlign = true,
    bool alignToPhrase = false,
    bool enableTempoRamp = false,
    int phraseBars = 8,
  }) => DjPerformanceActions(this).startSmartAutomix(
    direction,
    durationBars: durationBars,
    enableBassSwap: enableBassSwap,
    allowPitchAlign: allowPitchAlign,
    alignToPhrase: alignToPhrase,
    enableTempoRamp: enableTempoRamp,
    phraseBars: phraseBars,
  );
  void cancelSmartAutomix() => DjPerformanceActions(this).cancelSmartAutomix();
  void advanceAutomix(int ms) => DjPerformanceActions(this).advanceAutomix(ms);
  void toggleCueMonitor(String deck) =>
      DjPerformanceActions(this).toggleCueMonitor(deck);
  void toggleSplitCue() => DjPerformanceActions(this).toggleSplitCue();
  void setCueMasterMix(double mix) =>
      DjPerformanceActions(this).setCueMasterMix(mix);
}
