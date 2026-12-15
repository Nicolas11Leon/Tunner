part of 'canonical_musicxml_exporter.dart';

class _MusicXmlLowerer {
  const _MusicXmlLowerer();
  XmlPartSpec _lowerHierarchicalScore({
    required HierarchicalScore score,
    required String title,
    required String instrumentName,
  }) {
    final usesPpq960 =
        score.schemaVersion >= HierarchicalScore.currentSchemaVersion ||
        score.ticksPerQuarter == theory.ppq ||
        score.measures.any((m) => m.ticksPerQuarter == theory.ppq);
    final targetDivisions = usesPpq960 ? theory.ppq : 4;

    int maxStaffInNotes = 1;
    for (final m in score.measures) {
      for (final n in m.notes) {
        if (n.staff > maxStaffInNotes) {
          maxStaffInNotes = n.staff;
        }
      }
    }
    final effectiveStaffCount = math.max(score.staffCount, maxStaffInNotes);

    final clefs = List<XmlClefSpec>.generate(effectiveStaffCount, (idx) {
      final staffNum = idx + 1;
      if (staffNum == 1 && score.measures.isNotEmpty) {
        return XmlClefSpec.fromClefType(score.measures.first.clef);
      }
      return staffNum == 2
          ? const XmlClefSpec(sign: 'F', line: 4)
          : const XmlClefSpec(sign: 'G', line: 2);
    });

    final sourceMeasures = score.measures.isNotEmpty
        ? score.measures
        : [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: targetDivisions,
              notes: [
                HierarchicalNote.rest(
                  startTick: 0,
                  durationTicks: 4 * targetDivisions,
                ),
              ],
            ),
          ];

    final frames = <_MutableMeasureFrame>[];
    for (int mIdx = 0; mIdx < sourceMeasures.length; mIdx++) {
      final m = sourceMeasures[mIdx];
      final mDivisions = m.ticksPerQuarter > 0
          ? m.ticksPerQuarter
          : targetDivisions;
      final scale = targetDivisions ~/ mDivisions;
      final effectiveScale = scale > 0 ? scale : 1;
      final totalTicks = m.timeSignature.totalTicksForPpq(targetDivisions);
      frames.add(
        _MutableMeasureFrame(
          measureNumber: mIdx + 1,
          beats: m.timeSignature.numerator,
          beatType: m.timeSignature.denominator,
          additiveGroups: m.timeSignature.additiveGroups,
          keyFifths: m.keySignatureFifths.clamp(-7, 7),
          totalTicks: totalTicks > 0 ? totalTicks : 4 * targetDivisions,
        ),
      );

      // Escalar notas de entrada hacia targetDivisions y distribuirlas con particion
      frames[mIdx].sourceScale = effectiveScale;
    }

    // Asignar eventos de tempo a los compases correspondientes
    _assignTempoDirections(
      frames: frames,
      baseBpm: score.baseBpm > 0 ? score.baseBpm.toDouble() : 100.0,
      tempoMap: score.tempoMap,
      targetDivisions: targetDivisions,
    );

    // Rastreo de ligaduras explicitas pendientes por (staff, voice, step, alter, octave)
    final pendingTies = <(int, int, String, int, int), bool>{};

