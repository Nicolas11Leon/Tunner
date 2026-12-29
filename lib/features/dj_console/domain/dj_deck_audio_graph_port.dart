import 'dj_channel_fx_entity.dart';
import 'i_dj_deck_audio_player.dart';

/// Contrato opcional de capacidades DSP en tiempo real sobre el grafo de audio
/// para implementaciones de [IDjDeckAudioPlayer].
abstract interface class IDjDeckAudioGraphFx implements IDjDeckAudioPlayer {
  Future<void> setDeckGainDb(String deckId, double gainDb);

  Future<void> setDeckEq(
    String deckId, {
    required double low,
    required double mid,
    required double high,
    bool killLow = false,
    bool killMid = false,
    bool killHigh = false,
    bool bypassed = false,
  });

  Future<void> setDeckFilter(
    String deckId,
    double position, {
    bool bypassed = false,
  });

  Future<void> setDeckDelay(
    String deckId, {
    required bool active,
    required double delaySeconds,
    double feedback = 0.40,
    double dryWet = 0.35,
  });

  Future<void> setDeckBeatFx(
    String deckId, {
    required DjBeatFxType type,
    required bool active,
    required double bpm,
    required double beatFactor,
    double dryWet = 0.50,
    double param = 0.45,
  });

  Future<void> setDeckReverbSend(
    String deckId, {
    required double sendLevel,
    double roomSize = 0.65,
    double damping = 0.35,
  });

  Future<void> setDeckTimePitch(
    String deckId, {
    required bool keyLock,
    required double tempoRatio,
    int pitchSemitones = 0,
  });

  Future<void> setDeckLoop(String deckId, bool loop);

  bool isDeckLooping(String deckId);
}
