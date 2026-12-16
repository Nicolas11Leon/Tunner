part of 'stem_audio_synthesizer.dart';

mixin _StemFallbackSynthesisOperations {
  OfflineScoreWavRenderer get _scoreRenderer;

  /// Sintetiza el stem de la melodía de la partitura como arreglo PCM Float64.
  /// Soporta calibracion [a4Ref] configurable, banco SF2 opcional y pool polifonico
  /// con fallback aditivo limpio cuando no hay SF2 cargado.
  Float64List synthesizeMelodySamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    if (score.measures.isEmpty) return Float64List(totalSamples);

    if (soundFontService != null || polyphonicPool != null) {
      return _scoreRenderer.renderScoreSamples(
        score: score,
        bpm: bpm,
        sampleRate: sampleRate,
        totalSamples: totalSamples,
        a4Ref: a4Ref,
        soundFontService: soundFontService,
        sf2Patch: sf2Patch,
        polyphonicPool: polyphonicPool,
      );
    }

    final buffer = Float64List(totalSamples);
    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());

    int currentMeasureStartTick960 = 0;

    for (final measure in score.measures) {
      final measureScale = measure.ticksPerQuarter == ppq
          ? 1
          : (ppq ~/
                (measure.ticksPerQuarter > 0
                    ? measure.ticksPerQuarter
                    : score.ticksPerQuarter));
      for (final note in measure.notes) {
        final isRest =
            note.isRest ||
            note.noteName == "--" ||
            note.noteName.toLowerCase() == "rest" ||
            note.noteName.isEmpty;

        if (!isRest) {
          final midiPitch = CanonicalMidiExporter.noteNameToMidiPitch(
            note.noteName,
          );
          final frequency = StemAudioSynthesizer.midiPitchToFrequency(
            midiPitch,
            referencePitchHz: a4Ref,
          );

          final absStart960 =
              currentMeasureStartTick960 + (note.startTick * measureScale);
          final absEnd960 = absStart960 + (note.durationTicks * measureScale);
          final noteStartSeconds =
              ticksToMs(absStart960, effectiveTempoMap) / 1000.0;
          final noteDurationSeconds =
              (ticksToMs(absEnd960, effectiveTempoMap) -
                  ticksToMs(absStart960, effectiveTempoMap)) /
              1000.0;

          final startSample = (noteStartSeconds * sampleRate).round();
          final noteTotalSamples = (noteDurationSeconds * sampleRate).round();
          final endSample = math.min(
            totalSamples,
            startSample + noteTotalSamples,
          );

          if (startSample < totalSamples && endSample > startSample) {
            final activeLength = endSample - startSample;
            // Generar envolvente ADSR suave para evitar clics
            final attackSamples = math.min(
              (sampleRate * StemFallbackDspConstants.melodyAttackSeconds)
                  .round(),
              (activeLength *
                      StemFallbackDspConstants.melodyMaximumAttackNoteFraction)
                  .round(),
            );
            final releaseSamples = math.min(
              (sampleRate * StemFallbackDspConstants.melodyReleaseSeconds)
                  .round(),
              (activeLength *
                      StemFallbackDspConstants.melodyMaximumReleaseNoteFraction)
                  .round(),
            );
            final releaseStartIndex = math.max(
              0,
              activeLength - releaseSamples,
            );

            for (int s = 0; s < activeLength; s++) {
              final int sampleIndex = startSample + s;
              if (sampleIndex >= totalSamples) break;

              final double t = s / sampleRate;

              double envelope = StemFallbackDspConstants.melodySustainAmplitude;
              if (s < attackSamples && attackSamples > 0) {
                envelope = s / attackSamples;
              } else if (s >= releaseStartIndex && releaseSamples > 0) {
                envelope =
                    StemFallbackDspConstants.melodySustainAmplitude *
                    (1.0 - (s - releaseStartIndex) / releaseSamples);
              }

              // Síntesis aditiva (armónicos ricos para timbre de viento/cuerda)
              final double signal =
                  StemFallbackDspConstants.melodyFundamentalGain *
                      math.sin(2.0 * math.pi * frequency * t) +
                  StemFallbackDspConstants.melodySecondHarmonicGain *
                      math.sin(4.0 * math.pi * frequency * t) +
                  StemFallbackDspConstants.melodyThirdHarmonicGain *
                      math.sin(6.0 * math.pi * frequency * t);

              buffer[sampleIndex] +=
                  signal *
                  envelope *
                  StemFallbackDspConstants.melodyPcmAmplitudeScale;
            }
          }
        }
      }
      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }

  /// Sintetiza el stem de clics métricos del metrónomo como arreglo PCM.
  Float64List synthesizeMetronomeSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());

    int currentMeasureStartTick960 = 0;

    for (final measure in score.measures) {
      final beatOffsets = measure.timeSignature.toTheory().beatStartTicks;

      for (int b = 0; b < beatOffsets.length; b++) {
        final beatTick960 = currentMeasureStartTick960 + beatOffsets[b];
        final beatStartSec = ticksToMs(beatTick960, effectiveTempoMap) / 1000.0;
        final beatStartSample = (beatStartSec * sampleRate).round();
        if (beatStartSample >= totalSamples) break;

        final isDownbeat = (b == 0);
        final clickBytes = PcmWavSynthesizer.generateMetronomeClickWav(
          isDownbeat: isDownbeat,
          sampleRate: sampleRate,
        );

        // Extraer muestras PCM de los datos del WAV (después de la cabecera de 44 bytes)
        final pcmData = ByteData.sublistView(clickBytes, 44);
        final clickSampleCount = pcmData.lengthInBytes ~/ 2;

        for (int c = 0; c < clickSampleCount; c++) {
          final targetIndex = beatStartSample + c;
          if (targetIndex >= totalSamples) break;
          final sampleVal = pcmData.getInt16(c * 2, Endian.little);
          buffer[targetIndex] += sampleVal.toDouble();
        }
      }

      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }

  /// Sintetiza el stem de acompañamiento armónico (pads/acordes de fondo).
  Float64List synthesizeAccompanimentSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());
    int currentMeasureStartTick960 = 0;

    if (soundFontService != null || polyphonicPool != null) {
      final chordEvents = <OfflineNoteEvent>[];
      for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
        final measure = score.measures[mIdx];
        final measureTicks960 = measure.timeSignature.totalTicks960;
        final measureStartSec =
            ticksToMs(currentMeasureStartTick960, effectiveTempoMap) / 1000.0;
        final measureEndSec =
            ticksToMs(
              currentMeasureStartTick960 + measureTicks960,
              effectiveTempoMap,
            ) /
            1000.0;
        final measureDuration = measureEndSec - measureStartSec;

        int rootMidi = 48; // C3
        if (measure.notes.isNotEmpty) {
          final firstNote = measure.notes.firstWhere(
            (n) => !n.isRest && n.noteName != "--" && n.noteName.isNotEmpty,
            orElse: () => measure.notes.first,
          );
          if (!firstNote.isRest &&
              firstNote.noteName != "--" &&
              firstNote.noteName.isNotEmpty) {
            rootMidi =
                CanonicalMidiExporter.noteNameToMidiPitch(firstNote.noteName) -
                12;
            if (rootMidi < 36) rootMidi += 12;
          }
        }

        for (final interval in const [0, 4, 7]) {
          chordEvents.add(
            OfflineNoteEvent(
              startSeconds: measureStartSec,
              durationSeconds: measureDuration,
              midiPitch: (rootMidi + interval).clamp(21, 108),
              velocity: 72,
              patch: sf2Patch,
            ),
          );
        }

        currentMeasureStartTick960 += measureTicks960;
      }

      return _scoreRenderer.renderEventsSamples(
        events: chordEvents,
        totalSamples: totalSamples,
        sampleRate: sampleRate,
        a4Ref: a4Ref,
        soundFontService: soundFontService,
        sf2Patch: sf2Patch,
        polyphonicPool: polyphonicPool,
      );
    }

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureTicks960 = measure.timeSignature.totalTicks960;
      final measureStartSec =
          ticksToMs(currentMeasureStartTick960, effectiveTempoMap) / 1000.0;
      final measureEndSec =
          ticksToMs(
            currentMeasureStartTick960 + measureTicks960,
            effectiveTempoMap,
          ) /
          1000.0;
      final measureDuration = measureEndSec - measureStartSec;
      final startSample = (measureStartSec * sampleRate).round();
      final measureSamples = (measureDuration * sampleRate).round();
      final endSample = math.min(totalSamples, startSample + measureSamples);

      // Determinar nota tónica aproximada para el acorde
      int rootMidi = 48; // C3
      if (measure.notes.isNotEmpty) {
        final firstNote = measure.notes.firstWhere(
          (n) => n.noteName != "--" && n.noteName.isNotEmpty,
          orElse: () => measure.notes.first,
        );
        if (firstNote.noteName != "--" && firstNote.noteName.isNotEmpty) {
          rootMidi =
              CanonicalMidiExporter.noteNameToMidiPitch(firstNote.noteName) -
              12;
          if (rootMidi < 36) rootMidi += 12;
        }
      }

      final fRoot = StemAudioSynthesizer.midiPitchToFrequency(
        rootMidi,
        referencePitchHz: a4Ref,
      );
      final fThird = StemAudioSynthesizer.midiPitchToFrequency(
        rootMidi + 4,
        referencePitchHz: a4Ref,
      ); // Tercera mayor
      final fFifth = StemAudioSynthesizer.midiPitchToFrequency(
        rootMidi + 7,
        referencePitchHz: a4Ref,
      ); // Quinta justa

      final attackSamples =
          (sampleRate * StemFallbackDspConstants.accompanimentAttackSeconds)
              .round();
      final releaseSamples =
          (sampleRate * StemFallbackDspConstants.accompanimentReleaseSeconds)
              .round();
      final activeLength = endSample - startSample;
      final releaseStartIndex = math.max(0, activeLength - releaseSamples);

      for (int s = 0; s < activeLength; s++) {
        final targetIndex = startSample + s;
        if (targetIndex >= totalSamples) break;

        final double t = s / sampleRate;

        double envelope =
            StemFallbackDspConstants.accompanimentSustainAmplitude;
        if (s < attackSamples && attackSamples > 0) {
          envelope =
              (s / attackSamples) *
              StemFallbackDspConstants.accompanimentSustainAmplitude;
        } else if (s >= releaseStartIndex && releaseSamples > 0) {
          envelope =
              StemFallbackDspConstants.accompanimentSustainAmplitude *
              (1.0 - (s - releaseStartIndex) / releaseSamples);
        }

        final double signal =
            StemFallbackDspConstants.accompanimentRootGain *
                math.sin(2.0 * math.pi * fRoot * t) +
            StemFallbackDspConstants.accompanimentThirdGain *
                math.sin(2.0 * math.pi * fThird * t) +
            StemFallbackDspConstants.accompanimentFifthGain *
                math.sin(2.0 * math.pi * fFifth * t);

        buffer[targetIndex] +=
            signal *
            envelope *
            StemFallbackDspConstants.accompanimentPcmAmplitudeScale;
      }

      currentMeasureStartTick960 += measureTicks960;
    }

    return buffer;
  }

  /// Sintetiza un stem de audio adaptado al rol tímbrico e instrumentación de la pista [track].
  Float64List synthesizeTrackSamples({
    required AudioTrack track,
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    // Multiplicador armónico adaptativo según el icono o id del instrumento
    double freqMultiplier = 1.0;
    final icon = track.instrumentIcon.toLowerCase();
    final id = track.id.toLowerCase();

    if (icon == 'bass' || id.contains('bass') || id.contains('bajo')) {
      freqMultiplier = 0.5; // Octava grave
    } else if (icon == 'flute' ||
        id.contains('flute') ||
        id.contains('flauta')) {
      freqMultiplier = 2.0; // Octava aguda
    } else if (icon == 'guitar' ||
        id.contains('guitar') ||
        id.contains('guitarra')) {
      freqMultiplier =
          1.5; // Quinta justa armonica (neutral entre mayor y menor)
    } else {
      freqMultiplier = 1.0; // Registro unisono seguro sin disonancias modales
    }

    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());
    int currentMeasureStartTick960 = 0;

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureScale = measure.ticksPerQuarter == ppq
          ? 1
          : (ppq ~/
                (measure.ticksPerQuarter > 0
                    ? measure.ticksPerQuarter
                    : score.ticksPerQuarter));
      for (final note in measure.notes) {
        if (note.isRest || note.noteName.isEmpty || note.noteName == "--") {
          continue;
        }

        final double baseFreq = NoteEntity.frequencyForNote(
          note.noteName,
          a4Ref: a4Ref,
        );
        if (baseFreq <= 20.0) continue;
        final double noteFreq = (baseFreq * freqMultiplier).clamp(30.0, 4200.0);

        final startTickGlobal960 =
            currentMeasureStartTick960 + (note.startTick * measureScale);
        final endTickGlobal960 =
            startTickGlobal960 + (note.durationTicks * measureScale);
        final noteStartSec =
            ticksToMs(startTickGlobal960, effectiveTempoMap) / 1000.0;
        final noteEndSec =
            ticksToMs(endTickGlobal960, effectiveTempoMap) / 1000.0;
        final startSample = (noteStartSec * sampleRate).round();
        final noteSamples = ((noteEndSec - noteStartSec) * sampleRate).round();
        final endSample = math.min(totalSamples, startSample + noteSamples);
        final activeLength = endSample - startSample;

        final attackSamples =
            (sampleRate * StemFallbackDspConstants.trackAttackSeconds).round();
        final releaseSamples =
            (sampleRate * StemFallbackDspConstants.trackReleaseSeconds).round();
        final releaseStartIndex = math.max(0, activeLength - releaseSamples);

        for (int s = 0; s < activeLength; s++) {
          final targetIndex = startSample + s;
          if (targetIndex >= totalSamples) break;

          final double t = s / sampleRate;

          double envelope = StemFallbackDspConstants.trackSustainAmplitude;
          if (s < attackSamples && attackSamples > 0) {
            envelope =
                (s / attackSamples) *
                StemFallbackDspConstants.trackSustainAmplitude;
          } else if (s >= releaseStartIndex && releaseSamples > 0) {
            envelope =
                StemFallbackDspConstants.trackSustainAmplitude *
                (1.0 - (s - releaseStartIndex) / releaseSamples);
          }

          final double sampleValue =
              (math.sin(2.0 * math.pi * noteFreq * t) +
                  StemFallbackDspConstants.trackSecondHarmonicGain *
                      math.sin(4.0 * math.pi * noteFreq * t)) *
              envelope *
              StemFallbackDspConstants.trackPcmAmplitudeScale;

          buffer[targetIndex] += sampleValue;
        }
      }
      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }
}
