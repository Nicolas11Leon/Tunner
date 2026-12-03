import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'canonical_pitch_notation_codec.dart';
import 'musicxml_4_0_notation_engine.dart';

/// Serializador canonico en Pure Dart de partituras a estandar W3C MusicXML 4.0.
/// Produce documentos XML estrictamente validos frente a `musicxml_4_0.xsd`:
/// - Orden canonico XSD 4.0 en `<score-partwise>`, `<part-list>`, `<score-part>`,
///   `<part>`, `<measure>`, `<attributes>`, `<direction>`, `<harmony>` y `<note>`.
/// - Ligaduras bidireccionales (`tie start`/`stop` y `<tied>` en `<notations>`),
///   particion metrica en cruces de compas y duraciones compuestas/irregulares.
/// - Maquina de estados de alteraciones por compas y `(staff, step, octave)`
///   con emision explicita de becuadros (`<accidental>natural</accidental>`).
/// - Soporte completo multiparte para [theory.FullSongScore] (`<clef>`,
///   `<score-instrument>`, `<midi-instrument>`, `<harmony>`, dinamicas y tuplas).
class CanonicalMusicXmlExporter {
  const CanonicalMusicXmlExporter();

  /// Exporta un [SongPackage] a una cadena formateada en MusicXML 4.0 valido contra XSD.
  String exportToMusicXml(SongPackage package) {
    final firstTrack = package.tracks.isNotEmpty ? package.tracks.first : null;
    return exportScore(
      score: package.score,
      title: package.title,
      composer: package.composer,
      instrumentName: firstTrack?.title,
    );
  }

  /// Exporta un [HierarchicalScore] a formato MusicXML 4.0 valido contra XSD.
  String exportScore({
    required HierarchicalScore score,
    String title = 'Composicion Tunner',
    String composer = 'Tunner Music Studio',
    String? instrumentName,
  }) {
    final partSpec = _lowerHierarchicalScore(
      score: score,
      title: title,
      instrumentName: instrumentName ?? title,
    );
    return _serializeDocument(
      title: title,
      composer: composer,
      parts: [partSpec],
    );
  }

  /// Exporta un [theory.FullSongScore] completo con todas sus partes, claves,
  /// instrumentos MIDI, dinamicas y pista armonica `<harmony>` a MusicXML 4.0.
  String exportFullSongScore(
    theory.FullSongScore score, {
    Map<String, List<theory.TheoryMeasure>>? partMeasures,
    Map<String, theory.ChordTrack>? partChordTracks,
  }) {
    final partSpecs = _lowerFullSongScore(
      score: score,
      partMeasures: partMeasures,
      partChordTracks: partChordTracks,
    );
    return _serializeDocument(
      title: score.metadata.title,
      composer: score.metadata.composer,
      lyricist: score.metadata.lyricist,
      copyright: score.metadata.copyright,
      parts: partSpecs,
    );
  }

  // ---------------------------------------------------------------------------
  // Lowering: HierarchicalScore -> XmlPartSpec
  // ---------------------------------------------------------------------------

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
            !isRest && tieKey != null && (pendingTies.remove(tieKey) ?? false);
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

