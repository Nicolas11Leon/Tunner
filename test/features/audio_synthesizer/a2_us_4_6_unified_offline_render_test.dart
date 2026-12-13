import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_synth_voice.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_export_entity.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/synth_drone_mcp_module.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
part 'a2_us_4_6_unified_offline_render_extra_tests.dart';

double _rms(List<double> samples) {
  if (samples.isEmpty) return 0.0;
  double sumSq = 0.0;
  for (final s in samples) {
    sumSq += s * s;
  }
  return math.sqrt(sumSq / samples.length);
}

double _normalizedCrossCorrelation(Float64List a, Float64List b) {
  final n = math.min(a.length, b.length);
  if (n == 0) return 0.0;
  double dot = 0.0;
  double normA = 0.0;
  double normB = 0.0;
  for (int i = 0; i < n; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA <= 1e-12 || normB <= 1e-12) return 0.0;
  return dot / math.sqrt(normA * normB);
}

FullSongScore _buildFourPartOrchestralScore() {
  final ts = TimeSignature(4, 4);
  return FullSongScore(
    metadata: const SongMetadata(
      title: 'Quartet With Percussion',
      composer: 'Tunner QA',
      initialTempo: 120.0,
    ),
    parts: [
      Part(
        id: 'piano_lead',
        instrumentId: 'acoustic_grand_piano',
        gmProgram: 0,
        bank: 0,
        channel: 0,
        pan: -0.8,
        volume: 0.9,
        staves: const [StaveConfig(clef: ClefType.treble)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.parse('A0'),
          maxPitch: SpelledPitch.parse('C8'),
        ),
        measures: [
          TheoryMeasure(
            measureNumber: 1,
            timeSignature: ts,
            voices: {
              1: [
                ExpressiveNote(
                  pitch: SpelledPitch.parse('C4'),
                  duration: MusicalDuration.half,
                  velocity: 100,
                ),
                ExpressiveNote(
                  pitch: SpelledPitch.parse('E4'),
                  duration: MusicalDuration.half,
                  velocity: 100,
                ),
              ],
            },
          ),
        ],
      ),
      Part(
        id: 'flute_top',
        instrumentId: 'flute',
        gmProgram: 73,
        bank: 0,
        channel: 1,
        pan: 0.75,
        volume: 0.85,
        staves: const [StaveConfig(clef: ClefType.treble)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.parse('C4'),
          maxPitch: SpelledPitch.parse('C7'),
        ),
        measures: [
          TheoryMeasure(
            measureNumber: 1,
            timeSignature: ts,
            voices: {
              1: [
                ExpressiveNote(
                  pitch: SpelledPitch.parse('G5'),
                  duration: MusicalDuration.quarter,
                  velocity: 105,
                ),
                ExpressiveNote(
                  pitch: SpelledPitch.parse('A5'),
                  duration: MusicalDuration.quarter,
                  velocity: 105,
                ),
                ExpressiveNote(
                  pitch: SpelledPitch.parse('B5'),
                  duration: MusicalDuration.half,
                  velocity: 105,
                ),
              ],
            },
          ),
        ],
      ),
      Part(
        id: 'cello_bass',
        instrumentId: 'cello',
        gmProgram: 42,
        bank: 0,
        channel: 2,
        pan: -0.35,
        volume: 0.85,
        staves: const [StaveConfig(clef: ClefType.bass)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.parse('C2'),
          maxPitch: SpelledPitch.parse('C5'),
        ),
        measures: [
          TheoryMeasure(
            measureNumber: 1,
            timeSignature: ts,
            voices: {
              1: [
                ExpressiveNote(
                  pitch: SpelledPitch.parse('C3'),
                  duration: MusicalDuration.half,
                  velocity: 100,
                ),
                ExpressiveNote(
                  pitch: SpelledPitch.parse('G2'),
                  duration: MusicalDuration.half,
                  velocity: 100,
                ),
              ],
            },
          ),
        ],
      ),
      Part(
        id: 'drum_kit',
        instrumentId: 'standard_kit',
        gmProgram: 0,
        bank: 128,
        channel: 9,
        pan: 0.9,
        volume: 0.9,
        staves: const [StaveConfig(clef: ClefType.percussion, lineCount: 5)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.fromMidi(35),
          maxPitch: SpelledPitch.fromMidi(81),
        ),
        measures: [
          TheoryMeasure(
            measureNumber: 1,
            timeSignature: ts,
            voices: {
              1: [
                ExpressiveNote(
                  midiKey: 36, // Bass Drum 1
                  duration: MusicalDuration.quarter,
                  velocity: 115,
                ),
                ExpressiveNote(
                  midiKey: 38, // Acoustic Snare
                  duration: MusicalDuration.quarter,
                  velocity: 115,
                ),
                ExpressiveNote(
                  midiKey: 36,
                  duration: MusicalDuration.quarter,
                  velocity: 115,
                ),
                ExpressiveNote(
                  midiKey: 42, // Closed Hi-Hat
                  duration: MusicalDuration.quarter,
                  velocity: 110,
                ),
              ],
            },
          ),
        ],
      ),
    ],
    measures: const [],
    form: const SongForm(sections: []),
    chordTrack: ChordTrack(entries: {}),
  );
}

