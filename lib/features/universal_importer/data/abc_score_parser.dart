import 'dart:convert';
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/abc_transposition_helper.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/parsed_score_result_entity.dart';
import 'abc_score_parser_header_codec.dart';
import 'abc_score_parser_note_helper.dart';
import 'abc_voice_and_key_helper.dart';

/// Resultado interno del parseo de un compas en resolucion `PPQ = 960`.
typedef _ParsedBarResult = ({
  List<HierarchicalNote> notes,
  bool requiresPpq960,
  List<({int localTick960, AbcTempoSpec tempo})> tempoChanges,
});

/// Decodificador especializado para partituras en notacion de texto plano ABC (.abc).
/// Soporta cabeceras estandar (X, T, C, M, L, Q, K), modos eclesiasticos,
/// persistencia de alteraciones por `(step, octave)` dentro del compas hasta `|`,
/// grupos irregulares (`(p`, `(p:q`, `(p:q:r`) sobre `PPQ = 960`, acordes y compases arbitrarios.
class AbcScoreParser implements IScoreParserService {
  const AbcScoreParser();

  @override
  bool canParse(String fileName, Uint8List bytes) =>
      AbcHeaderCodec.canParseAbc(fileName, bytes);

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final content = utf8.decode(bytes, allowMalformed: true);
    final lines = const LineSplitter().convert(content);

