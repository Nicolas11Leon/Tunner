import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/reverb/schroeder_reverb_engine.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'dj_deck_biquad_filter_state.dart';
import 'dj_preset_track_synthesizer.dart';
import 'dj_stem_isolation_entity.dart';
import 'dj_stem_isolation_processor.dart';
import 'dj_track_synthesizer.dart';

export 'dj_deck_biquad_filter_state.dart';
export 'dj_stem_isolation_processor.dart';

/// High-performance, deterministic stereo audio processor for the Virtual DJ Console.
///
/// Features:
/// - Equalizer 3-band filtering (LR4 crossover at 250 Hz / 2500 Hz)
/// - Bipolar sweep filter (-1.0 Low-Pass sweep down to 60 Hz, +1.0 High-Pass sweep up to 12000 Hz)
/// - Beat-synchronized delay line with bounded feedback (<= 0.80) and dry/wet blending
/// - 4-Stem isolation (LR4 4-band crossover + transient/harmonic + mid-side center vocal focus)
/// - Soft limiter (tanh saturation) to guarantee zero digital clipping at 0 dBFS.
class DjAudioProcessor {
  final int sampleRate;
  final StatefulDelayLine _delayLineA;
  final StatefulDelayLine _delayLineB;
  final DjDeckBiquadFilterState _filterStateA;
  final DjDeckBiquadFilterState _filterStateB;
  final SchroederReverbEngine _reverbEngine;
  final DjStemIsolationProcessor _stemProcessor;
  final DjPresetTrackSynthesizer _presetSynthesizer;
  final DjTrackSynthesizer _trackSynthesizer;

  DjAudioProcessor({this.sampleRate = 44100})
    : _delayLineA = StatefulDelayLine(maxDelaySamples: sampleRate * 2),
      _delayLineB = StatefulDelayLine(maxDelaySamples: sampleRate * 2),
      _filterStateA = DjDeckBiquadFilterState(sampleRate: sampleRate),
      _filterStateB = DjDeckBiquadFilterState(sampleRate: sampleRate),
      _reverbEngine = SchroederReverbEngine(
        sampleRate: sampleRate,
        roomSize: 0.65,
        damping: 0.35,
        wetMix: 0.35,
        dryMix: 1.0,
      ),
      _stemProcessor = DjStemIsolationProcessor(
        sampleRate: sampleRate,
        softLimit: _softLimit,
      ),
      _presetSynthesizer = DjPresetTrackSynthesizer(
        sampleRate: sampleRate,
        softLimit: _softLimit,
      ),
      _trackSynthesizer = DjTrackSynthesizer(
        sampleRate: sampleRate,
        softLimit: _softLimit,
      );

  StatefulDelayLine get delayLineA => _delayLineA;
  StatefulDelayLine get delayLineB => _delayLineB;
  SchroederReverbEngine get reverbEngine => _reverbEngine;

  void resetDeckFilterState(String deckId) {
    if (deckId.toUpperCase() == 'B') {
      _filterStateB.reset();
    } else {
      _filterStateA.reset();
    }
  }

