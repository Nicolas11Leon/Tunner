part of 'canonical_midi_exporter.dart';

mixin _CanonicalMidiSerialization {
  static const int _linearTempoStepTicks960 = theory.ppq ~/ 4;

  int _computeTotalScoreMidiTicks({
    required HierarchicalScore score,
    required int targetPpq,
  }) {
    int total = 0;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      total += (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }
    return total;
  }

  int _measureTicks960(HierarchicalScore score, int measureIndex) {
    final measure = score.measures[measureIndex];
    if (measureIndex == 0 &&
        score.anacrusis != null &&
        score.anacrusis!.isIncompleteMeasure) {
      return score.anacrusis!.durationTicks;
    }
    return measure.timeSignature.totalTicks960;
  }

  void _appendGlobalMetaEvents({
    required _TrackEventCollector collector,
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int targetPpq,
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

    final scoreTempoMap = score.tempoMap;
    final useScoreTempoMap =
        scoreTempoMap != null &&
        (requestedBpm == null ||
            requestedBpm == score.baseBpm ||
            requestedBpm == scoreTempoMap.events.first.quarterBpm.round());
    final effectiveTempoMap = useScoreTempoMap
        ? scoreTempoMap
        : theory.TempoMap.constant(resolvedBpm.toDouble());

    _appendTempoMapEvents(
      collector: collector,
      tempoMap: effectiveTempoMap,
      targetPpq: targetPpq,
    );

    if (score.measures.isEmpty) {
      _appendMetaEvent(
        collector,
        _timeSignatureEvent(0, TimeSignature.commonTime44),
      );
      if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
        _appendKeyMapEvents(
          collector: collector,
          keyMap: score.keyMap!,
          targetPpq: targetPpq,
        );
      } else {
        _appendMetaEvent(collector, _keySignatureEvent(0, 0, modeByte: 0x00));
      }
      return;
    }

    int measureBaseTick = 0;
    TimeSignature? prevTs;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      if (prevTs == null || measure.timeSignature != prevTs) {
        _appendMetaEvent(
          collector,
          _timeSignatureEvent(measureBaseTick, measure.timeSignature),
        );
        prevTs = measure.timeSignature;
      }
      measureBaseTick +=
          (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }

    if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
      _appendKeyMapEvents(
        collector: collector,
        keyMap: score.keyMap!,
        targetPpq: targetPpq,
      );
    } else {
      int keyTick = 0;
      (int fifths, int modeByte)? prevKey;
      for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
        final measure = score.measures[mIdx];
        final clampedFifths = measure.keySignatureFifths.clamp(-7, 7);
        final modeByte = _keyModeToMidiByte(measure.keyMode);
        if (prevKey == null ||
            clampedFifths != prevKey.$1 ||
            modeByte != prevKey.$2) {
          _appendMetaEvent(
            collector,
            _keySignatureEvent(keyTick, clampedFifths, modeByte: modeByte),
          );
          prevKey = (clampedFifths, modeByte);
        }
        keyTick += (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
      }
    }
  }

  void _appendTempoMapEvents({
    required _TrackEventCollector collector,
    required theory.TempoMap tempoMap,
    required int targetPpq,
  }) {
    final events = tempoMap.events;
    for (int i = 0; i < events.length; i++) {
      final current = events[i];
      final evTickMidi = (current.tick * targetPpq) ~/ theory.ppq;
      final usPerBeat = current.microsecondsPerQuarter.clamp(1, 0xFFFFFF);
      _appendMetaEvent(collector, _tempoEvent(evTickMidi, usPerBeat));

      if (current.curve == theory.TempoCurveType.linear &&
          i + 1 < events.length) {
        final next = events[i + 1];
        final span960 = next.tick - current.tick;
        if (span960 > 0 &&
            (next.quarterBpm - current.quarterBpm).abs() > 1e-6) {
          final step960 = span960 <= theory.ppq
              ? math.max(60, span960 ~/ 4)
              : _linearTempoStepTicks960;
          for (int t = current.tick + step960; t < next.tick; t += step960) {
            final stepUs = tempoMap
                .microsecondsPerQuarterAtTick(t)
                .clamp(1, 0xFFFFFF);
            final stepTickMidi = (t * targetPpq) ~/ theory.ppq;
            _appendMetaEvent(collector, _tempoEvent(stepTickMidi, stepUs));
          }
        }
      }
    }
  }

  void _appendKeyMapEvents({
    required _TrackEventCollector collector,
    required theory.KeyMap keyMap,
    required int targetPpq,
  }) {
    (int fifths, int modeByte)? prevKey;
    for (final change in keyMap.changes) {
      final tickMidi = (change.tick * targetPpq) ~/ theory.ppq;
      final fifths = change.fifths.clamp(-7, 7);
      final modeByte = _keyModeToMidiByte(change.mode);
      if (prevKey == null || fifths != prevKey.$1 || modeByte != prevKey.$2) {
        _appendMetaEvent(
          collector,
          _keySignatureEvent(tickMidi, fifths, modeByte: modeByte),
        );
        prevKey = (fifths, modeByte);
      }
    }
  }

  void _appendMetaEvent(
    _TrackEventCollector collector,
    ({int tick, List<int> data}) meta,
  ) {
    collector.add(
      absoluteTick: meta.tick,
      priority: _MidiEventPriority.meta,
      data: meta.data,
    );
  }

  ({int tick, List<int> data}) _tempoEvent(int absoluteTick, int usPerBeat) {
    return (
      tick: absoluteTick,
      data: [
        0xFF,
        0x51,
        0x03,
        (usPerBeat >> 16) & 0xFF,
        (usPerBeat >> 8) & 0xFF,
        usPerBeat & 0xFF,
      ],
    );
  }

  ({int tick, List<int> data}) _timeSignatureEvent(
    int absoluteTick,
    TimeSignature ts,
  ) {
    int denomPower = 2;
    if (ts.denominator == 1) denomPower = 0;
    if (ts.denominator == 2) denomPower = 1;
    if (ts.denominator == 8) denomPower = 3;
    if (ts.denominator == 16) denomPower = 4;
    if (ts.denominator == 32) denomPower = 5;

    return (
      tick: absoluteTick,
      data: [0xFF, 0x58, 0x04, ts.numerator, denomPower, 24, 8],
    );
  }

  ({int tick, List<int> data}) _keySignatureEvent(
    int absoluteTick,
    int fifths, {
    int modeByte = 0x00,
  }) {
    final sfByte = fifths < 0 ? (256 + fifths) & 0xFF : fifths & 0xFF;
    return (
      tick: absoluteTick,
      data: [0xFF, 0x59, 0x02, sfByte, modeByte & 0x01],
    );
  }

  static int _keyModeToMidiByte(theory.KeyMode mode) {
    return switch (mode) {
      theory.KeyMode.major ||
      theory.KeyMode.lydian ||
      theory.KeyMode.mixolydian => 0x00,
      theory.KeyMode.minor ||
      theory.KeyMode.harmonicMinor ||
      theory.KeyMode.melodicMinor ||
      theory.KeyMode.dorian ||
      theory.KeyMode.phrygian ||
      theory.KeyMode.locrian => 0x01,
    };
  }

  void _appendScoreNoteEvents({
    required _TrackEventCollector collector,
    required HierarchicalScore score,
    required int channel,
    required int targetPpq,
    int? filterStaff,
    int? filterVoice,
  }) {
    final rawSpans = <_NoteSpan>[];
    int measureBaseTick = 0;
    int orderCounter = 0;

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureTpq = measure.ticksPerQuarter > 0
          ? measure.ticksPerQuarter
          : (score.ticksPerQuarter > 0
                ? score.ticksPerQuarter
                : theory.legacyTicksPerQuarter);
      final measureTicksTotal =
          (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;

      for (final note in measure.notes) {
        if (CanonicalMidiExporter._isRestNote(note)) continue;
        if (filterStaff != null && note.staff != filterStaff) continue;
        if (filterVoice != null && note.voice != filterVoice) continue;

        final midiPitch =
            note.midiPitch ??
            CanonicalMidiExporter.noteNameToMidiPitch(note.noteName);
        final noteChannel = note.isPercussion ? 9 : channel;
        final startMidiTick =
            measureBaseTick + ((note.startTick * targetPpq) ~/ measureTpq);
        final durationMidiTicks =
            (note.durationTicks * targetPpq) ~/ measureTpq;
        if (durationMidiTicks <= 0) continue;

        final velocity = CanonicalMidiExporter.resolveVelocity(
          explicitVelocity: note.velocity,
          dynamicMarking: note.dynamicMarking,
        );

        rawSpans.add(
          _NoteSpan(
            staff: note.staff,
            voice: note.voice,
            channel: noteChannel,
            midiPitch: midiPitch,
            startTick: startMidiTick,
            endTick: startMidiTick + durationMidiTicks,
            velocity: velocity,
            tieStart: note.tieStart,
            tieStop: note.tieStop,
            originalOrder: orderCounter++,
          ),
        );
      }

      measureBaseTick += measureTicksTotal;
    }

    _emitMergedNoteSpans(collector: collector, rawSpans: rawSpans);
  }

  void _emitMergedNoteSpans({
    required _TrackEventCollector collector,
    required List<_NoteSpan> rawSpans,
  }) {
    if (rawSpans.isEmpty) return;

    rawSpans.sort((a, b) {
      final tickCmp = a.startTick.compareTo(b.startTick);
      if (tickCmp != 0) return tickCmp;
      final staffCmp = a.staff.compareTo(b.staff);
      if (staffCmp != 0) return staffCmp;
      final voiceCmp = a.voice.compareTo(b.voice);
      if (voiceCmp != 0) return voiceCmp;
      final pitchCmp = a.midiPitch.compareTo(b.midiPitch);
      if (pitchCmp != 0) return pitchCmp;
      return a.originalOrder.compareTo(b.originalOrder);
    });

    final mergedSpans = <_NoteSpan>[];
    final activeTies = <(int staff, int voice, int midiPitch), _NoteSpan>{};

    for (final span in rawSpans) {
      final key = (span.staff, span.voice, span.midiPitch);
      final openTie = activeTies[key];

      if (openTie != null) {
        final isContiguous = span.startTick == openTie.endTick;
        final isExplicitOverlapStop =
            span.tieStop &&
            span.startTick >= openTie.startTick &&
            span.startTick <= openTie.endTick;
        if (isContiguous || isExplicitOverlapStop) {
          if (span.endTick > openTie.endTick) {
            openTie.endTick = span.endTick;
          }
          if (!span.tieStart) {
            activeTies.remove(key);
          }
          continue;
        }
        activeTies.remove(key);
      }

      mergedSpans.add(span);
      if (span.tieStart) {
        activeTies[key] = span;
      }
    }

    for (final span in mergedSpans) {
      collector.add(
        absoluteTick: span.startTick,
        priority: _MidiEventPriority.noteOn,
        data: [0x90 | span.channel, span.midiPitch, span.velocity],
      );
      collector.add(
        absoluteTick: span.endTick,
        priority: _MidiEventPriority.noteOff,
        data: [0x80 | span.channel, span.midiPitch, 0],
      );
    }
  }

  Uint8List _serializeTrackEvents(
    List<_MidiEvent> events, {
    int minEndTick = 0,
  }) {
    events.sort((a, b) {
      final tickCmp = a.absoluteTick.compareTo(b.absoluteTick);
      if (tickCmp != 0) return tickCmp;
      final prioCmp = a.priority.value.compareTo(b.priority.value);
      if (prioCmp != 0) return prioCmp;
      return a.originalIndex.compareTo(b.originalIndex);
    });

    final int lastEventTick = events.isNotEmpty ? events.last.absoluteTick : 0;
    final int eotTick = math.max(minEndTick, lastEventTick);
    final allEvents = <_MidiEvent>[
      ...events,
      _MidiEvent(
        absoluteTick: eotTick,
        priority: _MidiEventPriority.endOfTrack,
        originalIndex: events.length,
        data: const [0xFF, 0x2F, 0x00],
      ),
    ];

    final trackBytes = BytesBuilder(copy: false);
    int previousTick = 0;

    for (final event in allEvents) {
      final int deltaTick = math.max(0, event.absoluteTick - previousTick);
      trackBytes.add(CanonicalMidiExporter.encodeVlq(deltaTick));
      trackBytes.add(event.data);
      previousTick = event.absoluteTick;
    }

    return trackBytes.toBytes();
  }

  Uint8List _assembleMidiFile({
    required int format,
    required List<Uint8List> tracks,
    required int targetPpq,
  }) {
    final midiFile = BytesBuilder(copy: false);
    final trackCount = tracks.length;

    midiFile.add([0x4D, 0x54, 0x68, 0x64]);
    midiFile.add([0x00, 0x00, 0x00, 0x06]);
    midiFile.add([(format >> 8) & 0xFF, format & 0xFF]);
    midiFile.add([(trackCount >> 8) & 0xFF, trackCount & 0xFF]);
    midiFile.add([(targetPpq >> 8) & 0xFF, targetPpq & 0xFF]);

    for (final trackData in tracks) {
      midiFile.add([0x4D, 0x54, 0x72, 0x6B]);
      final trackLength = trackData.length;
      midiFile.add([
        (trackLength >> 24) & 0xFF,
        (trackLength >> 16) & 0xFF,
        (trackLength >> 8) & 0xFF,
        trackLength & 0xFF,
      ]);
      midiFile.add(trackData);
    }

    return midiFile.toBytes();
  }
}