    String title = 'Partitura ABC';
    String composer = 'Desconocido';
    AbcTempoSpec initialTempoSpec = (
      bpm: 120.0,
      beatUnit: theory.MusicalDuration.quarter,
    );
    TimeSignature timeSignature = TimeSignature.commonTime44;
    double unitLengthTicks960 = theory.ppq
        .toDouble(); // 960 ticks = 1 negra (L: 1/4)
    final melodyLines = <String>[];
    final headerVoiceDecls = <AbcRawVoiceDecl>[];
    String keySignature = 'C';
    bool seenKeyHeader = false;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('%')) {
        continue; // Comentarios o lineas vacias
      }

      if (line.startsWith('T:')) {
        title = line.substring(2).trim();
      } else if (line.startsWith('C:')) {
        composer = line.substring(2).trim();
      } else if (line.startsWith('M:')) {
        final parsedMeter = AbcVoiceAndKeyHelper.parseAbcMeter(
          line.substring(2).trim(),
          fallback: timeSignature,
        );
        if (!seenKeyHeader) {
          timeSignature = parsedMeter;
        } else {
          melodyLines.add(
            '[M:${parsedMeter.numerator}/${parsedMeter.denominator}]',
          );
        }
      } else if (line.startsWith('L:')) {
        final lenStr = line.substring(2).trim();
        if (!seenKeyHeader) {
          unitLengthTicks960 = AbcVoiceAndKeyHelper.parseUnitLengthTicks960(
            lenStr,
            fallback: unitLengthTicks960,
          );
        } else {
          melodyLines.add('[L:$lenStr]');
        }
      } else if (line.startsWith('Q:')) {
        final tempoStr = line.substring(2).trim();
        if (!seenKeyHeader) {
          final parsed = AbcHeaderCodec.parseAbcTempoSpec(tempoStr);
          if (parsed != null) initialTempoSpec = parsed;
        } else {
          melodyLines.add('[Q:$tempoStr]');
        }
      } else if (line.startsWith('K:')) {
        final rawKey = line.substring(2).trim();
        if (!seenKeyHeader) {
          keySignature = rawKey;
          seenKeyHeader = true;
        } else {
          melodyLines.add('[K:$rawKey]');
        }
      } else if (line.startsWith('V:')) {
        final rawVoice = line.substring(2).trim();
        if (!seenKeyHeader) {
          headerVoiceDecls.add(
            AbcVoiceAndKeyHelper.parseVoiceDescriptor(rawVoice),
          );
        } else {
          melodyLines.add('[V:$rawVoice]');
        }
      } else if (!RegExp(r'^[A-Za-z]:').hasMatch(line)) {
        melodyLines.add(line);
      }
    }

    final rawMusic = melodyLines.join(' ');
    final initialKeySpec = AbcVoiceAndKeyHelper.parseAbcKeySpec(keySignature);
    final parsedMeasures = _parseScoreStreams(
      rawMusic,
      unitLengthTicks960,
      timeSignature,
      initialKeySpec: initialKeySpec,
      initialTempoSpec: initialTempoSpec,
      headerVoiceDecls: headerVoiceDecls,
    );

    if (parsedMeasures.measures.isEmpty) {
      throw FormatException(
        'El archivo "$fileName" no contiene notación ABC válida.',
      );
    }

    final totalNotes = parsedMeasures.measures.fold<int>(
      0,
      (sum, m) => sum + m.notes.where((n) => !n.isRest).length,
    );

    final bpm = parsedMeasures.tempoMap
        .quarterBpmAtTick(0)
        .round()
        .clamp(20, 300);

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: parsedMeasures.measures,
      staffCount: parsedMeasures.staffCount,
      schemaVersion: parsedMeasures.usesPpq960
          ? HierarchicalScore.currentSchemaVersion
          : HierarchicalScore.legacySchemaVersion,
      ticksPerQuarter: parsedMeasures.usesPpq960
          ? theory.ppq
          : theory.legacyTicksPerQuarter,
      keyMap: parsedMeasures.keyMap,
      tempoMap: parsedMeasures.tempoMap,
    );

    return ParsedScoreResult(
      package: SongPackage(
        id: 'abc_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        composer: composer,
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.intermediate,
        defaultBpm: bpm,
        tracks: [
          AudioTrack(
            id: 'abc_track_1',
            title: title,
            instrumentIcon: 'music_note',
            volume: 1.0,
          ),
        ],
        score: score,
        instrumentParts: parsedMeasures.primaryTranspose == 0
            ? const <InstrumentPartEntity>[]
            : [
                InstrumentPartEntity(
                  partId: 'abc_part_1',
                  instrumentId: 'abc_instrument_1',
                  instrumentName: title,
                  clef: InstrumentClef.treble,
                  transpositionSemitones: parsedMeasures.primaryTranspose,
                  role: EnsembleVoiceRole.sopranoLead,
                  score: score,
                ),
              ],
      ),
      format: 'ABC',
      totalMeasures: score.measures.length,
      totalNotes: totalNotes,
      warnings: const [],
    );
  }

  ({
    List<MeasureEntity> measures,
    bool usesPpq960,
    int staffCount,
    theory.KeyMap keyMap,
    int primaryTranspose,
    theory.TempoMap tempoMap,
  })
  _parseScoreStreams(
    String rawMusic,
    double unitLengthTicks960,
    TimeSignature timeSignature, {
    required AbcKeySpec initialKeySpec,
    required AbcTempoSpec initialTempoSpec,
    required List<AbcRawVoiceDecl> headerVoiceDecls,
  }) {
    final split = AbcVoiceAndKeyHelper.splitMusicByVoice(
      rawMusic,
      headerDeclarations: headerVoiceDecls,
    );

    final List<MeasureEntity> measures960;
    final bool usesPpq960;
    final int staffCount;
    final theory.KeyMap keyMap;
    int primaryTranspose = initialKeySpec.transposeSemitones ?? 0;
    final tempoEvents = <theory.TempoEvent>[
      theory.TempoEvent(
        tick: 0,
        bpm: initialTempoSpec.bpm,
        beatUnit: initialTempoSpec.beatUnit,
      ),
    ];

    if (split == null) {
      final single = _parseVoiceStreamToMeasures960(
        rawMusic,
        unitLengthTicks960,
        timeSignature,
        initialKeySpec: initialKeySpec,
        initialTransposeSemitones: primaryTranspose,
      );
      measures960 = single.measures960;
      usesPpq960 = single.usesPpq960;
      staffCount = 1;
      primaryTranspose = single.effectiveTranspose;
      final defaultConcertFifths =
          AbcTranspositionHelper.concertFifthsFromWritten(
            initialKeySpec.fifths,
            primaryTranspose,
          );
      keyMap = theory.KeyMap.fromChanges(
        single.keyChanges,
        defaultFifths: defaultConcertFifths,
        defaultMode: initialKeySpec.mode,
      );
      tempoEvents.addAll(single.tempoEvents);
    } else {
      final resolvedVoices = AbcVoiceAndKeyHelper.resolveVoices(
        orderedVoiceIds: split.orderedVoiceIds,
        declarations: split.declarations,
      );
      final voiceOutputs = <AbcVoiceParseOutput>[];
      int? firstNonZeroTranspose;
      for (final voiceId in split.orderedVoiceIds) {
        final voiceSpec = resolvedVoices[voiceId]!;
        final voiceTranspose =
            voiceSpec.transposeSemitones ??
            initialKeySpec.transposeSemitones ??
            0;
        final voiceMusic = split.musicByVoiceId[voiceId] ?? '';
        final parsedVoice = _parseVoiceStreamToMeasures960(
          voiceMusic,
          unitLengthTicks960,
          timeSignature,
          initialKeySpec: initialKeySpec,
          initialTransposeSemitones: voiceTranspose,
        );
        if (parsedVoice.measures960.isEmpty) continue;
        if (parsedVoice.effectiveTranspose != 0) {
          firstNonZeroTranspose ??= parsedVoice.effectiveTranspose;
        }
        tempoEvents.addAll(parsedVoice.tempoEvents);
        voiceOutputs.add((
          spec: voiceSpec,
          measures960: parsedVoice.measures960,
          usesPpq960: parsedVoice.usesPpq960,
          keyChanges: parsedVoice.keyChanges,
        ));
      }
      if (firstNonZeroTranspose != null) {
        primaryTranspose = firstNonZeroTranspose;
      }
      final merged = AbcVoiceAndKeyHelper.mergeVoiceMeasures(
        voiceOutputs,
        initialKeySpec: initialKeySpec,
      );
      measures960 = merged.measures960;
      usesPpq960 = merged.usesPpq960;
      staffCount = merged.staffCount;
      keyMap = merged.keyMap;
    }

    final tempoMap = theory.TempoMap.fromEvents(
      tempoEvents,
      defaultBpm:
          initialTempoSpec.bpm * (initialTempoSpec.beatUnit.ticks / theory.ppq),
    );

    if (usesPpq960) {
      return (
        measures: measures960,
        usesPpq960: true,
        staffCount: staffCount,
        keyMap: keyMap,
        primaryTranspose: primaryTranspose,
        tempoMap: tempoMap,
      );
    }

    return (
      measures: AbcHeaderCodec.projectMeasures960ToLegacy(measures960),
      usesPpq960: false,
      staffCount: staffCount,
      keyMap: keyMap,
      primaryTranspose: primaryTranspose,
      tempoMap: tempoMap,
    );
  }

  ({
    List<MeasureEntity> measures960,
    bool usesPpq960,
    List<theory.KeyChange> keyChanges,
    int effectiveTranspose,
    List<theory.TempoEvent> tempoEvents,
  })
  _parseVoiceStreamToMeasures960(
    String rawMusic,
    double unitLengthTicks960,
    TimeSignature timeSignature, {
    required AbcKeySpec initialKeySpec,
    int initialTransposeSemitones = 0,
  }) {
    // Eliminar simbolos de acordes ("Am7") y decoraciones (!fermata!) antes de tokenizar notas
    final sanitizedMusic = rawMusic
        .replaceAll(RegExp(r'"[^"]*"'), ' ')
        .replaceAll(RegExp(r'![^!]*!'), ' ');
    // Normalizar delimitadores compuestos (|], [|, :|, |:, ||) por barra simple |
    final cleanMusic = sanitizedMusic.replaceAll(
      RegExp(r'\[\||\|\]|:\||\|:|\|\|'),
      '|',
    );
    final rawBarTokens = cleanMusic.split('|');

    var currentTranspose = initialTransposeSemitones;
    var currentConcertFifths = AbcTranspositionHelper.concertFifthsFromWritten(
      initialKeySpec.fifths,
      currentTranspose,
    );

    final rawMeasures960 = <MeasureEntity>[];
    final keyChanges = <theory.KeyChange>[
      theory.KeyChange(
        tick: 0,
        fifths: currentConcertFifths,
        mode: initialKeySpec.mode,
      ),
    ];

    int measureIndex = 0;
    int absTick960 = 0;
    bool usesPpq960 = false;
    final tempoEvents = <theory.TempoEvent>[];

    var currentTimeSignature = timeSignature;
    var currentUnitLengthTicks960 = unitLengthTicks960;
    var currentKeySpec = initialKeySpec;
    final activeTiedNoteNames = <String>{};

    final inlineFieldRegex = RegExp(r'\[([MLK]):([^\]]*)\]');

    for (final rawBar in rawBarTokens) {
      var barContent = rawBar.trim();
      if (barContent.isEmpty) continue;

      // Procesar campos inline [M:...], [L:...], [K:...] antes de parsear las notas del compas
      for (final fieldMatch in inlineFieldRegex.allMatches(barContent)) {
        final fieldKey = fieldMatch.group(1)!;
        final fieldValue = fieldMatch.group(2)!.trim();
        if (fieldKey == 'M') {
          currentTimeSignature = AbcVoiceAndKeyHelper.parseAbcMeter(
            fieldValue,
            fallback: currentTimeSignature,
          );
        } else if (fieldKey == 'L') {
          currentUnitLengthTicks960 =
              AbcVoiceAndKeyHelper.parseUnitLengthTicks960(
                fieldValue,
                fallback: currentUnitLengthTicks960,
              );
        } else if (fieldKey == 'K') {
          final nextKey = AbcVoiceAndKeyHelper.parseAbcKeySpec(fieldValue);
          if (nextKey.transposeSemitones != null) {
            currentTranspose = nextKey.transposeSemitones!;
          }
          final nextConcertFifths =
              AbcTranspositionHelper.concertFifthsFromWritten(
                nextKey.fifths,
                currentTranspose,
              );
          if (nextConcertFifths != currentConcertFifths ||
              nextKey.mode != currentKeySpec.mode) {
            keyChanges.add(
              theory.KeyChange(
                tick: absTick960,
                fifths: nextConcertFifths,
                mode: nextKey.mode,
              ),
            );
          }
          currentConcertFifths = nextConcertFifths;
          currentKeySpec = nextKey;
        }
      }

      barContent = barContent
          .replaceAll(inlineFieldRegex, ' ')
          .replaceAll(RegExp(r'\[\d+(?:[-,]\d+)*'), ' ')
          .trim();
      if (barContent.isEmpty) continue;

      final maxTicks960 = currentTimeSignature.totalTicks960 > 0
          ? currentTimeSignature.totalTicks960
          : 4 * theory.ppq;
      if (maxTicks960 % theory.legacyTickToPpq960Factor != 0) {
        usesPpq960 = true;
      }

      final barResult = _parseNotesInBar(
        barContent,
        currentUnitLengthTicks960,
        maxTicks960,
        timeSignature: currentTimeSignature,
        keyAccidentals: currentKeySpec.accidentals,
        transposeSemitones: currentTranspose,
        concertFifths: currentConcertFifths,
        activeTiedNoteNames: activeTiedNoteNames,
      );
      if (barResult.notes.isNotEmpty) {
        if (barResult.requiresPpq960) {
          usesPpq960 = true;
        }
        for (final tc in barResult.tempoChanges) {
          tempoEvents.add(
            theory.TempoEvent(
              tick: absTick960 + tc.localTick960,
              bpm: tc.tempo.bpm,
              beatUnit: tc.tempo.beatUnit,
            ),
          );
        }
        rawMeasures960.add(
          MeasureEntity(
            index: measureIndex++,
            timeSignature: currentTimeSignature,
            notes: barResult.notes,
            keySignatureFifths: currentConcertFifths,
            ticksPerQuarter: theory.ppq,
          ),
        );
        absTick960 += maxTicks960;
      }
    }

    return (
      measures960: rawMeasures960,
      usesPpq960: usesPpq960,
      keyChanges: keyChanges,
      effectiveTranspose: currentTranspose,
      tempoEvents: tempoEvents,
    );
  }

  _ParsedBarResult _parseNotesInBar(
    String barText,
    double unitLengthTicks960,
    int maxTicks960, {
    required TimeSignature timeSignature,
    Map<String, String> keyAccidentals = const {},
    int transposeSemitones = 0,
    int concertFifths = 0,
    Set<String>? activeTiedNoteNames,
  }) {
    final tiedNoteNames = activeTiedNoteNames ?? <String>{};
    final notes = <HierarchicalNote>[];
    final tempoChanges = <({int localTick960, AbcTempoSpec tempo})>[];
    final inlineTempoRegex = RegExp(r'\[Q:([^\]]*)\]');
    final safeMaxTicks960 = maxTicks960 > 0 ? maxTicks960 : 4 * theory.ppq;
    final maxSingleNoteTicks960 = safeMaxTicks960 > 4 * theory.ppq
        ? safeMaxTicks960
        : 4 * theory.ppq;

    // Estado de alteraciones por compas indexado por (step, octave). Se reinicia en cada barra |.
    final barAccidentals = <(String step, int octave), String>{};

    final tupletRegex = RegExp(r'\((\d+)(?::(\d*)(?::(\d*))?)?');
    final chordRegex = RegExp(r"\[([^\]:\[]+)\](\d*(?:/+\d*)?)(-?)");
    final singleNoteRegex = RegExp(
      r"(\^{1,2}|_{1,2}|={0,1})([A-Ga-gzx])([,']*)(\d*(?:/+\d*)?)(-?)",
    );
    final validChordInteriorRegex = RegExp(
      r"^(?:\s*(?:\^{1,2}|_{1,2}|={0,1})[A-Ga-gzx][,']*(?:\d*(?:/+\d*)?)-?)+\s*$",
    );

    int pos = 0;
    double exactCursor960 = 0.0;
    int intCursor960 = 0;
    bool requiresPpq960 = false;

    int remainingTupletItems = 0;
    int tupletActualP = 1;
    int tupletNormalQ = 1;

    while (pos < barText.length) {
      final tempoMatch = inlineTempoRegex.matchAsPrefix(barText, pos);
      if (tempoMatch != null) {
        final parsedTempo = AbcHeaderCodec.parseAbcTempoSpec(
          tempoMatch.group(1)!,
        );
        if (parsedTempo != null) {
          tempoChanges.add((localTick960: intCursor960, tempo: parsedTempo));
        }
        pos = tempoMatch.end;
        continue;
      }

      final tupletMatch = tupletRegex.matchAsPrefix(barText, pos);
      if (tupletMatch != null) {
        final p = int.tryParse(tupletMatch.group(1)!) ?? 0;
        final qRaw = tupletMatch.group(2);
        final rRaw = tupletMatch.group(3);
        if (p >= 2) {
          final q = (qRaw != null && qRaw.isNotEmpty)
              ? (int.tryParse(qRaw) ?? 0)
              : AbcVoiceAndKeyHelper.defaultTupletNormalNotes(p, timeSignature);
          final r = (rRaw != null && rRaw.isNotEmpty)
              ? (int.tryParse(rRaw) ?? 0)
              : p;
          if (q > 0 && r > 0) {
            tupletActualP = p;
            tupletNormalQ = q;
            remainingTupletItems = r;
            if (p != q) {
              requiresPpq960 = true;
            }
          }
        }
        pos = tupletMatch.end;
        continue;
      }

      final chordMatch = chordRegex.matchAsPrefix(barText, pos);
      if (chordMatch != null) {
        final chordInterior = chordMatch.group(1)!;
        if (!validChordInteriorRegex.hasMatch(chordInterior)) {
          pos = chordMatch.end;
          continue;
        }
        final trailingMod = chordMatch.group(2) ?? '';
        final chordHasTrailingTie = (chordMatch.group(3) ?? '') == '-';
        final trailingMultiplier = AbcVoiceAndKeyHelper.parseDurationMultiplier(
          trailingMod,
        );
        final innerMatches = singleNoteRegex.allMatches(chordInterior).toList();
        if (innerMatches.isEmpty) {
          pos = chordMatch.end;
          continue;
        }

        final tupletFactor = remainingTupletItems > 0
            ? (tupletNormalQ / tupletActualP)
            : 1.0;
        if (remainingTupletItems > 0) {
          remainingTupletItems--;
        }

        int? chordAdvanceTicks960;
        final chordStartTick960 = intCursor960;

        for (final inner in innerMatches) {
          final explicitAccidental = inner.group(1) ?? '';
          final noteChar = inner.group(2)!;
          final octaveMod = inner.group(3) ?? '';
          final innerDurationMod = inner.group(4) ?? '';
          final innerTieMarker = inner.group(5) ?? '';

          final durationDouble960 =
              unitLengthTicks960 *
              AbcVoiceAndKeyHelper.parseDurationMultiplier(innerDurationMod) *
              trailingMultiplier *
              tupletFactor;

          if (chordAdvanceTicks960 == null) {
            exactCursor960 += durationDouble960;
            final nextIntCursor960 = exactCursor960.round();
            chordAdvanceTicks960 = (nextIntCursor960 - intCursor960).clamp(
              1,
              maxSingleNoteTicks960,
            );
          }

          final noteDurationTicks960 = durationDouble960.round().clamp(
            1,
            maxSingleNoteTicks960,
          );
          if (chordStartTick960 % theory.legacyTickToPpq960Factor != 0 ||
              noteDurationTicks960 % theory.legacyTickToPpq960Factor != 0) {
            requiresPpq960 = true;
          }

          final isRest = (noteChar == 'z' || noteChar == 'x');
          if (!isRest) {
            notes.add(
              AbcScoreParserNoteHelper.buildTransposedNote(
                noteChar: noteChar,
                octaveMod: octaveMod,
                explicitAccidental: explicitAccidental,
                barAccidentals: barAccidentals,
                keyAccidentals: keyAccidentals,
                transposeSemitones: transposeSemitones,
                concertFifths: concertFifths,
                startTick: chordStartTick960,
                durationTicks: noteDurationTicks960,
                isTied: chordHasTrailingTie || innerTieMarker == '-',
                tiedNoteNames: tiedNoteNames,
              ),
            );
          } else {
            tiedNoteNames.clear();
          }
        }

        if (chordAdvanceTicks960 != null) {
          if (!notes.any((n) => n.startTick == chordStartTick960)) {
            notes.add(
              HierarchicalNote.rest(
                startTick: chordStartTick960,
                durationTicks: chordAdvanceTicks960,
              ),
            );
          }
          intCursor960 += chordAdvanceTicks960;
        }
        pos = chordMatch.end;
        continue;
      }

      final noteMatch = singleNoteRegex.matchAsPrefix(barText, pos);
      if (noteMatch != null) {
        final explicitAccidental = noteMatch.group(1) ?? '';
        final noteChar = noteMatch.group(2)!;
        final octaveMod = noteMatch.group(3) ?? '';
        final durationMod = noteMatch.group(4) ?? '';
        final tieMarker = noteMatch.group(5) ?? '';

        final tupletFactor = remainingTupletItems > 0
            ? (tupletNormalQ / tupletActualP)
            : 1.0;
        if (remainingTupletItems > 0) {
          remainingTupletItems--;
        }

        final durationDouble960 =
            unitLengthTicks960 *
            AbcVoiceAndKeyHelper.parseDurationMultiplier(durationMod) *
            tupletFactor;
        exactCursor960 += durationDouble960;
        final nextIntCursor960 = exactCursor960.round();
        final durationTicks960 = (nextIntCursor960 - intCursor960).clamp(
          1,
          maxSingleNoteTicks960,
        );

        if (intCursor960 % theory.legacyTickToPpq960Factor != 0 ||
            durationTicks960 % theory.legacyTickToPpq960Factor != 0) {
          requiresPpq960 = true;
        }

        final isRest = (noteChar == 'z' || noteChar == 'x');
        if (isRest) {
          tiedNoteNames.clear();
          notes.add(
            HierarchicalNote.rest(
              startTick: intCursor960,
              durationTicks: durationTicks960,
            ),
          );
        } else {
          notes.add(
            AbcScoreParserNoteHelper.buildTransposedNote(
              noteChar: noteChar,
              octaveMod: octaveMod,
              explicitAccidental: explicitAccidental,
              barAccidentals: barAccidentals,
              keyAccidentals: keyAccidentals,
              transposeSemitones: transposeSemitones,
              concertFifths: concertFifths,
              startTick: intCursor960,
              durationTicks: durationTicks960,
              isTied: tieMarker == '-',
              tiedNoteNames: tiedNoteNames,
            ),
          );
        }

        intCursor960 += durationTicks960;
        pos = noteMatch.end;
        continue;
      }

      pos++;
    }

    if (notes.isEmpty) {
      return const (
        notes: <HierarchicalNote>[],
        requiresPpq960: false,
        tempoChanges: <({int localTick960, AbcTempoSpec tempo})>[],
      );
    }

    // Rellenar con silencio canonico si el compas no alcanza safeMaxTicks960
    if (intCursor960 < safeMaxTicks960) {
      final restDuration960 = safeMaxTicks960 - intCursor960;
      if (intCursor960 % theory.legacyTickToPpq960Factor != 0 ||
          restDuration960 % theory.legacyTickToPpq960Factor != 0) {
        requiresPpq960 = true;
      }
      notes.add(
        HierarchicalNote.rest(
          startTick: intCursor960,
          durationTicks: restDuration960,
        ),
      );
    }

    return (
      notes: notes,
      requiresPpq960: requiresPpq960,
      tempoChanges: tempoChanges,
    );
  }
}