  /// Processes and blends two input buffers into a unified output buffer
  /// using the calculated deck gains, persistent biquad EQ/FX, stems, reverb, and soft limiter.
  Float32List mixBuffers({
    required Float32List bufferA,
    required Float32List bufferB,
    required double gainA,
    required double gainB,
    double eqLowA = 1.0,
    double eqMidA = 1.0,
    double eqHighA = 1.0,
    double eqLowB = 1.0,
    double eqMidB = 1.0,
    double eqHighB = 1.0,
    DjStemIsolationEntity stemsA = const DjStemIsolationEntity(),
    DjStemIsolationEntity stemsB = const DjStemIsolationEntity(),
    double filterA = 0.0,
    double filterB = 0.0,
    bool delayActiveA = false,
    int delaySamplesA = 0,
    double delayFeedbackA = 0.4,
    double delayDryWetA = 0.5,
    bool delayActiveB = false,
    int delaySamplesB = 0,
    double delayFeedbackB = 0.4,
    double delayDryWetB = 0.5,
    double reverbSendA = 0.0,
    double reverbSendB = 0.0,
    bool usePersistentDelay = true,
  }) {
    var processedA = bufferA;
    if (!stemsA.isBypass) {
      processedA = applyStemIsolation(processedA, stemsA);
    }
    processedA = applyBipolarFilterForDeck('A', processedA, filterA);
    if (delayActiveA && delaySamplesA > 0) {
      processedA = usePersistentDelay
          ? _delayLineA.process(
              input: processedA,
              delaySamples: delaySamplesA,
              feedback: delayFeedbackA,
              dryWet: delayDryWetA,
            )
          : applyDelay(
              processedA,
              delaySamples: delaySamplesA,
              feedback: delayFeedbackA,
              dryWet: delayDryWetA,
            );
    } else if (usePersistentDelay) {
      _delayLineA.reset();
    }

    var processedB = bufferB;
    if (!stemsB.isBypass) {
      processedB = applyStemIsolation(processedB, stemsB);
    }
    processedB = applyBipolarFilterForDeck('B', processedB, filterB);
    if (delayActiveB && delaySamplesB > 0) {
      processedB = usePersistentDelay
          ? _delayLineB.process(
              input: processedB,
              delaySamples: delaySamplesB,
              feedback: delayFeedbackB,
              dryWet: delayDryWetB,
            )
          : applyDelay(
              processedB,
              delaySamples: delaySamplesB,
              feedback: delayFeedbackB,
              dryWet: delayDryWetB,
            );
    } else if (usePersistentDelay) {
      _delayLineB.reset();
    }

    processedA = apply3BandEqForDeck(
      'A',
      processedA,
      eqLow: eqLowA,
      eqMid: eqMidA,
      eqHigh: eqHighA,
    );
    processedB = apply3BandEqForDeck(
      'B',
      processedB,
      eqLow: eqLowB,
      eqMid: eqMidB,
      eqHigh: eqHighB,
    );

    final length = math.max(processedA.length, processedB.length);
    final output = Float32List(length);

    final double safeRevA = reverbSendA.clamp(0.0, 1.0);
    final double safeRevB = reverbSendB.clamp(0.0, 1.0);
    final bool hasReverb = (safeRevA > 0.001 || safeRevB > 0.001) && length > 0;

    Float32List? revIn;
    Float32List? revOutL;
    Float32List? revOutR;
    if (hasReverb) {
      revIn = Float32List(length);
      revOutL = Float32List(length);
      revOutR = Float32List(length);
      for (int i = 0; i < length; i++) {
        final sA = i < processedA.length
            ? processedA[i] * gainA * safeRevA
            : 0.0;
        final sB = i < processedB.length
            ? processedB[i] * gainB * safeRevB
            : 0.0;
        revIn[i] = sA + sB;
      }
      _reverbEngine.dryMix = 0.0;
      _reverbEngine.wetMix = 1.0;
      _reverbEngine.processStereo(revIn, revIn, revOutL, revOutR, length);
    }

    for (int i = 0; i < length; i++) {
      final sampleA = i < processedA.length ? processedA[i] : 0.0;
      final sampleB = i < processedB.length ? processedB[i] : 0.0;
      final revSample = hasReverb ? 0.5 * (revOutL![i] + revOutR![i]) : 0.0;

      final combined = (sampleA * gainA) + (sampleB * gainB) + revSample;
      output[i] = _softLimit(combined);
    }

    return output;
  }

  /// Applies persistent 3-band Linkwitz-Riley 4th-order biquad EQ for [deckId].
  Float32List apply3BandEqForDeck(
    String deckId,
    Float32List input, {
    double eqLow = 1.0,
    double eqMid = 1.0,
    double eqHigh = 1.0,
    bool? bypassed,
  }) {
    final state = deckId.toUpperCase() == 'B' ? _filterStateB : _filterStateA;
    return state.process3BandEq(
      input,
      eqLow: eqLow,
      eqMid: eqMid,
      eqHigh: eqHigh,
      bypassed: bypassed,
    );
  }

  /// Applies a true 3-band equalizer with persistent biquad state.
  Float32List apply3BandEq(
    Float32List input, {
    double eqLow = 1.0,
    double eqMid = 1.0,
    double eqHigh = 1.0,
  }) {
    return apply3BandEqForDeck(
      'A',
      input,
      eqLow: eqLow,
      eqMid: eqMid,
      eqHigh: eqHigh,
    );
  }

  /// Applies persistent resonant biquad bipolar filter for [deckId].
  Float32List applyBipolarFilterForDeck(
    String deckId,
    Float32List input,
    double position, {
    bool bypassed = false,
  }) {
    final state = deckId.toUpperCase() == 'B' ? _filterStateB : _filterStateA;
    return state.processBipolarFilter(input, position, bypassed: bypassed);
  }

  /// Applies a bipolar sweep filter to an audio buffer using persistent biquad state.
  Float32List applyBipolarFilter(Float32List input, double position) {
    return applyBipolarFilterForDeck('A', input, position);
  }

