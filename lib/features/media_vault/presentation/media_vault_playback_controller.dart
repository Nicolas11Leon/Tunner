import 'dart:async';

import 'package:flutter/foundation.dart';

/// Owns the Media Vault playhead clock independently from its UI notifier.
class MediaVaultPlaybackController {
  final ValueNotifier<int> playheadNotifier = ValueNotifier<int>(0);
  bool _isUiTelemetryVisible = false;
  bool _isPlaying = false;
  int _playheadMs = 0;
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
    unawaited(syncAudio(_playheadMs));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final duration = durationMs() > 0 ? durationMs() : 16000;
      if (!loop && _playheadMs + 33 >= duration) {
        stop();
        _setPlayheadMs(duration);
        return;
      }
      final nextMs = (_playheadMs + 33) % duration;
      final looped = nextMs < _playheadMs;
      _setPlayheadMs(nextMs);
      if (looped && _isPlaying) unawaited(syncAudio(0));
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _isPlaying = false;
  }

  void reset() => _setPlayheadMs(0);

  void seek(int targetMs, {required Future<void> Function() restartAudio}) {
    _setPlayheadMs(targetMs.clamp(0, 600000));
    if (_isPlaying) unawaited(restartAudio());
  }

  void _setPlayheadMs(int value) {
    _playheadMs = value;
    if (_isUiTelemetryVisible) playheadNotifier.value = value;
  }
}