    for (int mIdx = 0; mIdx < sourceMeasures.length; mIdx++) {
      final m = sourceMeasures[mIdx];
      final scale = frames[mIdx].sourceScale;

      final sortedNotes = List<HierarchicalNote>.from(m.notes)
        ..sort((a, b) {
          final staffCmp = a.staff.compareTo(b.staff);
          if (staffCmp != 0) return staffCmp;
          final voiceCmp = a.voice.compareTo(b.voice);
          if (voiceCmp != 0) return voiceCmp;
          final tickCmp = a.startTick.compareTo(b.startTick);
          if (tickCmp != 0) return tickCmp;
          final aRest = _isRestNote(a) ? 1 : 0;
          final bRest = _isRestNote(b) ? 1 : 0;
          return aRest.compareTo(bRest);
        });

      for (final note in sortedNotes) {
        final isRest = _isRestNote(note);
        final scaledStart = math.max(0, note.startTick * scale);
        final scaledDuration = math.max(1, note.durationTicks * scale);
        final parsedPitch = isRest
            ? null
            : CanonicalPitchNotationCodec.parseOrDefault(note.noteName);

        final tieKey = parsedPitch == null
            ? null
            : (
                note.staff,
                note.voice,
                parsedPitch.step,
                parsedPitch.alter,
                parsedPitch.octave,
              );
        final bool origTieStop =
            !isRest &&
            (note.tieStop ||
                (tieKey != null && (pendingTies.remove(tieKey) ?? false)));
        final bool origTieStart = !isRest && note.isTied;

        _partitionAndPlaceNote(
          frames: frames,
          startMeasureIdx: mIdx,
          startTick: scaledStart,
          totalDurationTicks: scaledDuration,
          divisions: targetDivisions,
          isRest: isRest,
          isUnpitched: false,
          step: parsedPitch?.step ?? 'C',
          alter: parsedPitch?.alter ?? 0,
          octave: parsedPitch?.octave ?? 4,
          voice: note.voice,
          staff: note.staff,
          origTieStart: origTieStart,
          origTieStop: origTieStop,
          dynamicMarking: note.dynamicMarking,
          articulations: note.articulation == null
              ? const []
              : [note.articulation!],
          lyric: note.lyric,
        );

        if (origTieStart && tieKey != null) {
          pendingTies[tieKey] = true;
        }
      }
    }

    final finalizedMeasures = _finalizeMeasureFrames(
      frames: frames,
      divisions: targetDivisions,
    );