  String _serializeDocument({
    required String title,
    required String composer,
    String lyricist = '',
    String copyright = '',
    required List<XmlPartSpec> parts,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
      '<!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" "http://www.musicxml.org/dtds/partwise.dtd">',
    );
    buffer.writeln('<score-partwise version="4.0">');

    // 1. <work>
    buffer.writeln('  <work>');
    buffer.writeln('    <work-title>${_escapeXml(title)}</work-title>');
    buffer.writeln('  </work>');

    // 2. <identification> (creator* -> rights* -> encoding?)
    buffer.writeln('  <identification>');
    buffer.writeln(
      '    <creator type="composer">${_escapeXml(composer)}</creator>',
    );
    if (lyricist.isNotEmpty) {
      buffer.writeln(
        '    <creator type="lyricist">${_escapeXml(lyricist)}</creator>',
      );
    }
    if (copyright.isNotEmpty) {
      buffer.writeln('    <rights>${_escapeXml(copyright)}</rights>');
    }
    buffer.writeln('    <encoding>');
    buffer.writeln(
      '      <software>Tunner Open Source Music Engine</software>',
    );
    buffer.writeln('    </encoding>');
    buffer.writeln('  </identification>');

    // 3. <part-list>
    buffer.writeln('  <part-list>');
    for (final part in parts) {
      buffer.writeln('    <score-part id="${_escapeXml(part.id)}">');
      buffer.writeln(
        '      <part-name>${_escapeXml(part.partName)}</part-name>',
      );
      buffer.writeln(
        '      <score-instrument id="${_escapeXml(part.instrumentId)}">',
      );
      buffer.writeln(
        '        <instrument-name>${_escapeXml(part.instrumentName)}</instrument-name>',
      );
      buffer.writeln('      </score-instrument>');
      if (part.midiChannel != null ||
          part.midiBank != null ||
          part.midiProgram != null) {
        buffer.writeln(
          '      <midi-instrument id="${_escapeXml(part.instrumentId)}">',
        );
        if (part.midiChannel != null) {
          buffer.writeln(
            '        <midi-channel>${part.midiChannel}</midi-channel>',
          );
        }
        if (part.midiBank != null) {
          buffer.writeln('        <midi-bank>${part.midiBank}</midi-bank>');
        }
        if (part.midiProgram != null) {
          buffer.writeln(
            '        <midi-program>${part.midiProgram}</midi-program>',
          );
        }
        buffer.writeln('      </midi-instrument>');
      }
      buffer.writeln('    </score-part>');
    }
    buffer.writeln('  </part-list>');

    // 4. <part>+
    for (final part in parts) {
      _serializePart(buffer, part);
    }

    buffer.writeln('</score-partwise>');
    return buffer.toString();
  }

