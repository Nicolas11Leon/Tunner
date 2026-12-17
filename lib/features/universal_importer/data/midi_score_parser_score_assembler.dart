part of 'midi_score_parser.dart';

mixin _MidiScoreScoreAssembler {
  List<_MeasureWindow960> _buildMeasureWindows({
    required List<_TimeSigChange> timeSigChanges,
    required theory.KeyMap keyMap,
    required int maxEndTick960,
  }) {
    final sortedTs = List<_TimeSigChange>.from(timeSigChanges)
      ..sort((a, b) => a.tick960.compareTo(b.tick960));

    final windows = <_MeasureWindow960>[];
    var cursor960 = 0;
    var tsCursor = 0;
    var activeTs = TimeSignature.commonTime44;

    while ((cursor960 < maxEndTick960 || windows.isEmpty) &&
        windows.length < _midiMaxMeasuresCap) {
      while (tsCursor < sortedTs.length &&
          sortedTs[tsCursor].tick960 <= cursor960) {
        activeTs = sortedTs[tsCursor].timeSignature;
        tsCursor++;
      }

      final dur960 = activeTs.totalTicks960 > 0
          ? activeTs.totalTicks960
          : theory.ppq * 4;
      final dur16 = activeTs.totalTicks > 0 ? activeTs.totalTicks : 16;
      final activeKey = keyMap.keyAtTick(cursor960);

      windows.add(
        _MeasureWindow960(
          index: windows.length,
          startTick960: cursor960,
          endTick960: cursor960 + dur960,
          durationTicks960: dur960,
          durationTicks16: dur16,
          timeSignature: activeTs,
          keySignatureFifths: activeKey.fifths,
        ),
      );

      cursor960 += dur960;
    }

    return windows;
  }

  Map<(int, int), ({int staff, int voice})> _assignMelodicStaffAndVoice({
    required Map<(int, int), _TrackChannelStream> groupedStreams,
  }) {
    final melodicKeys = groupedStreams.keys
        .where((k) => k.$2 != _midiPercussionChannel)
        .toList();
    if (melodicKeys.isEmpty) return const {};

    if (melodicKeys.length == 1) {
      return {melodicKeys.single: (staff: 1, voice: 1)};
    }

    if (melodicKeys.length == 2) {
      final firstMean = _meanMidiPitch(groupedStreams[melodicKeys[0]]!.notes);
      final secondMean = _meanMidiPitch(groupedStreams[melodicKeys[1]]!.notes);
      final hasBassRegisterSeparation =
          (firstMean >= 60.0 && secondMean < 58.0) ||
          (secondMean >= 60.0 && firstMean < 58.0);
      if (hasBassRegisterSeparation) {
        return {
          melodicKeys[0]: (staff: 1, voice: 1),
          melodicKeys[1]: (staff: 2, voice: 2),
        };
      }
      return {
        melodicKeys[0]: (staff: 1, voice: 1),
        melodicKeys[1]: (staff: 1, voice: 2),
      };
    }

    final map = <(int, int), ({int staff, int voice})>{};
    for (int i = 0; i < melodicKeys.length; i++) {
      map[melodicKeys[i]] = (staff: i + 1, voice: i + 1);
    }
    return map;
  }

  double _meanMidiPitch(List<_RawMidiNote> notes) {
    if (notes.isEmpty) return 60.0;
    final total = notes.fold<int>(0, (acc, n) => acc + n.pitch);
    return total / notes.length;
  }

  List<MidiImportedNote> _splitSpansAcrossMeasures({
    required List<({int start960, int end960, _RawMidiNote raw})> spans,
    required List<_MeasureWindow960> windows,
    required theory.KeyMap keyMap,
    required bool isPercussion,
    required Map<int, String> lyricsByTick960,
  }) {
    final result = <MidiImportedNote>[];
    if (windows.isEmpty) return result;

    for (final span in spans) {
      final lyric = lyricsByTick960[span.start960];
      theory.SpelledPitch? spelled;
      String? percussionName;

      if (isPercussion) {
        percussionName = theory.GmPercussionMap.getName(span.raw.pitch);
      } else {
        final activeKey = keyMap.keyAtTick(span.start960).toKey();
        spelled = _spellMidiSafely(activeKey, span.raw.pitch);
      }

      var isFirstSegment = true;
      for (final window in windows) {
        if (window.endTick960 <= span.start960) continue;
        if (window.startTick960 >= span.end960) break;

        final segStart = math.max(span.start960, window.startTick960);
        final segEnd = math.min(span.end960, window.endTick960);
        final segDur = segEnd - segStart;
        if (segDur <= 0) continue;

        final tieStart = segEnd < span.end960;
        final tieStop = segStart > span.start960;

        result.add(
          MidiImportedNote(
            measureIndex: window.index,
            startTick960: segStart - window.startTick960,
            durationTicks960: segDur,
            absStartTick960: segStart,
            midiPitch: span.raw.pitch,
            channel: span.raw.channel,
            trackIndex: span.raw.trackIndex,
            velocity: span.raw.velocity,
            isPercussion: isPercussion,
            spelledPitch: spelled,
            percussionInstrumentName: percussionName,
            duration: MidiQuantizer960.primaryDurationFromTicks960(segDur),
            tieStart: tieStart,
            tieStop: tieStop,
            lyric: isFirstSegment ? lyric : null,
          ),
        );
        isFirstSegment = false;
      }
    }

    return result;
  }

  theory.SpelledPitch _spellMidiSafely(theory.Key key, int rawMidi) {
    final safeMidi = rawMidi.clamp(
      theory.SpelledPitch.minMidi,
      theory.SpelledPitch.maxMidi,
    );
    try {
      return key.spellMidi(safeMidi);
    } on RangeError {
      return theory.SpelledPitch.fromMidi(
        safeMidi,
        preferFlats: key.fifths < 0,
      );
    }
  }

  String _resolvePartName({
    required String trackTitle,
    required String instrumentName,
    required int trackIndex,
    required int channel,
    required bool isPercussion,
    required bool hasMultipleChannelsOnTrack,
  }) {
    final base = trackTitle.isNotEmpty
        ? trackTitle
        : (instrumentName.isNotEmpty
              ? instrumentName
              : (isPercussion ? 'Percusion GM' : 'Pista ${trackIndex + 1}'));
    if (hasMultipleChannelsOnTrack && trackTitle.isNotEmpty) {
      return '$base (Ch ${channel + 1})';
    }
    return base;
  }

  theory.Part _buildTheoryPart({
    required String id,
    required String name,
    required int gmProgram,
    required int bank,
    required int channel,
    required bool isPercussion,
    required List<MidiImportedNote> notes,
  }) {
    if (isPercussion) {
      return theory.Part(
        id: id,
        instrumentId: name,
        gmProgram: gmProgram,
        bank: bank,
        channel: channel,
        staves: const [
          theory.StaveConfig(clef: theory.ClefType.percussion, lineCount: 5),
        ],
        transposition: theory.Interval.unison,
        range: theory.Range(
          minPitch: theory.SpelledPitch.fromMidi(35),
          maxPitch: theory.SpelledPitch.fromMidi(81),
        ),
        isPercussion: true,
      );
    }

    final pitched = notes
        .map((n) => n.spelledPitch)
        .whereType<theory.SpelledPitch>()
        .toList();
    theory.SpelledPitch minPitch;
    theory.SpelledPitch maxPitch;
    var sumMidi = 0;

    if (pitched.isEmpty) {
      minPitch = theory.SpelledPitch.fromMidi(60);
      maxPitch = theory.SpelledPitch.fromMidi(72);
      sumMidi = 66;
    } else {
      minPitch = pitched.first;
      maxPitch = pitched.first;
      for (final p in pitched) {
        sumMidi += p.midi;
        if (p.midi < minPitch.midi) minPitch = p;
        if (p.midi > maxPitch.midi) maxPitch = p;
      }
    }

    final meanMidi = pitched.isEmpty ? 60.0 : sumMidi / pitched.length;
    final clef = meanMidi < 58.0
        ? theory.ClefType.bass
        : theory.ClefType.treble;

    return theory.Part(
      id: id,
      instrumentId: name,
      gmProgram: gmProgram,
      bank: bank,
      channel: channel,
      staves: [theory.StaveConfig(clef: clef, lineCount: 5)],
      transposition: theory.Interval.unison,
      range: theory.Range(minPitch: minPitch, maxPitch: maxPitch),
      isPercussion: false,
    );
  }

  String _inferInstrumentIcon(int gmProgram, int trackIndex) {
    if (gmProgram >= 0 && gmProgram <= 7) return 'piano';
    if (gmProgram >= 32 && gmProgram <= 39) return 'graphic_eq';
    return trackIndex == 0 ? 'music_note' : 'equalizer';
  }

  List<MeasureEntity> _buildHierarchicalMeasures({
    required List<_MeasureWindow960> windows,
    required List<MidiImportedNote> notes,
    required int Function(MidiImportedNote) staffSelector,
    required int Function(MidiImportedNote) voiceSelector,
    required int ticksPerQuarter,
  }) {
    final positioned = [
      for (final n in notes)
        _PositionedPartNote(
          note: n,
          staff: staffSelector(n),
          voice: voiceSelector(n),
        ),
    ];
    return _buildHierarchicalMeasuresFromPositioned(
      windows: windows,
      notes: positioned,
      ticksPerQuarter: ticksPerQuarter,
    );
  }

  List<MeasureEntity> _buildHierarchicalMeasuresFromPositioned({
    required List<_MeasureWindow960> windows,
    required List<_PositionedPartNote> notes,
    required int ticksPerQuarter,
  }) {
    final byMeasure = <int, List<_PositionedPartNote>>{};
    for (final item in notes) {
      byMeasure.putIfAbsent(item.note.measureIndex, () => []).add(item);
    }

    final measures = <MeasureEntity>[];
    for (final window in windows) {
      final measureTargetTicks = ticksPerQuarter == theory.ppq
          ? window.durationTicks960
          : window.durationTicks16;
      final measureItems = byMeasure[window.index] ?? const [];

      if (measureItems.isEmpty) {
        measures.add(
          MeasureEntity(
            index: window.index,
            timeSignature: window.timeSignature,
            keySignatureFifths: window.keySignatureFifths,
            ticksPerQuarter: ticksPerQuarter,
            notes: [
              HierarchicalNote.rest(
                startTick: 0,
                durationTicks: measureTargetTicks,
              ),
            ],
          ),
        );
        continue;
      }

      // Agrupar notas del compas por flujo (staff, voice) para rellenar silencios sin colisiones.
      final byStream = <(int, int), List<_PositionedPartNote>>{};
      for (final item in measureItems) {
        byStream.putIfAbsent((item.staff, item.voice), () => []).add(item);
      }

      final streamKeys = byStream.keys.toList()
        ..sort((a, b) {
          final staffCmp = a.$1.compareTo(b.$1);
          if (staffCmp != 0) return staffCmp;
          return a.$2.compareTo(b.$2);
        });

      final measureNotes = <HierarchicalNote>[];
      for (final streamKey in streamKeys) {
        final staff = streamKey.$1;
        final voice = streamKey.$2;
        final streamItems = byStream[streamKey]!;

        // Agrupar notas simultaneas por tick de inicio proyectado en [ticksPerQuarter].
        final groupedByStart = <int, List<_PositionedPartNote>>{};
        for (final item in streamItems) {
          final startTick = _projectStartTick(
            item.note.startTick960,
            ticksPerQuarter,
            measureTargetTicks,
          );
          groupedByStart.putIfAbsent(startTick, () => []).add(item);
        }

        final sortedStarts = groupedByStart.keys.toList()..sort();
        var timelineCursor = 0;

        for (final groupStart in sortedStarts) {
          if (groupStart > timelineCursor) {
            measureNotes.add(
              HierarchicalNote.rest(
                startTick: timelineCursor,
                durationTicks: groupStart - timelineCursor,
                voice: voice,
                staff: staff,
              ),
            );
            timelineCursor = groupStart;
          }

          final chordItems = groupedByStart[groupStart]!
            ..sort((a, b) => a.note.midiPitch.compareTo(b.note.midiPitch));

          var maxGroupEnd = groupStart;
          for (final item in chordItems) {
            final durTicks = _projectDurationTicks(
              start960: item.note.startTick960,
              duration960: item.note.durationTicks960,
              projectedStart: groupStart,
              ticksPerQuarter: ticksPerQuarter,
              measureTargetTicks: measureTargetTicks,
            );
            if (item.note.isPercussion) {
              final percName =
                  item.note.percussionInstrumentName ??
                  theory.GmPercussionMap.getName(item.note.midiPitch);
              measureNotes.add(
                HierarchicalNote.percussion(
                  startTick: groupStart,
                  durationTicks: durTicks,
                  noteName: percName,
                  midiPitch: item.note.midiPitch,
                  isTied: item.note.tieStart,
                  tieStop: item.note.tieStop,
                  voice: voice,
                  staff: staff,
                  velocity: item.note.velocity.clamp(1, 127),
                ),
              );
            } else {
              final noteName =
                  item.note.spelledPitch?.solfege ??
                  theory.PitchConverter.midiToSolfege(item.note.midiPitch);

              measureNotes.add(
                HierarchicalNote.note(
                  startTick: groupStart,
                  durationTicks: durTicks,
                  noteName: noteName,
                  isTied: item.note.tieStart,
                  tieStop: item.note.tieStop,
                  voice: voice,
                  staff: staff,
                  velocity: item.note.velocity.clamp(1, 127),
                ),
              );
            }

            final noteEnd = groupStart + durTicks;
            if (noteEnd > maxGroupEnd) {
              maxGroupEnd = noteEnd;
            }
          }

          if (maxGroupEnd > timelineCursor) {
            timelineCursor = maxGroupEnd;
          }
        }

        if (timelineCursor < measureTargetTicks) {
          measureNotes.add(
            HierarchicalNote.rest(
              startTick: timelineCursor,
              durationTicks: measureTargetTicks - timelineCursor,
              voice: voice,
              staff: staff,
            ),
          );
        }
      }

      measures.add(
        MeasureEntity(
          index: window.index,
          timeSignature: window.timeSignature,
          keySignatureFifths: window.keySignatureFifths,
          ticksPerQuarter: ticksPerQuarter,
          notes: measureNotes,
        ),
      );
    }

    return measures;
  }

  int _projectStartTick(
    int startTick960,
    int targetTicksPerQuarter,
    int measureTargetTicks,
  ) {
    if (targetTicksPerQuarter == theory.ppq) {
      return startTick960.clamp(0, measureTargetTicks - 1);
    }
    final factor = theory.ppq / targetTicksPerQuarter;
    return (startTick960 / factor).round().clamp(0, measureTargetTicks - 1);
  }

  int _projectDurationTicks({
    required int start960,
    required int duration960,
    required int projectedStart,
    required int ticksPerQuarter,
    required int measureTargetTicks,
  }) {
    if (ticksPerQuarter == theory.ppq) {
      return duration960.clamp(1, measureTargetTicks - projectedStart);
    }
    final factor = theory.ppq / ticksPerQuarter;
    final projectedEnd = ((start960 + duration960) / factor).round().clamp(
      projectedStart + 1,
      measureTargetTicks,
    );
    return projectedEnd - projectedStart;
  }

  theory.FullSongScore _buildFullSongScore({
    required String title,
    required String composer,
    required double initialBpm,
    required List<theory.Part> parts,
    required List<MidiImportedPart> midiParts,
    required List<_MeasureWindow960> windows,
  }) {
    final theoryMeasures = <theory.TheoryMeasure>[];

    for (final window in windows) {
      final voices = <int, List<theory.ExpressiveNote>>{};
      for (int pIdx = 0; pIdx < midiParts.length; pIdx++) {
        final voiceId = pIdx + 1;
        final partNotes =
            midiParts[pIdx].notes
                .where((n) => n.measureIndex == window.index)
                .toList()
              ..sort((a, b) {
                final tCmp = a.startTick960.compareTo(b.startTick960);
                if (tCmp != 0) return tCmp;
                return a.midiPitch.compareTo(b.midiPitch);
              });

        final voiceNotes = <theory.ExpressiveNote>[];
        var cursor960 = 0;

        for (final note in partNotes) {
          if (note.startTick960 > cursor960) {
            final gap = note.startTick960 - cursor960;
            for (final restDur in MidiQuantizer960.decomposeDuration960(gap)) {
              voiceNotes.add(
                theory.ExpressiveNote(
                  pitch: null,
                  duration: restDur,
                  voice: voiceId,
                ),
              );
            }
            cursor960 = note.startTick960;
          }

          final chunks = MidiQuantizer960.decomposeDuration960(
            note.durationTicks960,
          );
          for (int c = 0; c < chunks.length; c++) {
            final isFirst = c == 0;
            final isLast = c == chunks.length - 1;
            voiceNotes.add(
              theory.ExpressiveNote(
                pitch: note.isPercussion ? null : note.spelledPitch,
                duration: chunks[c],
                voice: voiceId,
                tie: theory.NoteTie(
                  start: isLast ? note.tieStart : true,
                  stop: isFirst ? note.tieStop : true,
                ),
                velocity: note.velocity,
                lyric: isFirst ? note.lyric : null,
              ),
            );
          }

          final noteEnd = note.startTick960 + note.durationTicks960;
          if (noteEnd > cursor960) {
            cursor960 = noteEnd;
          }
        }

        if (cursor960 < window.durationTicks960) {
          final tail = window.durationTicks960 - cursor960;
          for (final restDur in MidiQuantizer960.decomposeDuration960(tail)) {
            voiceNotes.add(
              theory.ExpressiveNote(
                pitch: null,
                duration: restDur,
                voice: voiceId,
              ),
            );
          }
        }

        if (voiceNotes.isNotEmpty) {
          voices[voiceId] = voiceNotes;
        }
      }

      theoryMeasures.add(
        theory.TheoryMeasure(
          measureNumber: window.index + 1,
          timeSignature: window.timeSignature.toTheory(),
          voices: voices,
        ),
      );
    }

    return theory.FullSongScore(
      metadata: theory.SongMetadata(
        title: title,
        composer: composer,
        initialTempo: initialBpm,
      ),
      parts: List<theory.Part>.unmodifiable(parts),
      measures: List<theory.TheoryMeasure>.unmodifiable(theoryMeasures),
      form: const theory.SongForm(sections: []),
      chordTrack: theory.ChordTrack(entries: {}),
    );
  }
}
