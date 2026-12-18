enum EtudeStemChannel { drums, bass, harmony, guide }

class EtudeStemState {
  const EtudeStemState({
    required this.channel,
    this.gain = 0.85,
    this.muted = false,
    this.solo = false,
  });

  final EtudeStemChannel channel;
  final double gain;
  final bool muted;
  final bool solo;

  EtudeStemState copyWith({double? gain, bool? muted, bool? solo}) {
    return EtudeStemState(
      channel: channel,
      gain: gain != null ? gain.clamp(0.0, 1.0) : this.gain,
      muted: muted ?? this.muted,
      solo: solo ?? this.solo,
    );
  }
}

/// Independent 4-stem accompaniment mixer for the 10 Simulatable Etudes.
class EtudeMultitrackStemMixer {
  EtudeMultitrackStemMixer({required this.etudeId})
    : _stems = {
        for (final ch in EtudeStemChannel.values)
          ch: EtudeStemState(channel: ch),
      };

  final String etudeId;
  final Map<EtudeStemChannel, EtudeStemState> _stems;

  EtudeStemState stateOf(EtudeStemChannel ch) => _stems[ch]!;

  void setGain(EtudeStemChannel ch, double gain) {
    _stems[ch] = _stems[ch]!.copyWith(gain: gain);
  }

  void toggleMute(EtudeStemChannel ch) {
    final cur = _stems[ch]!;
    _stems[ch] = cur.copyWith(muted: !cur.muted);
  }

  void toggleSolo(EtudeStemChannel ch) {
    final cur = _stems[ch]!;
    _stems[ch] = cur.copyWith(solo: !cur.solo);
  }

  double effectiveGain(EtudeStemChannel ch) {
    final hasAnySolo = _stems.values.any((s) => s.solo);
    final st = _stems[ch]!;
    if (st.muted) return 0.0;
    if (hasAnySolo && !st.solo) return 0.0;
    return st.gain;
  }
}
