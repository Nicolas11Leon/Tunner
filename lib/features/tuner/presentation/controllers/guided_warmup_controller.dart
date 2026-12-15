import 'dart:async';

import 'tuner_vm_context.dart';

/// Controls the timed circle of fifths warmup and its drone.
class GuidedWarmupController {
  final TunerVmContext _ctx;

  GuidedWarmupController(this._ctx);

  static const List<int> _circleOfFifthsKeys = [
    0,
    7,
    2,
    9,
    4,
    11,
    6,
    1,
    8,
    3,
    10,
    5,
  ];

  void startGuidedWarmupRoutine() {
    _ctx.warmupTimer?.cancel();
    _ctx.isWarmupActive = true;
    _ctx.warmupRemainingSeconds = 300;
    _ctx.warmupStepIndex = 0;
    _ctx.droneConfig = _ctx.droneConfig.copyWith(
      rootNoteIndex: _circleOfFifthsKeys[0],
      includeFifth: true,
    );
    if (!_ctx.isRecording) {
      unawaited(_ctx.onToggleRecording?.call() ?? Future<void>.value());
    }
    if (!_ctx.audioSynthesizer.isDroneLoopPlaying) {
      unawaited(_ctx.onToggleDrone?.call() ?? Future<void>.value());
    } else {
      unawaited(_ctx.onRefreshDronePlayback?.call() ?? Future<void>.value());
    }
    _ctx.warmupTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ctx.isWarmupActive) return;
      _ctx.warmupRemainingSeconds--;
      if (_ctx.warmupRemainingSeconds <= 0) {
        stopGuidedWarmupRoutine();
        return;
      }
      final elapsed = 300 - _ctx.warmupRemainingSeconds;
      final nextStep = (elapsed ~/ 25).clamp(0, _circleOfFifthsKeys.length - 1);
      if (nextStep != _ctx.warmupStepIndex) {
        _ctx.warmupStepIndex = nextStep;
        _ctx.droneConfig = _ctx.droneConfig.copyWith(
          rootNoteIndex: _circleOfFifthsKeys[nextStep],
          includeFifth: true,
        );
        if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
          unawaited(
            _ctx.onRefreshDronePlayback?.call() ?? Future<void>.value(),
          );
        }
      }
      _ctx.notifyListeners();
    });
    _ctx.notifyListeners();
  }

  void stopGuidedWarmupRoutine() {
    _ctx.warmupTimer?.cancel();
    _ctx.warmupTimer = null;
    _ctx.isWarmupActive = false;
    _ctx.warmupRemainingSeconds = 0;
    if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
      unawaited(_ctx.onToggleDrone?.call() ?? Future<void>.value());
    }
    _ctx.notifyListeners();
  }
}
