/// Comandos de audio producidos por el patchbay, independientes del backend.
abstract interface class IPatchbayAudioSink {
  bool get isNativeAvailable;
  void setTrackRouteBus(int track, int bus);
  void setBusGainDb(int bus, double gainDb);
  void setTrackGainDb(int track, double gainDb);
  void setBusMute(int bus, bool muted);
  void setTrackMute(int track, bool muted);
  void setChannelRouting(String channelId, String target);
}
