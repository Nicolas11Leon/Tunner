import 'native_audio_engine_ffi.dart';

abstract final class NativeAudioChannelDefaults {
  static int resolveTrackIndex(String normalizedId, int maxTracks) {
    switch (normalizedId) {
      case 'score_sequencer':
        return NativeAudioEngineFfi.trackSequencer;
      case 'metronome_click':
        return NativeAudioEngineFfi.trackMetronome;
      case 'instrument_note':
        return NativeAudioEngineFfi.trackPcmClips;
      case 'tuning_diapason':
        return NativeAudioEngineFfi.trackDiapason;
      case 'harmonic_drone':
        return NativeAudioEngineFfi.trackDrone;
      case 'timeline':
        return NativeAudioEngineFfi.trackTimeline;
      case 'dj_deck_a':
        return 7;
      case 'dj_deck_b':
        return 8;
      case 'practice_take':
        return NativeAudioEngineFfi.trackPracticeTake;
      case 'media-vault-preview':
        return maxTracks - 1;
      default:
        final hash = normalizedId.codeUnits.fold<int>(
          0,
          (acc, codeUnit) => (acc * 31 + codeUnit) & 0x7fffffff,
        );
        return 10 + (hash % (maxTracks - 11));
    }
  }

  static int resolveClipCategory(String normalizedId) {
    switch (normalizedId) {
      case 'harmonic_drone':
        return TunnerClipCategory.drone;
      case 'timeline':
        return TunnerClipCategory.timeline;
      case 'instrument_note':
        return TunnerClipCategory.sfxNote;
      default:
        return TunnerClipCategory.channel;
    }
  }
}
