part of 'stem_audio_synthesizer.dart';

mixin _StemFullSongExportOperations {
  OfflineScoreWavRenderer get _scoreRenderer;
  Uint8List floatStereoBufferToWav({
    required Float64List leftBuffer,
    required Float64List rightBuffer,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  });

  /// Exporta stems estereo independientes por cada [Part] real de un [FullSongScore],
  /// respetando programa GM real, banco real (incluido banco 128 de percusion) y paneo real,
  /// ademas del master mixdown estereo, toma del usuario opcional y archivo MIDI Format 1.
  ExportBundleResult exportFullSongStemsAndMidi({
    required FullSongScore score,
    int? bpm,
    String? trackTitle,
    MixerConsoleEntity? mixerConsole,
    StemExportConfig config = const StemExportConfig(),
    PracticeRecordingEntity? recordedTake,
    Uint8List? recordedPcmBytes,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final files = <ExportedStemFile>[];
    final int sampleRate = config.sampleRate;
    final int resolvedBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final String resolvedTitle =
        (trackTitle != null && trackTitle.trim().isNotEmpty)
        ? trackTitle.trim()
        : score.metadata.title;
    final String titleSlug = _StemWavCodecOperations._sanitizeFileSlug(
      resolvedTitle,
      fallback: 'song',
    );

    final renderResult = _scoreRenderer.renderFullSong(
      score: score,
      bpm: resolvedBpm,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      polyphonicPool: polyphonicPool,
      format: config.sampleFormat,
      enableTpdfDither: config.enableTpdfDither,
    );

    final decodedTake = config.includeRecordedTake
        ? _StemWavCodecOperations._decodeAndResampleRecordedTake(
            recordedPcmBytes,
            targetSampleRate: sampleRate,
            quality: resampleQuality,
          )
        : null;

    final duration = Duration(
      milliseconds: (renderResult.durationSeconds * 1000.0).round(),
    );
    final int totalFrames = renderResult.masterStereo.frameCount;
    final int mixTotalFrames = decodedTake != null
        ? math.max(totalFrames, decodedTake.frameCount)
        : totalFrames;

    if (config.includeMasterMixdown) {
      final Uint8List masterBytes;
      if (mixerConsole != null || decodedTake != null) {
        final masterL = Float64List(mixTotalFrames);
        final masterR = Float64List(mixTotalFrames);
        if (mixerConsole != null) {
          for (final stem in renderResult.partStems) {
            final hasMatch = mixerConsole.stems.any(
              (t) => t.id == stem.part.id,
            );
            final double gain = hasMatch
                ? mixerConsole.getEffectiveGain(stem.part.id)
                : 1.0;
            if (gain <= 0.0) continue;
            for (int i = 0; i < totalFrames; i++) {
              masterL[i] += stem.stereo.left[i] * gain;
              masterR[i] += stem.stereo.right[i] * gain;
            }
          }
        } else {
          for (int i = 0; i < totalFrames; i++) {
            masterL[i] = renderResult.masterStereo.left[i];
            masterR[i] = renderResult.masterStereo.right[i];
          }
        }
        if (decodedTake != null) {
          final hasTakeTrack =
              mixerConsole != null &&
              mixerConsole.stems.any((t) => t.id == 'recorded_take');
          final double takeGain = hasTakeTrack
              ? mixerConsole.getEffectiveGain('recorded_take')
              : 1.0;
          if (takeGain > 0.0) {
            for (int i = 0; i < decodedTake.frameCount; i++) {
              masterL[i] += decodedTake.left[i] * takeGain;
              masterR[i] += decodedTake.right[i] * takeGain;
            }
          }
          OfflineMasterLimiter.processStereoInPlace(
            left: masterL,
            right: masterR,
            sampleRate: sampleRate,
          );
        }
        masterBytes = CanonicalWavCodec.encodeStereo(
          left: masterL,
          right: masterR,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
          applySoftLimiter: config.sampleFormat != WavSampleFormat.ieeeFloat32,
        );
      } else {
        masterBytes = renderResult.masterWavBytes;
      }

      files.add(
        ExportedStemFile(
          fileName: '${titleSlug}_master_mixdown.wav',
          bytes: masterBytes,
          mimeType: 'audio/wav',
          duration: Duration(
            milliseconds: ((mixTotalFrames / sampleRate) * 1000.0).round(),
          ),
          description:
              'Master Mixdown WAV Estereo 2 Canales ${config.sampleFormat.label} ${(sampleRate / 1000).toStringAsFixed(1)} kHz',
        ),
      );
    }

    if (config.includeIndividualStems) {
      for (int i = 0; i < renderResult.partStems.length; i++) {
        final stem = renderResult.partStems[i];
        final numStr = (i + 1).toString().padLeft(2, '0');
        final partSlug = _StemWavCodecOperations._sanitizeFileSlug(
          stem.part.id.isNotEmpty ? stem.part.id : stem.part.instrumentId,
          fallback: 'part_$numStr',
        );
        files.add(
          ExportedStemFile(
            fileName: 'stem_${numStr}_$partSlug.wav',
            bytes: stem.wavBytes,
            mimeType: 'audio/wav',
            duration: duration,
            description:
                'Stem estereo de ${stem.part.instrumentId} (GM ${stem.part.gmProgram}, banco ${stem.part.effectiveBank}, ${config.sampleFormat.label})',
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
        final numStr = (renderResult.partStems.length + 1).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: 'stem_${numStr}_user_recorded_take.wav',
            bytes: takeWav,
            mimeType: 'audio/wav',
            duration:
                recordedTake?.duration ??
                Duration(
                  milliseconds: ((decodedTake.frameCount / sampleRate) * 1000.0)
                      .round(),
                ),
            description:
                'Toma acustica grabada por el microfono (${config.sampleFormat.label}, ${(sampleRate / 1000).toStringAsFixed(1)} kHz)',
          ),
        );
      }
    }

    if (config.includeMidiFile) {
      const midiExporter = CanonicalMidiExporter();
      final midiBytes = midiExporter.exportFullSong(
        score: score,
        bpm: resolvedBpm,
        trackName: resolvedTitle,
      );
      files.add(
        ExportedStemFile(
          fileName: '$titleSlug.mid',
          bytes: midiBytes,
          mimeType: 'audio/midi',
          duration: duration,
          description:
              'Secuencia Standard MIDI File multiparte (SMF Format 1, 960 PPQN)',
        ),
      );
    }

    return ExportBundleResult(files: files, createdAt: DateTime.now());
  }
}