  void _serializePart(StringBuffer buffer, XmlPartSpec part) {
    buffer.writeln('  <part id="${_escapeXml(part.id)}">');

    int? prevBeats;
    int? prevBeatType;
    String? prevBeatsText;
    int? prevKeyFifths;

    for (int mIdx = 0; mIdx < part.measures.length; mIdx++) {
      final measure = part.measures[mIdx];
      buffer.writeln('    <measure number="${measure.measureNumber}">');

      final isFirst = mIdx == 0;
      final timeChanged =
          prevBeats != measure.beats ||
          prevBeatType != measure.beatType ||
          prevBeatsText != measure.beatsText;
      final keyChanged = prevKeyFifths != measure.keyFifths;

      if (isFirst || timeChanged || keyChanged) {
        _serializeAttributes(
          buffer: buffer,
          part: part,
          measure: measure,
          isFirst: isFirst,
          emitKey: isFirst || keyChanged,
          emitTime: isFirst || timeChanged,
        );
      }
      prevBeats = measure.beats;
      prevBeatType = measure.beatType;
      prevBeatsText = measure.beatsText;
      prevKeyFifths = measure.keyFifths;

      // Emision de <direction> de tempo inicial/cambio al inicio del compas
      for (final tempoDir in measure.tempoDirections) {
        _serializeTempoDirection(buffer, tempoDir.bpm);
      }

      // Emision de <harmony> por compas
      for (final harmony in measure.harmonies) {
        _serializeHarmony(buffer, harmony);
      }

      // Agrupar notas por flujo independiente (staff, voice)
      final streams = <(int, int), List<XmlNoteEvent>>{};
      for (final note in measure.notes) {
        streams.putIfAbsent((note.staff, note.voice), () => []).add(note);
      }

      final sortedKeys = streams.keys.toList()
        ..sort((a, b) {
          final staffCmp = a.$1.compareTo(b.$1);
          if (staffCmp != 0) return staffCmp;
          return a.$2.compareTo(b.$2);
        });

      final includeStaff =
          part.clefs.length > 1 || measure.notes.any((n) => n.staff != 1);

      int cursorTick = 0;
      for (int sIdx = 0; sIdx < sortedKeys.length; sIdx++) {
        final key = sortedKeys[sIdx];
        final streamNotes = List<XmlNoteEvent>.from(streams[key]!)
          ..sort((a, b) {
            final tickCmp = a.startTick.compareTo(b.startTick);
            if (tickCmp != 0) return tickCmp;
            final graceCmp = (a.isGrace ? 0 : 1).compareTo(b.isGrace ? 0 : 1);
            if (graceCmp != 0) return graceCmp;
            return (a.isRest ? 1 : 0).compareTo(b.isRest ? 1 : 0);
          });

        MusicXml40NotationEngine.assignTupletBrackets(streamNotes);

        if (sIdx > 0 && cursorTick > 0) {
          buffer.writeln('      <backup>');
          buffer.writeln('        <duration>$cursorTick</duration>');
          buffer.writeln('      </backup>');
          cursorTick = 0;
        }

        int? activeChordStartTick;
        String? lastEmittedDynamic;

        for (final note in streamNotes) {
          final isChord =
              !note.isRest &&
              !note.isGrace &&
              activeChordStartTick == note.startTick;

          if (!isChord && note.startTick > cursorTick) {
            final gap = note.startTick - cursorTick;
            if (gap > 0) {
              buffer.writeln('      <forward>');
              buffer.writeln('        <duration>$gap</duration>');
              buffer.writeln('      </forward>');
              cursorTick = note.startTick;
            }
          }

          if (note.dynamicMarking != null &&
              note.dynamicMarking!.isNotEmpty &&
              note.dynamicMarking != lastEmittedDynamic) {
            _serializeDynamicsDirection(buffer, note.dynamicMarking!);
            lastEmittedDynamic = note.dynamicMarking;
          }

          if (note.isRest && activeChordStartTick == note.startTick) {
            continue;
          }

          _serializeNoteXml(
            buffer: buffer,
            note: note,
            isChord: isChord,
            includeStaffElement: includeStaff || note.staff != 1,
          );

          if (!note.isGrace) {
            if (note.isRest) {
              cursorTick = note.startTick + note.durationTicks;
              activeChordStartTick = null;
            } else if (!isChord) {
              activeChordStartTick = note.startTick;
              cursorTick = note.startTick + note.durationTicks;
            }
          }
        }
      }

      buffer.writeln('    </measure>');
    }

    buffer.writeln('  </part>');
  }

  void _serializeAttributes({
    required StringBuffer buffer,
    required XmlPartSpec part,
    required XmlMeasureSpec measure,
    required bool isFirst,
    required bool emitKey,
    required bool emitTime,
  }) {
    // Orden estricto XSD 4.0:
    // editorial? -> divisions? -> key* -> time* -> staves? -> instruments? -> clef* -> transpose*
    buffer.writeln('      <attributes>');
    if (isFirst) {
      buffer.writeln('        <divisions>${part.divisions}</divisions>');
    }
    if (emitKey) {
      buffer.writeln('        <key>');
      buffer.writeln('          <fifths>${measure.keyFifths}</fifths>');
      if (measure.keyMode != null) {
        buffer.writeln('          <mode>${measure.keyMode}</mode>');
      }
      buffer.writeln('        </key>');
    }
    if (emitTime) {
      buffer.writeln('        <time>');
      buffer.writeln('          <beats>${measure.beatsText}</beats>');
      buffer.writeln('          <beat-type>${measure.beatType}</beat-type>');
      buffer.writeln('        </time>');
    }
    if (isFirst) {
      if (part.clefs.length > 1) {
        buffer.writeln('        <staves>${part.clefs.length}</staves>');
      }
      for (int cIdx = 0; cIdx < part.clefs.length; cIdx++) {
        final clef = part.clefs[cIdx];
        final numberAttr = part.clefs.length > 1 ? ' number="${cIdx + 1}"' : '';
        buffer.writeln('        <clef$numberAttr>');
        buffer.writeln('          <sign>${clef.sign}</sign>');
        if (clef.line != null) {
          buffer.writeln('          <line>${clef.line}</line>');
        }
        buffer.writeln('        </clef>');
      }
      if (part.transposeChromatic != null) {
        buffer.writeln('        <transpose>');
        if (part.transposeDiatonic != null) {
          buffer.writeln(
            '          <diatonic>${part.transposeDiatonic}</diatonic>',
          );
        }
        buffer.writeln(
          '          <chromatic>${part.transposeChromatic}</chromatic>',
        );
        buffer.writeln('        </transpose>');
      }
    }
    buffer.writeln('      </attributes>');
  }

