part of 'media_vault_viewmodel.dart';

extension MediaVaultClipEditing on MediaVaultViewModel {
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

  void _refreshAfterClipEdit() {
    _invalidateMixdownCache();
    if (_playback.isPlaying) unawaited(_restartLiveAudioAtPlayhead());
    notifyListeners();
  }
}
