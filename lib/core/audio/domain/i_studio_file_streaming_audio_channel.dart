/// Optional channel capability for playback from a local file with bounded PCM buffering.
abstract interface class IStudioFileStreamingAudioChannel {
  Future<void> loadFileStreamSource({
    required String filePath,
    bool loop = false,
    String? title,
    Duration? duration,
  });
}