  void _serializeTempoDirection(StringBuffer buffer, double bpm) {
    final cleanBpm = bpm == bpm.roundToDouble()
        ? bpm.round().toString()
        : bpm.toStringAsFixed(2);
    buffer.writeln('      <direction placement="above">');
    buffer.writeln('        <direction-type>');
    buffer.writeln('          <metronome>');
    buffer.writeln('            <beat-unit>quarter</beat-unit>');
    buffer.writeln('            <per-minute>$cleanBpm</per-minute>');
    buffer.writeln('          </metronome>');
    buffer.writeln('        </direction-type>');
    buffer.writeln('        <sound tempo="$cleanBpm"/>');
    buffer.writeln('      </direction>');
  }

  void _serializeDynamicsDirection(StringBuffer buffer, String dynamicMarking) {
    final normalized = dynamicMarking.trim().toLowerCase();
    buffer.writeln('      <direction placement="below">');
    buffer.writeln('        <direction-type>');
    buffer.writeln('          <dynamics>');
    if (MusicXml40NotationEngine.validMusicXmlDynamics.contains(normalized)) {
      buffer.writeln('            <$normalized/>');
    } else {
      buffer.writeln(
        '            <other-dynamics>${_escapeXml(dynamicMarking)}</other-dynamics>',
      );
    }
    buffer.writeln('          </dynamics>');
    buffer.writeln('        </direction-type>');
    buffer.writeln('      </direction>');
  }

  void _serializeHarmony(StringBuffer buffer, XmlHarmony harmony) {
    // Orden estricto XSD 4.0: root -> kind -> inversion? -> bass? -> degree* -> offset? -> staff?
    buffer.writeln('      <harmony>');
    buffer.writeln('        <root>');
    buffer.writeln('          <root-step>${harmony.rootStep}</root-step>');
    if (harmony.rootAlter != 0) {
      buffer.writeln('          <root-alter>${harmony.rootAlter}</root-alter>');
    }
    buffer.writeln('        </root>');
    final textAttr = harmony.kindText != null && harmony.kindText!.isNotEmpty
        ? ' text="${_escapeXml(harmony.kindText!)}"'
        : '';
    buffer.writeln('        <kind$textAttr>${harmony.kindValue}</kind>');
    if (harmony.bassStep != null) {
      buffer.writeln('        <bass>');
      buffer.writeln('          <bass-step>${harmony.bassStep}</bass-step>');
      if (harmony.bassAlter != 0) {
        buffer.writeln(
          '          <bass-alter>${harmony.bassAlter}</bass-alter>',
        );
      }
      buffer.writeln('        </bass>');
    }
    buffer.writeln('      </harmony>');
  }

