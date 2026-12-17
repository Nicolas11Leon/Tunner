import 'dart:async';

import 'package:flutter/foundation.dart';

/// Owns the Media Vault playhead clock independently from its UI notifier.
class MediaVaultPlaybackController {
  MediaVaultPlaybackController({Stopwatch Function()? stopwatchFactory})
    : _stopwatchFactory = stopwatchFactory ?? Stopwatch.new;

  final Stopwatch Function() _stopwatchFactory;
  final ValueNotifier<int> playheadNotifier = ValueNotifier<int>(0);
  bool _isUiTelemetryVisible = false;
  bool _isPlaying = false;
  int _playheadMs = 0;
  int _anchorPlayheadMs = 0;
  int _segmentStartElapsedMs = 0;
  Stopwatch? _stopwatch;
  Timer? _timer;

  int get playheadMs => _playheadMs;
  bool get isPlaying => _isPlaying;
  bool get isTimerActive => _timer?.isActive ?? false;

  void setUiTelemetryVisible(bool visible) {
    if (_isUiTelemetryVisible == visible) return;
    _isUiTelemetryVisible = visible;
    if (visible) playheadNotifier.value = _playheadMs;
  }

  void start({
    required int Function() durationMs,
    required Future<void> Function(int fromMs) syncAudio,
    bool loop = true,
  }) {
    if (_isPlaying) return;
    _isPlaying = true;
    _anchorPlayheadMs = _playheadMs;
    final stopwatch = _stopwatchFactory()..start();
    _stopwatch = stopwatch;
    _segmentStartElapsedMs = stopwatch.elapsedMilliseconds;
    unawaited(syncAudio(_playheadMs));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final nowElapsedMs = stopwatch.elapsedMilliseconds;
      final rawDelta = nowElapsedMs - _segmentStartElapsedMs;
      final deltaMs = rawDelta < 0 ? 0 : rawDelta;
      final rawMs = _anchorPlayheadMs + deltaMs;
      final rawDuration = durationMs();
      final duration = rawDuration > 0 ? rawDuration : 16000;

      if (!loop && rawMs >= duration) {
        stop();
        _setPlayheadMs(duration);
        return;
      }

      if (rawMs >= duration) {
        final nextMs = rawMs % duration;
        _anchorPlayheadMs = nextMs;
        _segmentStartElapsedMs = nowElapsedMs;
        _setPlayheadMs(nextMs);
        if (_isPlaying) unawaited(syncAudio(nextMs));
        return;
      }

      _setPlayheadMs(rawMs);
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _stopwatch?.stop();
    _stopwatch = null;
    _isPlaying = false;
  }

  void reset() {
    _anchorPlayheadMs = 0;
    _segmentStartElapsedMs = _stopwatch?.elapsedMilliseconds ?? 0;
    _setPlayheadMs(0);
  }

  void seek(
    int targetMs, {
    int? maxDurationMs,
    required Future<void> Function() restartAudio,
  }) {
    final int clamped;
    if (maxDurationMs != null) {
      final upperBound = maxDurationMs > 0 ? maxDurationMs : 0;
      clamped = targetMs.clamp(0, upperBound);
    } else {
      clamped = targetMs < 0 ? 0 : targetMs;
    }
    _anchorPlayheadMs = clamped;
    _segmentStartElapsedMs = _stopwatch?.elapsedMilliseconds ?? 0;
    _setPlayheadMs(clamped);
    if (_isPlaying) unawaited(restartAudio());
  }

  void _setPlayheadMs(int value) {
    _playheadMs = value;
    if (_isUiTelemetryVisible) playheadNotifier.value = value;
  }
}
