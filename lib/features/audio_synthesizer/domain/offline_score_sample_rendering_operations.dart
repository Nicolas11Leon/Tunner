part of 'offline_score_wav_renderer.dart';

mixin _OfflineSampleRenderingOperations {
  Sf2WavetableOscillator get _sf2Oscillator;

  /// Renderiza una partitura [HierarchicalScore] en muestras Float64 (escala PCM 16-bit).
  Float64List renderScoreSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = OfflineScoreWavRenderer.defaultSampleRate,
    int? totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final durationSeconds = _calculateScoreDurationSecondsImpl(
      score: score,
      bpm: bpm,
    );
    final targetSamples =
        totalSamples ?? (durationSeconds * sampleRate).round();
    if (score.measures.isEmpty || targetSamples <= 0) {
      return Float64List(math.max(0, targetSamples));
    }

    final events = _extractScoreEventsImpl(
      score: score,
      bpm: bpm,
      patch: sf2Patch,
    );

    return renderEventsSamples(
      events: events,
      totalSamples: targetSamples,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      sf2Patch: sf2Patch,
      polyphonicPool: polyphonicPool,
    );
  }

  /// Renderiza una lista arbitraria de [OfflineNoteEvent] a muestras Float64 (escala PCM 16-bit).
  Float64List renderEventsSamples({
    required List<OfflineNoteEvent> events,
    required int totalSamples,
    int sampleRate = OfflineScoreWavRenderer.defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final buffer = Float64List(math.max(0, totalSamples));
    if (events.isEmpty || totalSamples <= 0) return buffer;

    final safeA4 = (a4Ref > 20.0 && a4Ref.isFinite) ? a4Ref : 440.0;

    if (soundFontService is IOfflineRenderCapableSoundFontService &&
        soundFontService.hasNativeSoundFontBackend) {
      final session = soundFontService.createDedicatedOfflineSession(
        sampleRate: sampleRate,
      );
      if (session != null) {
        try {
          final stereo = renderEventsWithSession(
            session: session,
            events: events,
            totalSamples: totalSamples,
            defaultPatch: sf2Patch ?? soundFontService.activePatch,
          );
          for (int i = 0; i < totalSamples; i++) {
            buffer[i] =
                ((stereo.left[i] + stereo.right[i]) * 0.5) *
                OfflineScoreWavRenderer._legacyScale;
          }
          return buffer;
        } finally {
          session.dispose();
        }
      }
    }

    final bool canUseSf2 =
        soundFontService != null &&
        soundFontService.activeSoundFont.sampleHeaders.isNotEmpty &&
        soundFontService.activeSoundFont.presets.isNotEmpty;

    if (canUseSf2) {
      _renderEventsWithSoundFont(
        buffer: buffer,
        events: events,
        sampleRate: sampleRate,
        a4Ref: safeA4,
        soundFont: soundFontService.activeSoundFont,
        defaultPatch: sf2Patch ?? soundFontService.activePatch,
      );
      return buffer;
    }

    if (polyphonicPool != null) {
      _renderEventsWithVoicePool(
        buffer: buffer,
        events: events,
        sampleRate: sampleRate,
        a4Ref: safeA4,
        pool: polyphonicPool,
      );
      return buffer;
    }

    _renderEventsAdditiveFallback(
      buffer: buffer,
      events: events,
      sampleRate: sampleRate,
      a4Ref: safeA4,
    );
    return buffer;
  }

  /// Renderiza un conjunto de eventos en una sesion aislada [IOfflineSynthPoolSession]
  /// devolviendo un [StereoRenderBuffer] planar normalizado en `[-1.0, 1.0]`.
  StereoRenderBuffer renderEventsWithSession({
    required IOfflineSynthPoolSession session,
    required List<OfflineNoteEvent> events,
    required int totalSamples,
    int defaultBank = 0,
    int defaultPatch = 0,
  }) {
    final safeTotal = math.max(0, totalSamples);
    final outLeft = Float64List(safeTotal);
    final outRight = Float64List(safeTotal);
    if (events.isEmpty || safeTotal == 0) {
      return StereoRenderBuffer(
        left: outLeft,
        right: outRight,
        sampleRate: session.sampleRate,
      );
    }

    session.reset();
    final int sr = session.sampleRate;
    final timeline = <_ScheduledVoiceAction>[];
    for (final e in events) {
      final int startSample = (e.startSeconds * sr).round().clamp(0, safeTotal);
      final int endSample = ((e.startSeconds + e.durationSeconds) * sr)
          .round()
          .clamp(startSample, safeTotal);
      final int bank = e.bank;
      final int preset = e.patch ?? defaultPatch;
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: startSample,
          isNoteOn: true,
          midiPitch: e.midiPitch.clamp(0, 127),
          velocity: (e.velocity / 127.0).clamp(0.05, 1.0),
          bank: bank,
          preset: preset,
        ),
      );
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: endSample,
          isNoteOn: false,
          midiPitch: e.midiPitch.clamp(0, 127),
          velocity: 0.0,
          bank: bank,
          preset: preset,
        ),
      );
    }

    timeline.sort((a, b) {
      final cmp = a.sampleIndex.compareTo(b.sampleIndex);
      if (cmp != 0) return cmp;
      if (a.isNoteOn == b.isNoteOn) return 0;
      return a.isNoteOn ? 1 : -1;
    });

    final blockLeft = Float64List(
      OfflineScoreRendererConstants.renderBlockFrames,
    );
    final blockRight = Float64List(
      OfflineScoreRendererConstants.renderBlockFrames,
    );
    int cursor = 0;
    int actionIdx = 0;

    while (cursor < safeTotal) {
      while (actionIdx < timeline.length &&
          timeline[actionIdx].sampleIndex <= cursor) {
        final action = timeline[actionIdx++];
        if (action.isNoteOn) {
          session.noteOn(
            bank: action.bank,
            preset: action.preset,
            midiKey: action.midiPitch,
            velocity: action.velocity,
          );
        } else {
          session.noteOff(
            bank: action.bank,
            preset: action.preset,
            midiKey: action.midiPitch,
          );
        }
      }

      final int nextEventSample = actionIdx < timeline.length
          ? timeline[actionIdx].sampleIndex
          : safeTotal;
      final int target = math.min(nextEventSample, safeTotal);
      int remaining = target - cursor;
      if (remaining <= 0) {
        if (actionIdx >= timeline.length) break;
        continue;
      }

      while (remaining > 0) {
        final int chunkLen = math.min(
          remaining,
          OfflineScoreRendererConstants.renderBlockFrames,
        );
        session.renderStereoBlock(
          leftOut: blockLeft,
          rightOut: blockRight,
          frameCount: chunkLen,
        );
        for (int i = 0; i < chunkLen; i++) {
          outLeft[cursor + i] = blockLeft[i];
          outRight[cursor + i] = blockRight[i];
        }
        cursor += chunkLen;
        remaining -= chunkLen;
      }
    }

    return StereoRenderBuffer(left: outLeft, right: outRight, sampleRate: sr);
  }

  void _renderEventsWithSoundFont({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
    required Sf2SoundFont soundFont,
    required int defaultPatch,
  }) {
    for (final event in events) {
      final int startSample = (event.startSeconds * sampleRate).round();
      if (startSample >= buffer.length || startSample < 0) continue;

      final patch = event.patch ?? defaultPatch;
      final preset = soundFont.findPreset(patch, bank: event.bank);
      if (preset == null) {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
        continue;
      }

      Sf2Zone? matchingPresetZone;
      for (final zone in preset.zones) {
        if (zone.keyRange.contains(event.midiPitch) &&
            zone.velRange.contains(event.velocity)) {
          matchingPresetZone = zone;
          break;
        }
      }

      final instrumentId =
          matchingPresetZone?.instrumentId ??
          (preset.zones.isNotEmpty ? preset.zones.first.instrumentId : 0);

      Sf2Instrument? inst;
      if (instrumentId != null && instrumentId < soundFont.instruments.length) {
        inst = soundFont.instruments[instrumentId];
      } else if (soundFont.instruments.isNotEmpty) {
        inst = soundFont.instruments.first;
      }

      Sf2Zone? matchingInstZone;
      if (inst != null) {
        for (final zone in inst.zones) {
          if (zone.keyRange.contains(event.midiPitch) &&
              zone.velRange.contains(event.velocity)) {
            matchingInstZone = zone;
            break;
          }
        }
        matchingInstZone ??= inst.zones.isNotEmpty ? inst.zones.first : null;
      }

      final sampleId = matchingInstZone?.sampleId ?? 0;
      if (sampleId >= soundFont.sampleHeaders.length) {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
        continue;
      }

      final header = soundFont.sampleHeaders[sampleId];
      final combinedGens = <int, int>{};
      if (matchingPresetZone != null) {
        combinedGens.addAll(matchingPresetZone.generators);
      }
      if (matchingInstZone != null) {
        combinedGens.addAll(matchingInstZone.generators);
      }

      final envelope = Sf2EnvelopeParams(
        delaySeconds: combinedGens.containsKey(Sf2GeneratorType.delayVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.delayVolEnv]!,
              )
            : 0.001,
        attackSeconds: combinedGens.containsKey(Sf2GeneratorType.attackVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.attackVolEnv]!,
              )
            : 0.015,
        holdSeconds: combinedGens.containsKey(Sf2GeneratorType.holdVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.holdVolEnv]!,
              )
            : 0.010,
        decaySeconds: combinedGens.containsKey(Sf2GeneratorType.decayVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.decayVolEnv]!,
              )
            : 0.400,
        sustainLevel: combinedGens.containsKey(Sf2GeneratorType.sustainVolEnv)
            ? Sf2EnvelopeParams.centibelsToGain(
                combinedGens[Sf2GeneratorType.sustainVolEnv]!,
              )
            : 0.40,
        releaseSeconds: combinedGens.containsKey(Sf2GeneratorType.releaseVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.releaseVolEnv]!,
              )
            : 0.080,
      );

      final rendered = _sf2Oscillator.renderNoteSamples(
        sampleData: soundFont.sampleData,
        header: header,
        targetMidiPitch: event.midiPitch,
        durationSeconds: event.durationSeconds,
        outputSampleRate: sampleRate,
        velocity: event.velocity,
        envelope: envelope,
        a4Ref: a4Ref,
      );

      final int count = math.min(rendered.length, buffer.length - startSample);
      for (int i = 0; i < count; i++) {
        buffer[startSample + i] += rendered[i];
      }
    }
  }

  /// Renderiza eventos usando una copia aislada (`cloneIsolated`) de [pool]
  /// sin invocar `panic()` ni alterar el estado o frecuencia de muestreo del pool vivo.
  void _renderEventsWithVoicePool({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
    required PolyphonicVoicePool pool,
  }) {
    final isolatedPool = pool.cloneIsolated(sampleRate: sampleRate.toDouble());

    final timeline = <_ScheduledVoiceAction>[];
    for (final e in events) {
      final startSample = (e.startSeconds * sampleRate).round().clamp(
        0,
        buffer.length,
      );
      final endSample = ((e.startSeconds + e.durationSeconds) * sampleRate)
          .round()
          .clamp(startSample, buffer.length);
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: startSample,
          isNoteOn: true,
          midiPitch: e.midiPitch,
          velocity: (e.velocity / 127.0).clamp(0.05, 1.0),
          bank: e.bank,
          preset: e.patch ?? 0,
        ),
      );
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: endSample,
          isNoteOn: false,
          midiPitch: e.midiPitch,
          velocity: 0.0,
          bank: e.bank,
          preset: e.patch ?? 0,
        ),
      );
    }

    timeline.sort((a, b) {
      final cmp = a.sampleIndex.compareTo(b.sampleIndex);
      if (cmp != 0) return cmp;
      // Procesar noteOff antes de noteOn en la misma muestra
      if (a.isNoteOn == b.isNoteOn) return 0;
      return a.isNoteOn ? 1 : -1;
    });

    int cursor = 0;
    int actionIdx = 0;
    final tempBlock = Float64List(buffer.length);

    while (cursor < buffer.length) {
      while (actionIdx < timeline.length &&
          timeline[actionIdx].sampleIndex <= cursor) {
        final action = timeline[actionIdx++];
        if (action.isNoteOn) {
          final freq = PolyphonicVoicePool.midiToFrequency(
            action.midiPitch,
            referencePitchHz: a4Ref,
          );
          isolatedPool.noteOn(
            action.midiPitch,
            action.velocity,
            frequency: freq,
          );
        } else {
          isolatedPool.noteOff(action.midiPitch);
        }
      }

      final nextEventSample = actionIdx < timeline.length
          ? timeline[actionIdx].sampleIndex
          : buffer.length;
      final chunkLen = math.min(nextEventSample, buffer.length) - cursor;
      if (chunkLen <= 0) break;

      final slice = Float64List.sublistView(
        tempBlock,
        cursor,
        cursor + chunkLen,
      );
      isolatedPool.renderMonoBlock(out: slice, numSamples: chunkLen);
      for (int i = 0; i < chunkLen; i++) {
        buffer[cursor + i] += slice[i] * 24000.0;
      }
      cursor += chunkLen;
    }

    isolatedPool.panic();
  }

  void _renderEventsAdditiveFallback({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
  }) {
    for (final event in events) {
      if (event.bank == 128) {
        _mixPercussionFallbackEvent(buffer, event, sampleRate);
      } else {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
      }
    }
  }

  static void _mixPercussionFallbackEvent(
    Float64List buffer,
    OfflineNoteEvent event,
    int sampleRate,
  ) {
    final startSample = (event.startSeconds * sampleRate).round();
    final noteTotalSamples = (event.durationSeconds * sampleRate).round();
    final endSample = math.min(buffer.length, startSample + noteTotalSamples);
    if (startSample < 0 ||
        startSample >= buffer.length ||
        endSample <= startSample) {
      return;
    }

    final int activeLength = endSample - startSample;
    final double velScale = (event.velocity / 127.0).clamp(0.1, 1.0);
    final rng = math.Random(event.midiPitch * 997 + startSample);

    final bool isKick = event.midiPitch <= 36;
    final bool isCymbal = event.midiPitch >= 42 && event.midiPitch <= 59;

    for (int s = 0; s < activeLength; s++) {
      final double t = s / sampleRate;
      final double sample;
      if (isKick) {
        final double freq = 45.0 + 95.0 * math.exp(-t / 0.035);
        final double env = math.exp(-t / 0.09);
        sample = math.sin(2.0 * math.pi * freq * t) * env;
      } else if (isCymbal) {
        final double env = math.exp(-t / 0.045);
        final double noise = rng.nextDouble() * 2.0 - 1.0;
        final double metallic =
            0.5 * math.sin(2.0 * math.pi * 3400.0 * t) +
            0.5 * math.sin(2.0 * math.pi * 5210.0 * t);
        sample = (0.7 * noise + 0.3 * metallic) * env;
      } else {
        final double env = math.exp(-t / 0.065);
        final double noise = rng.nextDouble() * 2.0 - 1.0;
        final double body = math.sin(2.0 * math.pi * 185.0 * t);
        sample = (0.55 * noise + 0.45 * body) * env;
      }
      buffer[startSample + s] += sample * velScale * 22000.0;
    }
  }

  static void _mixAdditiveEvent(
    Float64List buffer,
    OfflineNoteEvent event,
    int sampleRate,
    double a4Ref,
  ) {
    final frequency = PitchConverter.midiToFrequency(
      event.midiPitch,
      a4: (a4Ref > 0.0 && a4Ref.isFinite) ? a4Ref : 440.0,
    );
    final startSample = (event.startSeconds * sampleRate).round();
    final noteTotalSamples = (event.durationSeconds * sampleRate).round();
    final endSample = math.min(buffer.length, startSample + noteTotalSamples);

    if (startSample < 0 ||
        startSample >= buffer.length ||
        endSample <= startSample) {
      return;
    }

    final activeLength = endSample - startSample;
    final attackSamples = math.min(
      (sampleRate * 0.015).round(),
      (activeLength * 0.15).round(),
    );
    final releaseSamples = math.min(
      (sampleRate * 0.025).round(),
      (activeLength * 0.20).round(),
    );
    final releaseStartIndex = math.max(0, activeLength - releaseSamples);
    final velScale = (event.velocity / 127.0).clamp(0.1, 1.0);

    for (int s = 0; s < activeLength; s++) {
      final int sampleIndex = startSample + s;
      final double t = s / sampleRate;

      double envelope = 0.85;
      if (s < attackSamples && attackSamples > 0) {
        envelope = (s / attackSamples) * 0.85;
      } else if (s >= releaseStartIndex && releaseSamples > 0) {
        envelope = 0.85 * (1.0 - (s - releaseStartIndex) / releaseSamples);
      }

      final double signal =
          0.75 * math.sin(2.0 * math.pi * frequency * t) +
          0.18 * math.sin(4.0 * math.pi * frequency * t) +
          0.07 * math.sin(6.0 * math.pi * frequency * t);

      buffer[sampleIndex] += signal * envelope * velScale * 24000.0;
    }
  }
}
