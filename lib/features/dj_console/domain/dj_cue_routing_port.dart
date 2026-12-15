/// Controls the physical stereo output matrix for DJ pre-listening.
abstract interface class IDjCueRoutingPlayer {
  bool get supportsSplitCue;
  void setSplitCue({
    required bool enabled,
    required bool cueA,
    required bool cueB,
  });
}