  /// Applies a synchronized delay line with bounded feedback and dry/wet balance.
  Float32List applyDelay(
    Float32List input, {
    required int delaySamples,
    double feedback = 0.40,
    double dryWet = 0.50,
  }) {
    if (delaySamples <= 0 || input.isEmpty) {
      return Float32List.fromList(input);
    }

    final safeFeedback = feedback.clamp(0.0, 0.80);
    final safeDryWet = dryWet.clamp(0.0, 1.0);
    final output = Float32List(input.length);
    final delayLine = Float32List(delaySamples);
    int ringIdx = 0;

    for (int i = 0; i < input.length; i++) {
      final dry = input[i];
      final delayed = delayLine[ringIdx];
      delayLine[ringIdx] = dry + delayed * safeFeedback;
      ringIdx = (ringIdx + 1) % delaySamples;
      output[i] = dry * (1.0 - safeDryWet) + delayed * safeDryWet;
    }

    return output;
  }

  /// Generates a synthetic demo groove buffer for testing and standalone demonstration.
  Float32List generateDemoGroove({
    required double bpm,
    required double frequencyHz,
    required int durationMs,
  }) => _presetSynthesizer.generateDemoGroove(
    bpm: bpm,
    frequencyHz: frequencyHz,
    durationMs: durationMs,
  );

  /// Sintetiza una particella instrumental individual ([InstrumentPartEntity]).
  Float32List synthesizeInstrumentPartTrack(
    SongPackage song,
    InstrumentPartEntity part, {
    required String deckId,
    int durationMs = 16000,
    bool includeBeatGroove = true,
  }) => _trackSynthesizer.synthesizeInstrumentPartTrack(
    song,
    part,
    deckId: deckId,
    durationMs: durationMs,
    includeBeatGroove: includeBeatGroove,
  );

  /// Synthesizes authentic polyphonic audio for any [SongPackage].
  Float32List synthesizeSongPackageTrack(
    SongPackage song, {
    required String deckId,
    int durationMs = 16000,
  }) => _trackSynthesizer.synthesizeSongPackageTrack(
    song,
    deckId: deckId,
    durationMs: durationMs,
  );

  /// Synthesizes distinct, genre-accurate audio for each club preset track.
  Float32List synthesizePresetTrack(
    String presetTitle, {
    required double bpm,
    required String deckId,
    int durationMs = 15000,
  }) => _presetSynthesizer.synthesizePresetTrack(
    presetTitle,
    bpm: bpm,
    deckId: deckId,
    durationMs: durationMs,
  );

  /// Applies real-time 4-Stem isolation (Bass, Drums, Vocals, Melody) using
  /// 4-band Linkwitz-Riley 4th-order crossovers, transient/harmonic separation,
  /// and complementary residual reconstruction.
  Float32List applyStemIsolation(
    Float32List input,
    DjStemIsolationEntity stems,
  ) => _stemProcessor.applyStemIsolation(input, stems);

  /// Applies stereo 4-Stem isolation with Mid-Side center-channel vocal focus.
  ({Float32List left, Float32List right}) applyStemIsolationStereo({
    required Float32List left,
    required Float32List right,
    required DjStemIsolationEntity stems,
  }) => _stemProcessor.applyStemIsolationStereo(
    left: left,
    right: right,
    stems: stems,
  );

  /// Encodes Split-Cue Stereo output for PCs with a single 3.5mm stereo jack:
  /// Left channel (even indices) = Master Mix, Right channel (odd indices) = Cue Monitor (PFL).
  Float32List encodeSplitCueStereo({
    required Float32List masterMono,
    required Float32List cueMono,
  }) {
    final frames = math.max(masterMono.length, cueMono.length);
    final interleaved = Float32List(frames * 2);
    for (int i = 0; i < frames; i++) {
      interleaved[i * 2] = i < masterMono.length
          ? _softLimit(masterMono[i])
          : 0.0;
      interleaved[(i * 2) + 1] = i < cueMono.length
          ? _softLimit(cueMono[i])
          : 0.0;
    }
    return interleaved;
  }

  static double _softLimit(double x) {
    const double threshold = 0.85;
    final double absX = x.abs();
    if (absX <= threshold) return x;
    final double excess = ((absX - threshold) / (1.0 - threshold)).clamp(
      0.0,
      20.0,
    );
    final double e2x = math.exp(2.0 * excess);
    final double shaped =
        threshold + (1.0 - threshold) * ((e2x - 1.0) / (e2x + 1.0));
    return x.isNegative ? -shaped : shaped;
  }
}
