part of 'a2_us_4_6_unified_offline_render_test.dart';

void _registerWavCodecAndMcpGroups() {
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