    return XmlPartSpec(
      id: 'P1',
      partName: title,
      instrumentId: 'P1-I1',
      instrumentName: instrumentName,
      midiChannel: 1,
      midiBank: 1,
      midiProgram: 1,
      divisions: targetDivisions,
      clefs: clefs,
      measures: finalizedMeasures,
    );
  }

  // ---------------------------------------------------------------------------
  // Lowering: FullSongScore -> List<XmlPartSpec>
  // ---------------------------------------------------------------------------

  List<XmlPartSpec> _lowerFullSongScore({
    required theory.FullSongScore score,
    Map<String, List<theory.TheoryMeasure>>? partMeasures,
    Map<String, theory.ChordTrack>? partChordTracks,
  }) {
    final usedIds = <String>{};
    final parts = score.parts.isNotEmpty
        ? score.parts
        : [
            theory.Part(
              id: 'P1',
              instrumentId: score.metadata.title,
              gmProgram: 0,
              bank: 0,
              channel: 0,
              staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
              transposition: theory.Interval.unison,
              range: theory.Range(
                minPitch: theory.SpelledPitch.parse('C2'),
                maxPitch: theory.SpelledPitch.parse('C7'),
              ),
            ),
          ];

    final specs = <XmlPartSpec>[];
    for (int pIdx = 0; pIdx < parts.length; pIdx++) {
      final part = parts[pIdx];
      final partId = MusicXml40NotationEngine.allocateXmlId(
        part.id,
        fallbackIndex: pIdx,
        usedIds: usedIds,
      );
      final instrId = '$partId-I1';
      final clefs = part.staves.isNotEmpty
          ? part.staves.map((s) => XmlClefSpec.fromClefType(s.clef)).toList()
          : const [XmlClefSpec(sign: 'G', line: 2)];
      final isPercussionPart =
          part.channel == 9 || clefs.any((c) => c.isPercussion);

      final rawMeasures =
          (partMeasures != null && partMeasures.containsKey(part.id))
          ? partMeasures[part.id]!
          : score.measures;

      final effectiveMeasures = rawMeasures.isNotEmpty
          ? rawMeasures
          : [
              theory.TheoryMeasure(
                measureNumber: 1,
                timeSignature: theory.TimeSignature.commonTime44,
                voices: {
                  1: [
                    theory.ExpressiveNote(
                      pitch: null,
                      duration: theory.MusicalDuration.whole,
                      voice: 1,
                    ),
                  ],
                },
              ),
            ];

      final chordTrack =
          (partChordTracks != null && partChordTracks.containsKey(part.id))
          ? partChordTracks[part.id]!
          : score.chordTrack;

      final frames = <_MutableMeasureFrame>[];
      for (int mIdx = 0; mIdx < effectiveMeasures.length; mIdx++) {
        final tm = effectiveMeasures[mIdx];
        final chord = chordTrack.entries[tm.measureNumber];
        frames.add(
          _MutableMeasureFrame(
            measureNumber: tm.measureNumber > 0 ? tm.measureNumber : mIdx + 1,
            beats: tm.timeSignature.numerator,
            beatType: tm.timeSignature.denominator,
            additiveGroups: tm.timeSignature.isAdditive
                ? tm.timeSignature.numeratorGroups
                : null,
            keyFifths: 0,
            totalTicks: tm.timeSignature.totalTicks > 0
                ? tm.timeSignature.totalTicks
                : 4 * theory.ppq,
            harmonies: chord != null
                ? [XmlHarmony.fromChordSymbol(chord)]
                : const [],
          ),
        );
      }

      final initialTempo = score.metadata.initialTempo > 0
          ? score.metadata.initialTempo
          : 120.0;
      _assignTempoDirections(
        frames: frames,
        baseBpm: initialTempo,
        tempoMap: null,
        targetDivisions: theory.ppq,
      );

      final pendingTies = <(int, int, String, int, int), bool>{};

      for (int mIdx = 0; mIdx < effectiveMeasures.length; mIdx++) {
        final tm = effectiveMeasures[mIdx];
        final sortedVoiceIds = tm.voices.keys.toList()..sort();

        for (final voiceId in sortedVoiceIds) {
          final voiceNotes = tm.voices[voiceId] ?? const [];
          final staffNum = (clefs.length > 1 && voiceId >= 2)
              ? math.min(voiceId, clefs.length)
              : 1;
          int cursorTick = frames[mIdx].maxEndTickForStream(staffNum, voiceId);

          for (final note in voiceNotes) {
            final isRest = note.pitch == null;
            final isUnpitched = !isRest && isPercussionPart;
            final step = note.pitch?.stepLetter ?? 'C';
            final alter = note.pitch?.alter ?? 0;
            final octave = note.pitch?.octave ?? 4;

            if (note.grace) {
              frames[mIdx].notes.add(
                XmlNoteEvent(
                  startTick: cursorTick,
                  durationTicks: 0,
                  isRest: isRest,
                  isUnpitched: isUnpitched,
                  isGrace: true,
                  step: step,
                  alter: alter,
                  octave: octave,
                  voice: voiceId,
                  staff: staffNum,
                  type: note.duration.base.musicXmlType,
                  dots: note.duration.dots,
                  tieStart: note.tie.start,
                  tieStop: note.tie.stop,
                  dynamicMarking: note.dynamic,
                  articulations: note.articulations,
                  slurStart: note.slur,
                  lyric: note.lyric,
                ),
              );
              continue;
            }

            final tieKey = isRest
                ? null
                : (staffNum, voiceId, step, alter, octave);
            final bool pendingStop =
                tieKey != null && (pendingTies.remove(tieKey) ?? false);
            final bool origTieStop = !isRest && (note.tie.stop || pendingStop);
            final bool origTieStart = !isRest && note.tie.start;

            final noteTicks = math.max(1, note.ticks);
            final currentCapacity = frames[mIdx].totalTicks;

            // Si la nota usa una tupla exacta que cabe en el compas actual, preservarla integra
            if (note.duration.tuplet != null &&
                cursorTick + noteTicks <= currentCapacity) {
              frames[mIdx].notes.add(
                XmlNoteEvent(
                  startTick: cursorTick,
                  durationTicks: noteTicks,
                  isRest: isRest,
                  isUnpitched: isUnpitched,
                  step: step,
                  alter: alter,
                  octave: octave,
                  voice: voiceId,
                  staff: staffNum,
                  type: note.duration.base.musicXmlType,
                  dots: note.duration.dots,
                  actualNotes: note.duration.tuplet!.actualNotes,
                  normalNotes: note.duration.tuplet!.normalNotes,
                  tieStart: origTieStart,
                  tieStop: origTieStop,
                  dynamicMarking: note.dynamic,
                  articulations: note.articulations,
                  slurStart: note.slur,
                  lyric: note.lyric,
                ),
              );
            } else {
              _partitionAndPlaceNote(
                frames: frames,
                startMeasureIdx: mIdx,
                startTick: cursorTick,
                totalDurationTicks: noteTicks,
                divisions: theory.ppq,
                isRest: isRest,
                isUnpitched: isUnpitched,
                step: step,
                alter: alter,
                octave: octave,
                voice: voiceId,
                staff: staffNum,
                origTieStart: origTieStart,
                origTieStop: origTieStop,
                dynamicMarking: note.dynamic,
                articulations: note.articulations,
                slurStart: note.slur,
                lyric: note.lyric,
              );
            }

            if (origTieStart && tieKey != null) {
              pendingTies[tieKey] = true;
            }
            cursorTick += noteTicks;
          }
        }
      }

      final finalizedMeasures = _finalizeMeasureFrames(
        frames: frames,
        divisions: theory.ppq,
      );

      final displayName = part.instrumentId.isNotEmpty
          ? part.instrumentId
          : partId;

      specs.add(
        XmlPartSpec(
          id: partId,
          partName: displayName,
          instrumentId: instrId,
          instrumentName: displayName,
          midiChannel: (part.channel + 1).clamp(1, 16),
          midiBank: (part.bank + 1).clamp(1, 16384),
          midiProgram: (part.gmProgram + 1).clamp(1, 128),
          divisions: theory.ppq,
          clefs: clefs,
          transposeDiatonic: part.transposition.semitones != 0
              ? part.transposition.diatonicSteps
              : null,
          transposeChromatic: part.transposition.semitones != 0
              ? part.transposition.semitones
              : null,
          measures: finalizedMeasures,
        ),
      );
    }

    return specs;
  }

  // ---------------------------------------------------------------------------
  // Shared Partitioning, Ties & Finalization
  // ---------------------------------------------------------------------------

  void _assignTempoDirections({
    required List<_MutableMeasureFrame> frames,
    required double baseBpm,
    required theory.TempoMap? tempoMap,
    required int targetDivisions,
  }) {
    if (frames.isEmpty) return;
    if (tempoMap == null || tempoMap.events.isEmpty) {
      frames[0].tempoDirections.add(XmlTempoDirection(tick: 0, bpm: baseBpm));
      return;
    }

    final ppqScale = theory.ppq ~/ targetDivisions;
    int cumulativePpqTicks = 0;
    final measureStarts = <int>[];
    final measureEnds = <int>[];
    for (final frame in frames) {
      measureStarts.add(cumulativePpqTicks);
      cumulativePpqTicks += frame.totalTicks * (ppqScale > 0 ? ppqScale : 1);
      measureEnds.add(cumulativePpqTicks);
    }

    for (final ev in tempoMap.events) {
      int targetIdx = frames.length - 1;
      for (int i = 0; i < frames.length; i++) {
        if (ev.tick < measureEnds[i]) {
          targetIdx = i;
          break;
        }
      }
      final localTick = math.max(
        0,
        (ev.tick - measureStarts[targetIdx]) ~/ (ppqScale > 0 ? ppqScale : 1),
      );
      frames[targetIdx].tempoDirections.add(
        XmlTempoDirection(tick: localTick, bpm: ev.quarterBpm),
      );
    }

    if (frames[0].tempoDirections.isEmpty) {
      frames[0].tempoDirections.add(XmlTempoDirection(tick: 0, bpm: baseBpm));
    }
  }

  void _partitionAndPlaceNote({
    required List<_MutableMeasureFrame> frames,
    required int startMeasureIdx,
    required int startTick,
    required int totalDurationTicks,
    required int divisions,
    required bool isRest,
    required bool isUnpitched,
    required String step,
    required int alter,
    required int octave,
    required int voice,
    required int staff,
    required bool origTieStart,
    required bool origTieStop,
    String? dynamicMarking,
    List<String> articulations = const [],
    bool slurStart = false,
    String? lyric,
  }) {
    int curMeasureIdx = startMeasureIdx;
    int curStart = startTick;
    int remaining = totalDurationTicks;

    final pendingSegments =
        <({int measureIdx, int startTick, XmlRhythmicFigure fig})>[];

    while (remaining > 0) {
      while (curMeasureIdx >= frames.length) {
        final last = frames.last;
        frames.add(
          _MutableMeasureFrame(
            measureNumber: frames.length + 1,
            beats: last.beats,
            beatType: last.beatType,
            additiveGroups: last.additiveGroups,
            keyFifths: last.keyFifths,
            totalTicks: last.totalTicks,
          ),
        );
      }

      final frame = frames[curMeasureIdx];
      final available = frame.totalTicks - curStart;
      if (available <= 0) {
        curMeasureIdx++;
        curStart = 0;
        continue;
      }

      final sliceTicks = math.min(remaining, available);
      final decomposed = MusicXml40NotationEngine.decomposeDuration(
        ticks: sliceTicks,
        divisions: divisions,
      );

      int segOffset = curStart;
      for (final fig in decomposed) {
        pendingSegments.add((
          measureIdx: curMeasureIdx,
          startTick: segOffset,
          fig: fig,
        ));
        segOffset += fig.ticks;
      }

      remaining -= sliceTicks;
      curMeasureIdx++;
      curStart = 0;
    }

    for (int i = 0; i < pendingSegments.length; i++) {
      final seg = pendingSegments[i];
      final isFirst = i == 0;
      final isLast = i == pendingSegments.length - 1;

      final bool segTieStop = !isRest && (isFirst ? origTieStop : true);
      final bool segTieStart = !isRest && (isLast ? origTieStart : true);

      frames[seg.measureIdx].notes.add(
        XmlNoteEvent(
          startTick: seg.startTick,
          durationTicks: seg.fig.ticks,
          isRest: isRest,
          isUnpitched: isUnpitched,
          step: step,
          alter: alter,
          octave: octave,
          voice: voice,
          staff: staff,
          type: seg.fig.type,
          dots: seg.fig.dots,
          actualNotes: seg.fig.actualNotes,
          normalNotes: seg.fig.normalNotes,
          tieStart: segTieStart,
          tieStop: segTieStop,
          dynamicMarking: isFirst ? dynamicMarking : null,
          articulations: isFirst ? articulations : const [],
          slurStart: isFirst ? slurStart : false,
          lyric: isFirst ? lyric : null,
        ),
      );
    }
  }

  List<XmlMeasureSpec> _finalizeMeasureFrames({
    required List<_MutableMeasureFrame> frames,
    required int divisions,
  }) {
    final result = <XmlMeasureSpec>[];
    for (final frame in frames) {
      if (frame.notes.isEmpty) {
        final restFigs = MusicXml40NotationEngine.decomposeDuration(
          ticks: frame.totalTicks,
          divisions: divisions,
        );
        int restCursor = 0;
        for (final fig in restFigs) {
          frame.notes.add(
            XmlNoteEvent(
              startTick: restCursor,
              durationTicks: fig.ticks,
              isRest: true,
              step: 'C',
              alter: 0,
              octave: 4,
              voice: 1,
              staff: 1,
              type: fig.type,
              dots: fig.dots,
            ),
          );
          restCursor += fig.ticks;
        }
      }

      MusicXml40NotationEngine.assignMeasureAccidentals(
        measureNotes: frame.notes,
        keyFifths: frame.keyFifths,
      );

      result.add(
        XmlMeasureSpec(
          measureNumber: frame.measureNumber,
          beats: frame.beats,
          beatType: frame.beatType,
          additiveGroups: frame.additiveGroups,
          keyFifths: frame.keyFifths,
          totalTicks: frame.totalTicks,
          tempoDirections: frame.tempoDirections,
          harmonies: frame.harmonies,
          notes: frame.notes,
        ),
      );
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Strict XSD 4.0 XML Serializer
  // ---------------------------------------------------------------------------
}

class _MutableMeasureFrame {
  final int measureNumber;
  final int beats;
  final int beatType;
  final List<int>? additiveGroups;
  final int keyFifths;
  final int totalTicks;
  final List<XmlTempoDirection> tempoDirections = [];
  final List<XmlHarmony> harmonies;
  final List<XmlNoteEvent> notes = [];
  int sourceScale = 1;

  int maxEndTickForStream(int staff, int voice) {
    int maxEnd = 0;
    for (final n in notes) {
      if (n.staff == staff && n.voice == voice && !n.isGrace) {
        final end = n.startTick + n.durationTicks;
        if (end > maxEnd) maxEnd = end;
      }
    }
    return maxEnd;
  }

  _MutableMeasureFrame({
    required this.measureNumber,
    required this.beats,
    required this.beatType,
    this.additiveGroups,
    required this.keyFifths,
    required this.totalTicks,
    List<XmlHarmony>? harmonies,
  }) : harmonies = List<XmlHarmony>.from(harmonies ?? const []);
}

bool _isRestNote(HierarchicalNote note) {
  return note.isRest ||
      note.noteName == '--' ||
      note.noteName.toLowerCase() == 'rest' ||
      note.noteName.isEmpty;
}
