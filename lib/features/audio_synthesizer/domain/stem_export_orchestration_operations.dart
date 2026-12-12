part of 'stem_audio_synthesizer.dart';

mixin _StemExportOrchestrationOperations {
  OfflineScoreWavRenderer get _scoreRenderer;
  double calculateScoreDurationSeconds({
    required HierarchicalScore score,
    required int bpm,
    TempoMap? tempoMap,
  });
  Float64List synthesizeMelodySamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  });
  Float64List synthesizeMetronomeSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
  });
  Float64List synthesizeAccompanimentSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  });
  Float64List synthesizeTrackSamples({
    required AudioTrack track,
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
  });
  Uint8List floatStereoBufferToWav({
    required Float64List leftBuffer,
    required Float64List rightBuffer,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  });

  /// Ejecuta la síntesis completa de stems individuales, master mixdown y archivo MIDI.
  ExportBundleResult exportStemsAndMidi({
    required HierarchicalScore score,
    required MixerConsoleEntity mixerConsole,
    required int bpm,
    required String trackTitle,
    StemExportConfig config = const StemExportConfig(),
    PracticeRecordingEntity? recordedTake,
    Uint8List? recordedPcmBytes,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? melodyPatch,
    int? accompanimentPatch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final files = <ExportedStemFile>[];
    final sampleRate = config.sampleRate;

    final durationSeconds = calculateScoreDurationSeconds(
      score: score,
      bpm: bpm,
    );
    final totalSamples = (durationSeconds * sampleRate).round();
    final duration = Duration(milliseconds: (durationSeconds * 1000).round());

    final decodedTake = config.includeRecordedTake
        ? _StemWavCodecOperations._decodeAndResampleRecordedTake(
            recordedPcmBytes,
            targetSampleRate: sampleRate,
            quality: resampleQuality,
          )
        : null;

    // 1. Sintetizar las capas individuales de audio respetando includeMelodyTrack / includeAccompanimentTrack
    final Float64List? melodySamples = config.includeMelodyTrack
        ? synthesizeMelodySamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
            a4Ref: a4Ref,
            soundFontService: soundFontService,
            sf2Patch: melodyPatch,
            polyphonicPool: polyphonicPool,
          )
        : null;

    final Float64List? metronomeSamples = config.includeMetronomeTrack
        ? synthesizeMetronomeSamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
          )
        : null;

    final Float64List? accompanimentSamples = config.includeAccompanimentTrack
        ? synthesizeAccompanimentSamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
            a4Ref: a4Ref,
            soundFontService: soundFontService,
            sf2Patch: accompanimentPatch,
            polyphonicPool: polyphonicPool,
          )
        : null;

    // Mapeo dinámico de todas las pistas presentes en la consola del mezclador
    final Map<String, Float64List> synthesizedStems = {};

    for (int i = 0; i < mixerConsole.stems.length; i++) {
      final track = mixerConsole.stems[i];
      if (i == 0) {
        if (melodySamples != null) {
          synthesizedStems[track.id] = melodySamples;
        }
      } else if (i == 1) {
        if (accompanimentSamples != null) {
          synthesizedStems[track.id] = accompanimentSamples;
        }
      } else if (soundFontService != null || polyphonicPool != null) {
        synthesizedStems[track.id] = _scoreRenderer.renderScoreSamples(
          score: score,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
          soundFontService: soundFontService,
          sf2Patch: melodyPatch,
          polyphonicPool: polyphonicPool,
        );
      } else {
        synthesizedStems[track.id] = synthesizeTrackSamples(
          track: track,
          score: score,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
        );
      }
    }

    // 2. Generar Master Mixdown Estéreo (2 canales) si está solicitado
    if (config.includeMasterMixdown) {
      final mixTotalSamples = decodedTake != null
          ? math.max(totalSamples, decodedTake.frameCount)
          : totalSamples;
      final masterLeft = Float64List(mixTotalSamples);
      final masterRight = Float64List(mixTotalSamples);

      for (int i = 0; i < mixerConsole.stems.length; i++) {
        final track = mixerConsole.stems[i];
        final stemSamples = synthesizedStems[track.id];
        if (stemSamples == null) continue;

        final double panL;
        final double panR;
        if (track.pan != 0.0) {
          final gains = OfflineScoreWavRenderer.equalPowerPanGains(track.pan);
          panL = gains.leftGain;
          panR = gains.rightGain;
        } else if (i == 1) {
          panL = 1.0;
          panR = StemFallbackDspConstants.secondTrackRightGain;
        } else if (i == 2) {
          panL = StemFallbackDspConstants.thirdTrackLeftGain;
          panR = 1.0;
        } else if (i > 2) {
          if (i % 2 == 1) {
            panL = 1.0;
            panR = StemFallbackDspConstants.additionalTrackOppositeChannelGain;
          } else {
            panL = StemFallbackDspConstants.additionalTrackOppositeChannelGain;
            panR = 1.0;
          }
        } else {
          panL = 1.0;
          panR = 1.0;
        }

        final stemGain = mixerConsole.getEffectiveGain(track.id);
        final effL = stemGain * panL;
        final effR = stemGain * panR;

        for (int s = 0; s < totalSamples; s++) {
          masterLeft[s] += stemSamples[s] * effL;
          masterRight[s] += stemSamples[s] * effR;
        }
      }

      if (config.includeMetronomeTrack && metronomeSamples != null) {
        final double metroGain = mixerConsole.getEffectiveGain("metronome");
        for (int s = 0; s < totalSamples; s++) {
          masterLeft[s] += metronomeSamples[s] * metroGain;
          masterRight[s] += metronomeSamples[s] * metroGain;
        }
      }

      if (decodedTake != null) {
        final hasTakeTrack = mixerConsole.stems.any(
          (t) => t.id == 'recorded_take',
        );
        final double takeGain = hasTakeTrack
            ? mixerConsole.getEffectiveGain('recorded_take')
            : 1.0;
        if (takeGain > 0.0) {
          const double legacyPcmScale = 32768.0;
          final double scale = takeGain * legacyPcmScale;
          for (int s = 0; s < decodedTake.frameCount; s++) {
            masterLeft[s] += decodedTake.left[s] * scale;
            masterRight[s] += decodedTake.right[s] * scale;
          }
        }
      }

      final masterWavBytes = floatStereoBufferToWav(
        leftBuffer: masterLeft,
        rightBuffer: masterRight,
        sampleRate: sampleRate,
        format: config.sampleFormat,
        enableTpdfDither: config.enableTpdfDither,
      );
      files.add(
        ExportedStemFile(
          fileName:
              "${trackTitle.toLowerCase().replaceAll(' ', '_')}_master_mixdown.wav",
          bytes: masterWavBytes,
          mimeType: "audio/wav",
          duration: Duration(
            milliseconds: ((mixTotalSamples / sampleRate) * 1000.0).round(),
          ),
          description:
              "Master Mixdown WAV Estéreo 2 Canales ${config.sampleFormat.label} ${(sampleRate / 1000).toStringAsFixed(1)} kHz con balance del mezclador",
        ),
      );
    }

    // 3. Generar Stems individuales estéreo si está solicitado
    if (config.includeIndividualStems) {
      for (int i = 0; i < mixerConsole.stems.length; i++) {
        final track = mixerConsole.stems[i];
        final stemSamples = synthesizedStems[track.id];
        if (stemSamples != null) {
          final gains = OfflineScoreWavRenderer.equalPowerPanGains(track.pan);
          final stemL = Float64List(totalSamples);
          final stemR = Float64List(totalSamples);
          for (int s = 0; s < totalSamples; s++) {
            stemL[s] = stemSamples[s] * gains.leftGain;
            stemR[s] = stemSamples[s] * gains.rightGain;
          }
          final wavBytes = floatStereoBufferToWav(
            leftBuffer: stemL,
            rightBuffer: stemR,
            sampleRate: sampleRate,
            format: config.sampleFormat,
            enableTpdfDither: config.enableTpdfDither,
          );
          final numStr = (i + 1).toString().padLeft(2, '0');
          files.add(
            ExportedStemFile(
              fileName:
                  "stem_${numStr}_${track.id.toLowerCase().replaceAll(' ', '_')}.wav",
              bytes: wavBytes,
              mimeType: "audio/wav",
              duration: duration,
              description: "Pista individual estéreo de ${track.title} (WAV)",
            ),
          );
        }
      }

      if (config.includeMetronomeTrack && metronomeSamples != null) {
        final metroWavBytes = floatStereoBufferToWav(
          leftBuffer: metronomeSamples,
          rightBuffer: metronomeSamples,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
        );
        final numStr = (mixerConsole.stems.length + 1).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: "stem_${numStr}_metronome_click.wav",
            bytes: metroWavBytes,
            mimeType: "audio/wav",
            duration: duration,
            description:
                "Pista individual estéreo de Metrónomo Percusivo Clic (WAV)",
          ),
        );
      }

      if (decodedTake != null) {
        final takeWav = CanonicalWavCodec.encodeStereo(
          left: decodedTake.left,
          right: decodedTake.right,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
          applySoftLimiter: config.sampleFormat != WavSampleFormat.ieeeFloat32,
        );

        final numStr = (mixerConsole.stems.length + 2).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: "stem_${numStr}_user_recorded_take.wav",
            bytes: takeWav,
            mimeType: "audio/wav",
            duration:
                recordedTake?.duration ??
                Duration(
                  milliseconds: ((decodedTake.frameCount / sampleRate) * 1000.0)
                      .round(),
                ),
            description:
                "Toma acústica grabada por el micrófono durante el ensayo (${config.sampleFormat.label}, ${(sampleRate / 1000).toStringAsFixed(1)} kHz)",
          ),
        );
      }
    }

    // 5. Generar archivo Standard MIDI File si está solicitado
    if (config.includeMidiFile) {
      const midiExporter = CanonicalMidiExporter();
      final midiBytes = midiExporter.exportScore(
        score: score,
        bpm: bpm,
        trackName: trackTitle,
      );

      files.add(
        ExportedStemFile(
          fileName: "${trackTitle.toLowerCase().replaceAll(' ', '_')}.mid",
          bytes: midiBytes,
          mimeType: "audio/midi",
          duration: duration,
          description:
              "Secuencia Standard MIDI File (SMF Formato 0 con 480 PPQN)",
        ),
      );
    }

    return ExportBundleResult(files: files, createdAt: DateTime.now());
  }
}
