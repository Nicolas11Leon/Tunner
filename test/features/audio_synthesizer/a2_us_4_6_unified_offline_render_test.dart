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
    chordTrack: const ChordTrack(entries: {}),
  );
}

void main() {
  const sf2AssetPath = 'assets/soundfonts/TimGM6mb.sf2';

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
          chordTrack: const ChordTrack(entries: {}),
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

  group('A2-US-4.6 Canonical WAV Formats & TPDF Dither', () {
    test(
      'encodes and decodes 16-bit PCM, 24-bit PCM and 32-bit IEEE float with TPDF dither only on integer PCM',
      () {
        const sampleRate = 44100;
        const frames = 4096;
        final left = Float64List(frames);
        final right = Float64List(frames);
        for (int i = 0; i < frames; i++) {
          final phase = 2.0 * math.pi * 440.0 * i / sampleRate;
          left[i] = 0.25 * math.sin(phase);
          right[i] = 0.25 * math.cos(phase);
        }

        final wav16 = CanonicalWavCodec.encodeStereo(
          left: left,
          right: right,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
          enableTpdfDither: true,
        );
        final wav24 = CanonicalWavCodec.encodeStereo(
          left: left,
          right: right,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm24,
          enableTpdfDither: true,
        );
        final wav32f = CanonicalWavCodec.encodeStereo(
          left: left,
          right: right,
          sampleRate: sampleRate,
          format: WavSampleFormat.ieeeFloat32,
        );

        final dec16 = OfflineWavDecoder.decodeStrict(wav16);
        final dec24 = OfflineWavDecoder.decodeStrict(wav24);
        final dec32f = OfflineWavDecoder.decodeStrict(wav32f);

        expect(dec16.audioFormat, equals(OfflineWavDecoder.formatPcm));
        expect(dec16.bitsPerSample, equals(16));
        expect(dec16.channels, equals(2));

        expect(dec24.audioFormat, equals(OfflineWavDecoder.formatPcm));
        expect(dec24.bitsPerSample, equals(24));
        expect(dec24.channels, equals(2));

        expect(dec32f.audioFormat, equals(OfflineWavDecoder.formatIeeeFloat));
        expect(dec32f.bitsPerSample, equals(32));
        expect(dec32f.isFloat, isTrue);
        expect(dec32f.channels, equals(2));

        double maxErr(DecodedWavAudio dec) {
          double worst = 0.0;
          for (int i = 0; i < frames; i++) {
            final errL = (dec.channelSamples[0][i] - left[i]).abs();
            final errR = (dec.channelSamples[1][i] - right[i]).abs();
            if (errL > worst) worst = errL;
            if (errR > worst) worst = errR;
          }
          return worst;
        }

        final err16 = maxErr(dec16);
        final err24 = maxErr(dec24);
        final err32f = maxErr(dec32f);

        expect(err32f, lessThan(1e-6));
        expect(err24, lessThan(1e-6 * 2));
        expect(err24, lessThan(err16));
        expect(err16, lessThan(1e-4));

        // Verify TPDF statistical properties on zero input (mean ~ 0, variance ~ 1/6 LSB^2)
        final zeros = Float64List(20000);
        final dithered16 = CanonicalWavCodec.encodeMono(
          zeros,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
          enableTpdfDither: true,
        );
        final undithered16 = CanonicalWavCodec.encodeMono(
          zeros,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
          enableTpdfDither: false,
        );
        final dithered24 = CanonicalWavCodec.encodeMono(
          zeros,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm24,
          enableTpdfDither: true,
        );
        final floatSilence = CanonicalWavCodec.encodeMono(
          zeros,
          sampleRate: sampleRate,
          format: WavSampleFormat.ieeeFloat32,
          enableTpdfDither: true, // must be ignored for ieeeFloat32
        );

        final decDith16 = OfflineWavDecoder.decodeStrict(dithered16);
        final decUndith16 = OfflineWavDecoder.decodeStrict(undithered16);
        final decDith24 = OfflineWavDecoder.decodeStrict(dithered24);
        final decFloatSilence = OfflineWavDecoder.decodeStrict(floatSilence);

        // Undithered zeros stay strictly zero; float32 ignores dither and stays strictly zero
        expect(decUndith16.samples.every((s) => s == 0.0), isTrue);
        expect(decFloatSilence.samples.every((s) => s == 0.0), isTrue);

        // 16-bit & 24-bit TPDF dithered zeros have bounded +-1 LSB values and zero DC bias
        double mean16 = 0.0;
        int nonZero16 = 0;
        for (final s in decDith16.samples) {
          final lsb = s * 32768.0;
          expect(lsb.abs(), lessThanOrEqualTo(1.01));
          if (lsb != 0.0) nonZero16++;
          mean16 += lsb;
        }
        mean16 /= decDith16.samples.length;
        expect(nonZero16, greaterThan(1000));
        expect(mean16.abs(), lessThan(0.03));

        double mean24 = 0.0;
        int nonZero24 = 0;
        for (final s in decDith24.samples) {
          final lsb = s * 8388608.0;
          expect(lsb.abs(), lessThanOrEqualTo(1.01));
          if (lsb != 0.0) nonZero24++;
          mean24 += lsb;
        }
        mean24 /= decDith24.samples.length;
        expect(nonZero24, greaterThan(1000));
        expect(mean24.abs(), lessThan(0.03));
      },
    );

    test(
      'StemAudioSynthesizer exports FullSongScore stems in 24-bit PCM and 32-bit IEEE float',
      () {
        final score = _buildFourPartOrchestralScore();
        const synth = StemAudioSynthesizer();

        final bundle24 = synth.exportFullSongStemsAndMidi(
          score: score,
          config: const StemExportConfig(
            sampleFormat: WavSampleFormat.pcm24,
            includeMidiFile: false,
          ),
        );
        for (final f in bundle24.files) {
          final dec = OfflineWavDecoder.decodeStrict(f.bytes);
          expect(dec.bitsPerSample, equals(24));
          expect(dec.audioFormat, equals(OfflineWavDecoder.formatPcm));
          expect(dec.channels, equals(2));
        }

        final bundle32f = synth.exportFullSongStemsAndMidi(
          score: score,
          config: const StemExportConfig(
            sampleFormat: WavSampleFormat.ieeeFloat32,
            includeMidiFile: false,
          ),
        );
        for (final f in bundle32f.files) {
          final dec = OfflineWavDecoder.decodeStrict(f.bytes);
          expect(dec.bitsPerSample, equals(32));
          expect(dec.isFloat, isTrue);
          expect(dec.channels, equals(2));
        }
      },
    );
  });

  group('A2-US-4.6 Single Canonical WAV Codec in lib/', () {
    test('duplicate WAV codecs are eliminated from lib/', () {
      const removedDuplicatePaths = [
        'lib/features/dj_console/domain/pcm_wav_decoder.dart',
        'lib/features/dj_console/domain/dj_mix_wav_encoder.dart',
        'lib/features/dj_console/data/dj_mix_wav_encoder.dart',
        'lib/features/media_vault/domain/wav_pcm_codec.dart',
        'lib/features/media_vault/data/wav_pcm_codec.dart',
      ];
      for (final path in removedDuplicatePaths) {
        expect(
          File(path).existsSync(),
          isFalse,
          reason: 'Duplicate WAV codec $path must be removed',
        );
      }

      // Ensure no duplicate WavEncoder / WavDecoder / WavPcmCodec class declarations remain
      final duplicateClassPattern = RegExp(
        r'class\s+(DjMixWavEncoder|PcmWavDecoder|WavPcmCodec|DecodedWavPcm)\b',
      );
      final libDir = Directory('lib');
      final hits = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        if (duplicateClassPattern.hasMatch(content)) {
          hits.add(entity.path);
        }
      }
      expect(hits, isEmpty);
    });
  });

  group('A2-US-4.6 MCP Export Respects Real Part Instruments', () {
    test(
      'SynthDroneMcpModule exports FullSongScore stems and WAV using real TinySoundFont GM programs and pan without mutating live service',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_us46_mcp_');
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final sf2Service = SoundFontSynthesizerService.fromSoundFontFile(
          sf2AssetPath,
          sampleRate: 44100,
        );
        addTearDown(sf2Service.dispose);
        sf2Service.selectPreset(bank: 0, patch: 24); // Nylon Guitar active live

        final facade = TunnerHeadlessFacade.create(workspaceDirectory: tempDir);
        addTearDown(facade.dispose);

        final registry = McpRegistry();
        final module = SynthDroneMcpModule(
          facade,
          soundFontService: sf2Service,
        );
        module.register(registry);
        final dispatcher = McpDispatcher(registry: registry);
        await dispatcher.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );

        Future<Map<String, dynamic>> callTool(
          int id,
          String name,
          Map<String, dynamic> args,
        ) async {
          final resp = await dispatcher.dispatch(
            McpJsonRpcRequest(
              id: id,
              method: 'tools/call',
              params: {'name': name, 'arguments': args},
            ),
          );
          expect(resp, isNotNull);
          expect(resp!.error, isNull, reason: resp.error?.message);
          final result = resp.result!;
          expect(result['isError'], isFalse);
          return result['structuredData'] as Map<String, dynamic>;
        }

        final fullScore = _buildFourPartOrchestralScore();

        // 1. Export stems via MCP tool tunner_export_stems_and_midi
        final exportJson = await callTool(1, 'tunner_export_stems_and_midi', {
          'fullScoreJson': fullScore.toJson(),
          'bpm': 120,
          'trackTitle': 'MCP Quartet',
          'sampleRate': 44100,
          'sampleFormat': 'pcm24',
          'outputSubfolder': 'quartet_stems',
        });
        final savedPaths = (exportJson['savedPaths'] as List).cast<String>();
        expect(savedPaths.length, greaterThanOrEqualTo(5));

        final flutePath = savedPaths.firstWhere((p) => p.contains('flute_top'));
        final drumPath = savedPaths.firstWhere((p) => p.contains('drum_kit'));
        final celloPath = savedPaths.firstWhere(
          (p) => p.contains('cello_bass'),
        );

        final fluteWav = OfflineWavDecoder.decodeStrict(
          File(flutePath).readAsBytesSync(),
        );
        expect(fluteWav.channels, equals(2));
        expect(fluteWav.bitsPerSample, equals(24));
        expect(
          _rms(fluteWav.channelSamples[1]),
          greaterThan(_rms(fluteWav.channelSamples[0]) * 1.5),
        );

        final drumWav = OfflineWavDecoder.decodeStrict(
          File(drumPath).readAsBytesSync(),
        );
        expect(drumWav.channels, equals(2));
        expect(drumWav.bitsPerSample, equals(24));
        expect(_rms(drumWav.channelSamples[1]), greaterThan(0.01));

        final celloWav = OfflineWavDecoder.decodeStrict(
          File(celloPath).readAsBytesSync(),
        );
        expect(celloWav.channels, equals(2));
        expect(_rms(celloWav.samples), greaterThan(0.01));

        // 2. Render fullScoreJson directly via tunner_synth_score_wav
        final scoreJson = await callTool(2, 'tunner_synth_score_wav', {
          'outputPath': 'renders/quartet_master.wav',
          'fullScoreJson': fullScore.toJson(),
          'sampleRate': 44100,
          'sampleFormat': 'ieeeFloat32',
          'engine': 'sf2',
        });
        expect(scoreJson['channels'], equals(2));
        expect(scoreJson['bitsPerSample'], equals(32));

        final renderedMaster = OfflineWavDecoder.decodeStrict(
          File(scoreJson['outputPath'] as String).readAsBytesSync(),
        );
        expect(renderedMaster.channels, equals(2));
        expect(renderedMaster.isFloat, isTrue);
        expect(_rms(renderedMaster.channelSamples[0]), greaterThan(0.01));
        expect(_rms(renderedMaster.channelSamples[1]), greaterThan(0.01));

        // Live SoundFontService active preset must remain unchanged
        expect(sf2Service.activeBank, equals(0));
        expect(sf2Service.activePatch, equals(24));
      },
    );
  });
}
