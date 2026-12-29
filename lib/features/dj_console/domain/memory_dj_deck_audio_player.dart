import 'dart:typed_data';
import 'dj_channel_fx_entity.dart';
import 'dj_deck_audio_graph_port.dart';
import 'dj_fader_law.dart';
import 'i_dj_deck_audio_player.dart';
import 'dj_local_file_analysis.dart';

/// Implementacion en memoria de [IDjDeckAudioPlayer] e [IDjDeckAudioGraphFx]
/// para pruebas unitarias y entornos sin hardware de audio.
class MemoryDjDeckAudioPlayer
    implements IDjDeckAudioPlayer, IDjDeckAudioGraphFx {
  bool isPlayingA = false;
  bool isPlayingB = false;
  double volumeA = 1.0;
  double volumeB = 1.0;
  double gainDbA = 0.0;
  double gainDbB = 0.0;
  double playbackRateA = 1.0;
  double playbackRateB = 1.0;
  Duration positionA = Duration.zero;
  Duration positionB = Duration.zero;
  String? loadedPathA;
  String? loadedPathB;
  String? loadedTitleA;
  String? loadedTitleB;
  Uint8List? loadedBytesA;
  Uint8List? loadedBytesB;

  bool isLoopingA = false;
  bool isLoopingB = false;

  double eqLowA = 1.0;
  double eqMidA = 1.0;
  double eqHighA = 1.0;
  double eqLowB = 1.0;
  double eqMidB = 1.0;
  double eqHighB = 1.0;
  bool eqBypassedA = false;
  bool eqBypassedB = false;

  double filterA = 0.0;
  double filterB = 0.0;
  bool filterBypassedA = false;
  bool filterBypassedB = false;

  bool delayActiveA = false;
  bool delayActiveB = false;
  double delaySecondsA = 0.0;
  double delaySecondsB = 0.0;

  DjBeatFxType beatFxTypeA = DjBeatFxType.echo;
  DjBeatFxType beatFxTypeB = DjBeatFxType.echo;
  bool beatFxActiveA = false;
  bool beatFxActiveB = false;
  double beatFxBpmA = 120.0;
  double beatFxBpmB = 120.0;
  double beatFxFactorA = 0.5;
  double beatFxFactorB = 0.5;
  double beatFxDryWetA = 0.5;
  double beatFxDryWetB = 0.5;
  double beatFxParamA = 0.45;
  double beatFxParamB = 0.45;

  double reverbSendA = 0.0;
  double reverbSendB = 0.0;

  bool keyLockA = true;
  bool keyLockB = true;
  double tempoRatioA = 1.0;
  double tempoRatioB = 1.0;
  int pitchSemitonesA = 0;
  int pitchSemitonesB = 0;

  @override
  bool isDeckPlaying(String deckId) {
    return deckId.toUpperCase() == 'A' ? isPlayingA : isPlayingB;
  }

  @override
  bool isDeckLooping(String deckId) {
    return deckId.toUpperCase() == 'A' ? isLoopingA : isLoopingB;
  }

  @override
  Future<bool> supportsLocalFilePath(String filePath) async => false;

  @override
  Future<DjLocalFileAnalysis?> analyzeLocalFile(String filePath) async => null;

  @override
  Future<void> loadDeckTrack(
    String deckId, {
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    double? bpm,
    bool loop = false,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      loadedPathA = filePath;
      loadedTitleA = title;
      loadedBytesA = wavBytes;
      isPlayingA = false;
      isLoopingA = loop;
    } else {
      loadedPathB = filePath;
      loadedTitleB = title;
      loadedBytesB = wavBytes;
      isPlayingB = false;
      isLoopingB = loop;
    }
  }

  @override
  Future<void> playDeck(String deckId) async {
    if (deckId.toUpperCase() == 'A') {
      isPlayingA = true;
    } else {
      isPlayingB = true;
    }
  }

  @override
  Future<void> pauseDeck(String deckId) async {
    if (deckId.toUpperCase() == 'A') {
      isPlayingA = false;
    } else {
      isPlayingB = false;
    }
  }

  @override
  Future<void> seekDeck(String deckId, Duration position) async {
    if (deckId.toUpperCase() == 'A') {
      positionA = position;
    } else {
      positionB = position;
    }
  }

  @override
  Future<void> setDeckVolume(String deckId, double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    if (deckId.toUpperCase() == 'A') {
      volumeA = clamped;
      gainDbA = DjFaderLaw.linearToDb(clamped);
    } else {
      volumeB = clamped;
      gainDbB = DjFaderLaw.linearToDb(clamped);
    }
  }

  @override
  Future<void> setDeckGainDb(String deckId, double gainDb) async {
    final clampedDb = gainDb.clamp(DjFaderLaw.silenceDb, 24.0);
    final linear = DjFaderLaw.dbToLinear(clampedDb).clamp(0.0, 1.0);
    if (deckId.toUpperCase() == 'A') {
      gainDbA = clampedDb;
      volumeA = linear;
    } else {
      gainDbB = clampedDb;
      volumeB = linear;
    }
  }

  @override
  Future<void> setDeckPlaybackRate(String deckId, double rate) async {
    if (deckId.toUpperCase() == 'A') {
      playbackRateA = rate.clamp(0.2, 3.0);
      tempoRatioA = rate;
    } else {
      playbackRateB = rate.clamp(0.2, 3.0);
      tempoRatioB = rate;
    }
  }

  @override
  Future<void> setDeckEq(
    String deckId, {
    required double low,
    required double mid,
    required double high,
    bool killLow = false,
    bool killMid = false,
    bool killHigh = false,
    bool bypassed = false,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      eqLowA = killLow ? 0.0 : low;
      eqMidA = killMid ? 0.0 : mid;
      eqHighA = killHigh ? 0.0 : high;
      eqBypassedA = bypassed;
    } else {
      eqLowB = killLow ? 0.0 : low;
      eqMidB = killMid ? 0.0 : mid;
      eqHighB = killHigh ? 0.0 : high;
      eqBypassedB = bypassed;
    }
  }

  @override
  Future<void> setDeckFilter(
    String deckId,
    double position, {
    bool bypassed = false,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      filterA = position.clamp(-1.0, 1.0);
      filterBypassedA = bypassed;
    } else {
      filterB = position.clamp(-1.0, 1.0);
      filterBypassedB = bypassed;
    }
  }

  @override
  Future<void> setDeckDelay(
    String deckId, {
    required bool active,
    required double delaySeconds,
    double feedback = 0.40,
    double dryWet = 0.35,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      delayActiveA = active;
      delaySecondsA = delaySeconds;
    } else {
      delayActiveB = active;
      delaySecondsB = delaySeconds;
    }
  }

  @override
  Future<void> setDeckBeatFx(
    String deckId, {
    required DjBeatFxType type,
    required bool active,
    required double bpm,
    required double beatFactor,
    double dryWet = 0.50,
    double param = 0.45,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      beatFxTypeA = type;
      beatFxActiveA = active;
      beatFxBpmA = bpm;
      beatFxFactorA = beatFactor;
      beatFxDryWetA = dryWet.clamp(0.0, 1.0);
      beatFxParamA = param.clamp(0.0, 1.0);
    } else {
      beatFxTypeB = type;
      beatFxActiveB = active;
      beatFxBpmB = bpm;
      beatFxFactorB = beatFactor;
      beatFxDryWetB = dryWet.clamp(0.0, 1.0);
      beatFxParamB = param.clamp(0.0, 1.0);
    }
  }

  @override
  Future<void> setDeckReverbSend(
    String deckId, {
    required double sendLevel,
    double roomSize = 0.65,
    double damping = 0.35,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      reverbSendA = sendLevel.clamp(0.0, 1.0);
    } else {
      reverbSendB = sendLevel.clamp(0.0, 1.0);
    }
  }

  @override
  Future<void> setDeckTimePitch(
    String deckId, {
    required bool keyLock,
    required double tempoRatio,
    int pitchSemitones = 0,
  }) async {
    if (deckId.toUpperCase() == 'A') {
      keyLockA = keyLock;
      tempoRatioA = tempoRatio;
      playbackRateA = tempoRatio.clamp(0.2, 3.0);
      pitchSemitonesA = pitchSemitones;
    } else {
      keyLockB = keyLock;
      tempoRatioB = tempoRatio;
      playbackRateB = tempoRatio.clamp(0.2, 3.0);
      pitchSemitonesB = pitchSemitones;
    }
  }

  @override
  Future<void> setDeckLoop(String deckId, bool loop) async {
    if (deckId.toUpperCase() == 'A') {
      isLoopingA = loop;
    } else {
      isLoopingB = loop;
    }
  }

  @override
  void dispose() {
    isPlayingA = false;
    isPlayingB = false;
  }
}
