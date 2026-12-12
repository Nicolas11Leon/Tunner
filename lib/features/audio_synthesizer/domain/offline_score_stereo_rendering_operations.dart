part of 'offline_score_wav_renderer.dart';

mixin _OfflineStereoRenderingOperations on _OfflineSampleRenderingOperations {
  /// Renderiza una [Part] individual a un buffer estereo normalizado `[-1.0, 1.0]`
  /// aplicando su programa GM real, banco real (`0` o `128`) y paneo estereo real.
  StereoRenderBuffer renderPartStereoSamples({
    required FullSongScore score,
    required Part part,
    int? bpm,
    int sampleRate = OfflineScoreWavRenderer.defaultSampleRate,
    int? totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    IOfflineSynthPoolSession? sharedDedicatedSession,
    PolyphonicVoicePool? polyphonicPool,
    bool applyPartVolume = true,
    bool applyPartPan = true,
  }) {
    final double durationSeconds = _calculateFullSongDurationSecondsImpl(
      score: score,
      bpm: bpm,
    );
    final int targetSamples = math.max(
      1,
      totalSamples ?? (durationSeconds * sampleRate).round(),
    );
    final events = _extractPartEventsImpl(score: score, part: part, bpm: bpm);
    final double safeA4 = (a4Ref > 20.0 && a4Ref.isFinite) ? a4Ref : 440.0;

    late StereoRenderBuffer rawStereo;
    IOfflineSynthPoolSession? ownedSession;

    try {
      IOfflineSynthPoolSession? session = sharedDedicatedSession;
      if (session == null &&
          soundFontService is IOfflineRenderCapableSoundFontService &&
          soundFontService.hasNativeSoundFontBackend) {
        ownedSession = soundFontService.createDedicatedOfflineSession(
          sampleRate: sampleRate,
        );
        session = ownedSession;
      }

      if (session != null) {
        rawStereo = renderEventsWithSession(
          session: session,
          events: events,
          totalSamples: targetSamples,
          defaultBank: part.effectiveBank,
          defaultPatch: part.gmProgram,
        );
      } else {
        final monoScaled = Float64List(targetSamples);
        final bool canUsePureSf2 =
            !part.isPercussion &&
            soundFontService != null &&
            soundFontService.activeSoundFont.sampleHeaders.isNotEmpty &&
            soundFontService.activeSoundFont.presets.isNotEmpty;

        if (canUsePureSf2) {
          _renderEventsWithSoundFont(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
            soundFont: soundFontService.activeSoundFont,
            defaultPatch: part.gmProgram,
          );
        } else if (polyphonicPool != null && !part.isPercussion) {
          _renderEventsWithVoicePool(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
            pool: polyphonicPool,
          );
        } else {
          _renderEventsAdditiveFallback(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
          );
        }

        final left = Float64List(targetSamples);
        final right = Float64List(targetSamples);
        for (int i = 0; i < targetSamples; i++) {
          final double v = monoScaled[i] / OfflineScoreWavRenderer._legacyScale;
          left[i] = v;
          right[i] = v;
        }
        rawStereo = StereoRenderBuffer(
          left: left,
          right: right,
          sampleRate: sampleRate,
        );
      }
    } finally {
      ownedSession?.dispose();
    }

    final double vol = applyPartVolume ? part.normalizedVolume : 1.0;
    final panGains = applyPartPan
        ? OfflineScoreWavRenderer.equalPowerPanGains(part.normalizedPan)
        : (leftGain: 1.0, rightGain: 1.0);

    final outL = Float64List(targetSamples);
    final outR = Float64List(targetSamples);
    final double gainL = vol * panGains.leftGain;
    final double gainR = vol * panGains.rightGain;

    for (int i = 0; i < targetSamples; i++) {
      outL[i] = rawStereo.left[i] * gainL;
      outR[i] = rawStereo.right[i] * gainR;
    }

    return StereoRenderBuffer(left: outL, right: outR, sampleRate: sampleRate);
  }

  /// Renderiza todas las [Part] de un [FullSongScore] en stems estereo independientes
  /// y genera el mixdown maestro estereo en el [format] solicitado.
  FullSongRenderResult renderFullSong({
    required FullSongScore score,
    int? bpm,
    int sampleRate = OfflineScoreWavRenderer.defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    final double durationSeconds = _calculateFullSongDurationSecondsImpl(
      score: score,
      bpm: bpm,
    );
    final int totalSamples = math.max(
      1,
      (durationSeconds * sampleRate).round(),
    );

    IOfflineSynthPoolSession? dedicatedSession;
    if (soundFontService is IOfflineRenderCapableSoundFontService &&
        soundFontService.hasNativeSoundFontBackend) {
      dedicatedSession = soundFontService.createDedicatedOfflineSession(
        sampleRate: sampleRate,
      );
    }

    final partStems = <FullSongPartRenderResult>[];
    final masterLeft = Float64List(totalSamples);
    final masterRight = Float64List(totalSamples);

    try {
      for (int pIdx = 0; pIdx < score.parts.length; pIdx++) {
        final part = score.parts[pIdx];
        final events = _extractPartEventsImpl(
          score: score,
          part: part,
          bpm: bpm,
        );
        final stereo = renderPartStereoSamples(
          score: score,
          part: part,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
          soundFontService: soundFontService,
          sharedDedicatedSession: dedicatedSession,
          polyphonicPool: polyphonicPool,
        );

        for (int i = 0; i < totalSamples; i++) {
          masterLeft[i] += stereo.left[i];
          masterRight[i] += stereo.right[i];
        }

        final stemWav = CanonicalWavCodec.encodeStereo(
          left: stereo.left,
          right: stereo.right,
          sampleRate: sampleRate,
          format: format,
          enableTpdfDither: enableTpdfDither,
          applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
          ditherSeed: CanonicalWavCodec.defaultDitherSeed + pIdx + 1,
        );

        partStems.add(
          FullSongPartRenderResult(
            part: part,
            stereo: stereo,
            wavBytes: stemWav,
            eventCount: events.length,
          ),
        );
      }
    } finally {
      dedicatedSession?.dispose();
    }

    final masterStereo = StereoRenderBuffer(
      left: masterLeft,
      right: masterRight,
      sampleRate: sampleRate,
    );
    final masterWavBytes = CanonicalWavCodec.encodeStereo(
      left: masterLeft,
      right: masterRight,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
    );

    return FullSongRenderResult(
      partStems: partStems,
      masterStereo: masterStereo,
      masterWavBytes: masterWavBytes,
      durationSeconds: durationSeconds,
    );
  }
}
