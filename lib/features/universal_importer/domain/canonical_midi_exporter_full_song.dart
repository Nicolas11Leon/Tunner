part of 'canonical_midi_exporter.dart';

mixin _CanonicalMidiFullSongExporter {
  void _appendMetaEvent(
    _TrackEventCollector collector,
    ({int tick, List<int> data}) meta,
  );

  ({int tick, List<int> data}) _timeSignatureEvent(
    int absoluteTick,
    TimeSignature ts,
  );

  void _appendTempoMapEvents({
    required _TrackEventCollector collector,
    required theory.TempoMap tempoMap,
    required int targetPpq,
  });

  void _appendKeyMapEvents({
    required _TrackEventCollector collector,
    required theory.KeyMap keyMap,
    required int targetPpq,
  });

  void _emitMergedNoteSpans({
    required _TrackEventCollector collector,
    required List<_NoteSpan> rawSpans,
  });

  Uint8List _serializeTrackEvents(
    List<_MidiEvent> events, {
    int minEndTick = 0,
  });

  Uint8List _assembleMidiFile({
    required int format,
    required List<Uint8List> tracks,
    required int targetPpq,
  });

  Uint8List _exportFullSongMultiPart({
    required theory.FullSongScore score,
    int? bpm,
    String? trackName,
  }) {
    const int targetPpq = theory.ppq;
    final int safeBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final String resolvedTitle =
        (trackName != null && trackName.trim().isNotEmpty)
        ? trackName.trim()
        : score.metadata.title;

    final tracks = <Uint8List>[];

    // Pista 0: Conductor (Nombre, Tempo, Time Signatures)
    final metaCollector = _TrackEventCollector();
    final titleBytes = utf8.encode(resolvedTitle);
    metaCollector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [
        0xFF,
        0x03,
        ...CanonicalMidiExporter.encodeVlq(titleBytes.length),
        ...titleBytes,
      ],
    );
    final int usPerBeat = (60000000.0 / safeBpm).round().clamp(1, 0xFFFFFF);
    metaCollector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [
        0xFF,
        0x51,
        0x03,
        (usPerBeat >> 16) & 0xFF,
        (usPerBeat >> 8) & 0xFF,
        usPerBeat & 0xFF,
      ],
    );
    final refMeasures = score.parts.isNotEmpty
        ? score.measuresForPart(score.parts.first)
        : score.measures;
    if (refMeasures.isEmpty) {
      final tsEv = _timeSignatureEvent(0, TimeSignature.commonTime44);
      metaCollector.add(
        absoluteTick: tsEv.tick,
        priority: _MidiEventPriority.meta,
        data: tsEv.data,
      );
    } else {
      int measureBaseTick = 0;
      TimeSignature? prevTs;
      for (final m in refMeasures) {
        final ts = TimeSignature.fromTheory(m.timeSignature);
        if (prevTs == null || ts != prevTs) {
          final tsEv = _timeSignatureEvent(measureBaseTick, ts);
          metaCollector.add(
            absoluteTick: tsEv.tick,
            priority: _MidiEventPriority.meta,
            data: tsEv.data,
          );
          prevTs = ts;
        }
        measureBaseTick += m.timeSignature.totalTicks;
      }
    }
    tracks.add(_serializeTrackEvents(metaCollector.toList()));

    // Pistas 1..N: Una pista por Part
    int melodicChannelIdx = 0;
    for (final part in score.parts) {
      int channel;
      if (part.isPercussion) {
        channel = 9;
      } else {
        channel = melodicChannelIdx % 15;
        if (channel >= 9) channel += 1;
        melodicChannelIdx++;
      }

      final trackCollector = _TrackEventCollector();
      final partNameBytes = utf8.encode(
        part.id.isNotEmpty ? part.id : part.instrumentId,
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.meta,
        data: [
          0xFF,
          0x03,
          ...CanonicalMidiExporter.encodeVlq(partNameBytes.length),
          ...partNameBytes,
        ],
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );

      final measures = score.measuresForPart(part);
      final int transp = part.isPercussion ? 0 : part.transposition.semitones;
      int measureStartTick = 0;
      for (final m in measures) {
        for (final voiceNotes in m.voices.values) {
          int cursor = 0;
          for (final note in voiceNotes) {
            if (note.grace) continue;
            final int noteTicks = note.ticks;
            final int startTick = measureStartTick + cursor;
            final int endTick = startTick + noteTicks;
            cursor += noteTicks;

            final int? rawMidi = note.effectiveMidiPitch;
            if (rawMidi == null) continue;
            final int midiPitch = (rawMidi + transp).clamp(0, 127);
            final int vel = note.velocity.clamp(1, 127);

            trackCollector.add(
              absoluteTick: startTick,
              priority: _MidiEventPriority.noteOn,
              data: [0x90 | channel, midiPitch, vel],
            );
            trackCollector.add(
              absoluteTick: endTick,
              priority: _MidiEventPriority.noteOff,
              data: [0x80 | channel, midiPitch, 0],
            );
          }
        }
        measureStartTick += m.timeSignature.totalTicks;
      }

      tracks.add(_serializeTrackEvents(trackCollector.toList()));
    }
    return _assembleMidiFile(format: 1, tracks: tracks, targetPpq: targetPpq);
  }

  /// Exporta un [theory.FullSongScore] a bytes Standard MIDI File en resolucion canonica PPQ = 960.
  Uint8List _exportFullSongWithMaps(
    theory.FullSongScore song, {
    theory.TempoMap? tempoMap,
    theory.KeyMap? keyMap,
    int? format,
  }) {
    const targetPpq = theory.ppq;
    final initialBpm = song.metadata.initialTempo > 0
        ? song.metadata.initialTempo.clamp(20.0, 300.0)
        : 120.0;
    final effectiveTempoMap =
        tempoMap ?? theory.TempoMap.constant(initialBpm.toDouble());
    final effectiveKeyMap = keyMap ?? theory.KeyMap.constant();
    final trackName = song.metadata.title.isNotEmpty
        ? song.metadata.title
        : 'Tunner Composition';

    int totalScoreMidiTicks = 0;
    for (final measure in song.measures) {
      totalScoreMidiTicks += measure.timeSignature.totalTicks;
    }

    final parts = song.parts.isNotEmpty
        ? song.parts
        : <theory.Part>[
            theory.Part(
              id: 'part_1',
              instrumentId: 'acoustic_grand_piano',
              gmProgram: 0,
              bank: 0,
              channel: 0,
              staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
              transposition: theory.Interval.unison,
              range: theory.Range(
                minPitch: theory.SpelledPitch.fromMidi(0),
                maxPitch: theory.SpelledPitch.fromMidi(127),
              ),
            ),
          ];

    final useFormat1 = (format == 1) || (format == null && parts.length > 1);

    if (!useFormat1) {
      final collector = _TrackEventCollector();
      final part = parts.first;
      final channel = part.channel & 0x0F;
      _appendFullSongMetaEvents(
        collector: collector,
        song: song,
        trackName: trackName,
        tempoMap: effectiveTempoMap,
        keyMap: effectiveKeyMap,
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );
      _appendFullSongNotes(
        collector: collector,
        measures: song.measures,
        channel: channel,
        staff: 1,
      );
      final trackData = _serializeTrackEvents(
        collector.toList(),
        minEndTick: totalScoreMidiTicks,
      );
      return _assembleMidiFile(
        format: 0,
        tracks: [trackData],
        targetPpq: targetPpq,
      );
    }

    final tracks = <Uint8List>[];
    final metaCollector = _TrackEventCollector();
    _appendFullSongMetaEvents(
      collector: metaCollector,
      song: song,
      trackName: trackName,
      tempoMap: effectiveTempoMap,
      keyMap: effectiveKeyMap,
    );
    tracks.add(
      _serializeTrackEvents(
        metaCollector.toList(),
        minEndTick: totalScoreMidiTicks,
      ),
    );

    for (int i = 0; i < parts.length; i++) {
      final part = parts[i];
      final channel = part.channel & 0x0F;
      final collector = _TrackEventCollector();
      final partNameBytes = utf8.encode(
        part.instrumentId.isNotEmpty ? part.instrumentId : part.id,
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.meta,
        data: [
          0xFF,
          0x03,
          ...CanonicalMidiExporter.encodeVlq(partNameBytes.length),
          ...partNameBytes,
        ],
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );
      // En FullSongScore con multiples partes, la primera parte consume todas las voces si no hay filtro por parte.
      if (i == 0) {
        _appendFullSongNotes(
          collector: collector,
          measures: song.measures,
          channel: channel,
          staff: i + 1,
        );
      }
      tracks.add(
        _serializeTrackEvents(
          collector.toList(),
          minEndTick: totalScoreMidiTicks,
        ),
      );
    }

    return _assembleMidiFile(format: 1, tracks: tracks, targetPpq: targetPpq);
  }

  void _appendFullSongMetaEvents({
    required _TrackEventCollector collector,
    required theory.FullSongScore song,
    required String trackName,
    required theory.TempoMap tempoMap,
    required theory.KeyMap keyMap,
  }) {
    final nameBytes = utf8.encode(trackName);
    collector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [
        0xFF,
        0x03,
        ...CanonicalMidiExporter.encodeVlq(nameBytes.length),
        ...nameBytes,
      ],
    );

    _appendTempoMapEvents(
      collector: collector,
      tempoMap: tempoMap,
      targetPpq: theory.ppq,
    );

    if (song.measures.isEmpty) {
      _appendMetaEvent(
        collector,
        _timeSignatureEvent(0, TimeSignature.commonTime44),
      );
    } else {
      int tick = 0;
      theory.TimeSignature? prevTs;
      for (final measure in song.measures) {
        if (prevTs == null || measure.timeSignature != prevTs) {
          _appendMetaEvent(
            collector,
            _timeSignatureEvent(
              tick,
              TimeSignature.fromTheory(measure.timeSignature),
            ),
          );
          prevTs = measure.timeSignature;
        }
        tick += measure.timeSignature.totalTicks;
      }
    }

    _appendKeyMapEvents(
      collector: collector,
      keyMap: keyMap,
      targetPpq: theory.ppq,
    );
  }

  void _appendFullSongNotes({
    required _TrackEventCollector collector,
    required List<theory.TheoryMeasure> measures,
    required int channel,
    required int staff,
  }) {
    final rawSpans = <_NoteSpan>[];
    int measureBaseTick = 0;
    int orderCounter = 0;

    for (final measure in measures) {
      final sortedVoiceKeys = measure.voices.keys.toList()..sort();
      for (final voiceId in sortedVoiceKeys) {
        int cursorTick = 0;
        for (final note in measure.voices[voiceId]!) {
          if (note.grace) continue;
          final durationTicks = note.ticks;
          if (durationTicks <= 0) continue;

          if (note.pitch != null) {
            final velocity = note.velocity != 64
                ? note.velocity.clamp(1, 127)
                : CanonicalMidiExporter.resolveVelocity(
                    dynamicMarking: note.dynamic,
                    fallbackVelocity: note.velocity,
                  );
            rawSpans.add(
              _NoteSpan(
                staff: staff,
                voice: note.voice,
                channel: channel,
                midiPitch: note.pitch!.midi,
                startTick: measureBaseTick + cursorTick,
                endTick: measureBaseTick + cursorTick + durationTicks,
                velocity: velocity,
                tieStart: note.tie.start,
                tieStop: note.tie.stop,
                originalOrder: orderCounter++,
              ),
            );
          }

          cursorTick += durationTicks;
        }
      }
      measureBaseTick += measure.timeSignature.totalTicks;
    }

    _emitMergedNoteSpans(collector: collector, rawSpans: rawSpans);
  }
}