const sf2AssetPath = 'assets/soundfonts/TimGM6mb.sf2';

void main() {
  group('A2-US-4.6 Dedicated Offline Pool Isolation', () {
    test(
      'TinySoundFont offline render runs in dedicated pool without altering live synth state or voices',
      () {
        final sf2Service = SoundFontSynthesizerService.fromSoundFontFile(
          sf2AssetPath,
          sampleRate: 44100,
          maxVoices: 64,
        );
        addTearDown(sf2Service.dispose);

        // Configure live state and trigger an active live note
        sf2Service.selectPreset(bank: 0, patch: 48); // String Ensemble 1
        final liveTiny = sf2Service.nativeTinySoundFont!;
        liveTiny.noteOn(bank: 0, preset: 48, midiKey: 60, velocity: 0.85);
        final liveVoicesBefore = liveTiny.activeVoiceCount;
        expect(liveVoicesBefore, greaterThan(0));
        expect(liveTiny.sampleRate, equals(44100));

        // Render a multi-part score offline at a DIFFERENT sample rate (48000 Hz)
        final fullScore = _buildFourPartOrchestralScore();
        const renderer = OfflineScoreWavRenderer();
        final offlineWav = renderer.renderFullSongToWav(
          score: fullScore,
          sampleRate: 48000,
          soundFontService: sf2Service,
        );

        final decoded = OfflineWavDecoder.decodeStrict(offlineWav);
        expect(decoded.sampleRate, equals(48000));
        expect(decoded.channels, equals(2));
        expect(_rms(decoded.channelSamples[0]), greaterThan(0.01));
        expect(_rms(decoded.channelSamples[1]), greaterThan(0.01));

        // Live pool state MUST remain completely untouched
        expect(liveTiny.activeVoiceCount, equals(liveVoicesBefore));
        expect(liveTiny.sampleRate, equals(44100));
        expect(sf2Service.activeBank, equals(0));
        expect(sf2Service.activePatch, equals(48));
      },
    );

    test(
      'PolyphonicVoicePool offline render runs in isolated clone without panic or mutating live pool',
      () {
        final livePool = PolyphonicVoicePool(
          sampleRate: 44100.0,
          defaultWaveform: SynthWaveform.sawtooth,
        );
        livePool.noteOn(60, 0.9);
        expect(livePool.activeVoiceCount, equals(1));

        const renderer = OfflineScoreWavRenderer();
        final wav = renderer.renderEventsToWav(
          events: const [
            OfflineNoteEvent(
              startSeconds: 0.0,
              durationSeconds: 0.25,
              midiPitch: 69,
              velocity: 100,
            ),
          ],
          totalDurationSeconds: 0.35,
          sampleRate: 48000,
          polyphonicPool: livePool,
        );

        final decoded = OfflineWavDecoder.decodeStrict(wav);
        expect(decoded.sampleRate, equals(48000));
        expect(_rms(decoded.samples), greaterThan(0.01));

        // Live pool must NOT be panicked or switched to 48000 Hz
        expect(livePool.activeVoiceCount, equals(1));
        expect(livePool.sampleRate, equals(44100.0));
        expect(livePool.waveform, equals(SynthWaveform.sawtooth));
      },
    );
  });

  group('A2-US-4.6 Independent Stereo Stems per Part with Real GM & Pan', () {
    test(
      'renders independent stereo stem WAV per Part (>= 3 tracks + bank 128 percussion) with real GM program and pan',
      () {
        final sf2Service = SoundFontSynthesizerService.fromSoundFontFile(
          sf2AssetPath,
          sampleRate: 44100,
        );
        addTearDown(sf2Service.dispose);

        final score = _buildFourPartOrchestralScore();
        const synth = StemAudioSynthesizer();

        final bundle = synth.exportFullSongStemsAndMidi(
          score: score,
          soundFontService: sf2Service,
          config: const StemExportConfig(
            sampleRate: 44100,
            includeMasterMixdown: true,
            includeIndividualStems: true,
            includeMidiFile: true,
          ),
        );

        final stemFiles = bundle.files
            .where((f) => f.fileName.startsWith('stem_'))
            .toList(growable: false);
        expect(stemFiles.length, equals(4));

        // Every individual stem MUST be stereo (2 channels), never mono downmix
        final decodedByPart = <String, DecodedWavAudio>{};
        for (final part in score.parts) {
          final file = stemFiles.firstWhere(
            (f) => f.fileName.contains(part.id),
          );
          final decoded = OfflineWavDecoder.decodeStrict(file.bytes);
          expect(
            decoded.channels,
            equals(2),
            reason: 'Stem for ${part.id} must be stereo (2 channels)',
          );
          decodedByPart[part.id] = decoded;
        }

        // Verify real stereo panning on each part
        final piano = decodedByPart['piano_lead']!; // pan = -0.8 (left)
        expect(
          _rms(piano.channelSamples[0]),
          greaterThan(_rms(piano.channelSamples[1]) * 1.5),
        );

        final flute = decodedByPart['flute_top']!; // pan = +0.75 (right)
        expect(
          _rms(flute.channelSamples[1]),
          greaterThan(_rms(flute.channelSamples[0]) * 1.5),
        );

        final cello = decodedByPart['cello_bass']!; // part >= 3, pan = -0.35
        expect(
          _rms(cello.channelSamples[0]),
          greaterThan(_rms(cello.channelSamples[1]) * 1.15),
        );
        // Cello (part 3) must NOT be a transposed clone of Piano (part 1)
        expect(
          _normalizedCrossCorrelation(piano.samples, cello.samples).abs(),
          lessThan(0.6),
        );

        final drums = decodedByPart['drum_kit']!; // bank 128, pan = +0.9
        expect(_rms(drums.channelSamples[1]), greaterThan(0.01));
        expect(
          _rms(drums.channelSamples[1]),
          greaterThan(_rms(drums.channelSamples[0]) * 2.0),
        );

        // Verify master mixdown is stereo and non-empty
        final masterFile = bundle.files.firstWhere(
          (f) => f.fileName.contains('master_mixdown.wav'),
        );
        final masterDecoded = OfflineWavDecoder.decodeStrict(masterFile.bytes);
        expect(masterDecoded.channels, equals(2));
        expect(_rms(masterDecoded.channelSamples[0]), greaterThan(0.02));
        expect(_rms(masterDecoded.channelSamples[1]), greaterThan(0.02));
      },
    );

    test(
      'distinct GM programs on identical notes produce measurably different timbres via TinySoundFont',
      () {
        final sf2Service = SoundFontSynthesizerService.fromSoundFontFile(
          sf2AssetPath,
          sampleRate: 44100,
        );
        addTearDown(sf2Service.dispose);

        final ts = TimeSignature(4, 4);
        FullSongScore makeSinglePartScore(int gmProgram) => FullSongScore(
          metadata: const SongMetadata(
            title: 'Timbre Check',
            initialTempo: 120.0,
          ),
          parts: [
            Part(
              id: 'solo',
              instrumentId: 'inst_$gmProgram',
              gmProgram: gmProgram,
              bank: 0,
              channel: 0,
              pan: 0.0,
              staves: const [StaveConfig(clef: ClefType.treble)],
              transposition: Interval.unison,
              range: Range(
                minPitch: SpelledPitch.parse('C2'),
                maxPitch: SpelledPitch.parse('C7'),
              ),
              measures: [
                TheoryMeasure(
                  measureNumber: 1,
                  timeSignature: ts,
                  voices: {
                    1: [
                      ExpressiveNote(
                        pitch: SpelledPitch.parse('A4'),
                        duration: MusicalDuration.whole,
                        velocity: 100,
                      ),
                    ],
                  },
                ),
              ],
            ),
          ],
          measures: const [],
          form: const SongForm(sections: []),
          chordTrack: ChordTrack(entries: {}),
        );

        const renderer = OfflineScoreWavRenderer();
        final pianoRes = renderer.renderFullSong(
          score: makeSinglePartScore(0),
          soundFontService: sf2Service,
        );
        final fluteRes = renderer.renderFullSong(
          score: makeSinglePartScore(73),
          soundFontService: sf2Service,
        );

        final pianoSamples = pianoRes.partStems.single.stereo.left;
        final fluteSamples = fluteRes.partStems.single.stereo.left;
        expect(
          _normalizedCrossCorrelation(pianoSamples, fluteSamples).abs(),
          lessThan(0.75),
        );
      },
    );
  });

  _registerWavCodecAndMcpGroups();
}
