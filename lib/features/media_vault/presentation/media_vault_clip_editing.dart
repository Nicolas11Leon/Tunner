part of 'media_vault_viewmodel.dart';

extension MediaVaultClipEditing on MediaVaultViewModel {
  /// Changes only the visual height; clip times remain unchanged.
  void setTrackHeight(double height) {
    if (!height.isFinite) return;
    final next = height.clamp(56.0, 160.0);
    if (_trackHeight == next) return;
    _trackHeight = next;
    notifyListeners();
  }

  void setZoom(double pixelsPerSecond) {
    if (!pixelsPerSecond.isFinite) return;
    _pixelsPerSecond = pixelsPerSecond.clamp(30.0, 240.0);
    notifyListeners();
  }

  void splitClip({
    required String trackId,
    required String clipId,
    required int atMs,
  }) {
    _clipSequence++;
    _timeline = _timeline.splitClip(
      trackId: trackId,
      clipId: clipId,
      newClipId: 'clip_split_${_clipSequence}_$clipId',
      atMs: atMs,
    );
    _refreshAfterClipEdit();
  }

  void setClipMix({
    required String trackId,
    required String clipId,
    required double gain,
    required bool polarityInverted,
  }) {
    _timeline = _timeline.setClipMix(
      trackId: trackId,
      clipId: clipId,
      gain: gain,
      polarityInverted: polarityInverted,
    );
    _refreshAfterClipEdit();
  }

  void setClipFades({
    required String trackId,
    required String clipId,
    required ClipFadeEnvelope fades,
  }) {
    _timeline = _timeline.setClipFades(
      trackId: trackId,
      clipId: clipId,
      fades: fades,
    );
    _refreshAfterClipEdit();
  }

  void removeClip({required String trackId, required String clipId}) {
    _timeline = _timeline.removeClip(trackId: trackId, clipId: clipId);
    _refreshAfterClipEdit();
  }

  void _refreshAfterClipEdit() {
    _invalidateMixdownCache();
    if (_playback.isPlaying) unawaited(_restartLiveAudioAtPlayhead());
    notifyListeners();
  }
}