  void _serializeNoteXml({
    required StringBuffer buffer,
    required XmlNoteEvent note,
    required bool isChord,
    required bool includeStaffElement,
  }) {
    // Orden estricto XSD 4.0 de hijos en <note>:
    // grace? -> chord? -> (pitch | unpitched | rest) -> duration (non-grace) ->
    // tie* -> instrument* -> editorial-voice (voice?) -> type? -> dot* ->
    // accidental? -> time-modification? -> stem? -> notehead? -> staff? ->
    // beam* -> notations* -> lyric*
    buffer.writeln('      <note>');

    if (note.isGrace) {
      buffer.writeln('        <grace/>');
    }
    if (isChord) {
      buffer.writeln('        <chord/>');
    }

    if (note.isRest) {
      buffer.writeln('        <rest/>');
    } else if (note.isUnpitched) {
      buffer.writeln('        <unpitched>');
      buffer.writeln('          <display-step>${note.step}</display-step>');
      buffer.writeln(
        '          <display-octave>${note.octave}</display-octave>',
      );
      buffer.writeln('        </unpitched>');
    } else {
      buffer.writeln('        <pitch>');
      buffer.writeln('          <step>${note.step}</step>');
      if (note.alter != 0) {
        buffer.writeln('          <alter>${note.alter}</alter>');
      }
      buffer.writeln('          <octave>${note.octave}</octave>');
      buffer.writeln('        </pitch>');
    }

    if (!note.isGrace) {
      buffer.writeln('        <duration>${note.durationTicks}</duration>');
    }

    if (!note.isRest) {
      if (note.tieStop) {
        buffer.writeln('        <tie type="stop"/>');
      }
      if (note.tieStart) {
        buffer.writeln('        <tie type="start"/>');
      }
    }

    buffer.writeln('        <voice>${note.voice}</voice>');
    buffer.writeln('        <type>${note.type}</type>');

    for (int d = 0; d < note.dots; d++) {
      buffer.writeln('        <dot/>');
    }

    if (note.isPitched && note.accidental != null) {
      buffer.writeln('        <accidental>${note.accidental}</accidental>');
    }

    if (note.actualNotes != null && note.normalNotes != null) {
      buffer.writeln('        <time-modification>');
      buffer.writeln(
        '          <actual-notes>${note.actualNotes}</actual-notes>',
      );
      buffer.writeln(
        '          <normal-notes>${note.normalNotes}</normal-notes>',
      );
      buffer.writeln('        </time-modification>');
    }

    if (includeStaffElement) {
      buffer.writeln('        <staff>${note.staff}</staff>');
    }

    final validArticulations = note.articulations
        .map((a) => a.trim().toLowerCase())
        .where(MusicXml40NotationEngine.validMusicXmlArticulations.contains)
        .toList();

    final hasTied = !note.isRest && (note.tieStop || note.tieStart);
    final hasTuplet = note.tupletStart || note.tupletStop;
    final hasSlur = !note.isRest && (note.slurStart || note.slurStop);
    final hasNotations =
        hasTied || hasSlur || hasTuplet || validArticulations.isNotEmpty;

    if (hasNotations) {
      buffer.writeln('        <notations>');
      if (hasTied) {
        if (note.tieStop) {
          buffer.writeln('          <tied type="stop"/>');
        }
        if (note.tieStart) {
          buffer.writeln('          <tied type="start"/>');
        }
      }
      if (hasSlur) {
        if (note.slurStart) {
          buffer.writeln('          <slur type="start"/>');
        }
        if (note.slurStop) {
          buffer.writeln('          <slur type="stop"/>');
        }
      }
      if (note.tupletStart) {
        buffer.writeln('          <tuplet type="start"/>');
      }
      if (note.tupletStop) {
        buffer.writeln('          <tuplet type="stop"/>');
      }
      if (validArticulations.isNotEmpty) {
        buffer.writeln('          <articulations>');
        for (final art in validArticulations) {
          buffer.writeln('            <$art/>');
        }
        buffer.writeln('          </articulations>');
      }
      buffer.writeln('        </notations>');
    }

    if (note.lyric != null && note.lyric!.isNotEmpty) {
      buffer.writeln('        <lyric number="1">');
      buffer.writeln('          <syllabic>single</syllabic>');
      buffer.writeln('          <text>${_escapeXml(note.lyric!)}</text>');
      buffer.writeln('        </lyric>');
    }

    buffer.writeln('      </note>');
  }

  static bool _isRestNote(HierarchicalNote note) {
    return note.isRest ||
        note.noteName == '--' ||
        note.noteName.toLowerCase() == 'rest' ||
        note.noteName.isEmpty;
  }

  static String _escapeXml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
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
