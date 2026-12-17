import 'dart:convert';
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/parsed_score_result_entity.dart';

import 'abc_score_parser_helpers.dart';

/// Especificacion interna de armadura y modo resuelta desde una cabecera `K:` o `[K:...]`.
/// Resultado interno del parseo de un compas en resolucion `PPQ = 960`.
typedef _ParsedBarResult = ({
  List<HierarchicalNote> notes,
  bool requiresPpq960,
});

/// Decodificador especializado para partituras en notacion de texto plano ABC (.abc).
/// Soporta cabeceras estandar (X, T, C, M, L, Q, K), modos eclesiasticos,
/// persistencia de alteraciones por `(step, octave)` dentro del compas hasta `|`,
/// grupos irregulares (`(p`, `(p:q`, `(p:q:r`) sobre `PPQ = 960`, acordes y compases arbitrarios.
class AbcScoreParser implements IScoreParserService {
  const AbcScoreParser();

  @override
  bool canParse(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.abc')) {
      return true;
    }
    // Deteccion por cabeceras tipicas en las primeras lineas
    if (bytes.isNotEmpty) {
      final text = utf8.decode(bytes.take(500).toList(), allowMalformed: true);
      return text.contains(RegExp(r'(^|\n)X:\s*\d+', multiLine: true)) ||
          (text.contains(RegExp(r'(^|\n)K:\s*[A-Ga-g]', multiLine: true)) &&
              text.contains(RegExp(r'(^|\n)T:', multiLine: true)));
    }
    return false;
  }

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final content = utf8.decode(bytes, allowMalformed: true);
    final lines = const LineSplitter().convert(content);

    String title = 'Partitura ABC';
    String composer = 'Desconocido';
    int bpm = 120;
    TimeSignature timeSignature = TimeSignature.commonTime44;
    double unitLengthTicks960 = theory.ppq
        .toDouble(); // 960 ticks = 1 negra (L: 1/4)
    final melodyLines = <String>[];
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
        final parsedMeter = AbcScoreParserHelpers.parseAbcMeter(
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
          unitLengthTicks960 = AbcScoreParserHelpers.parseUnitLengthTicks960(
            lenStr,
            fallback: unitLengthTicks960,
          );
        } else {
          melodyLines.add('[L:$lenStr]');
        }
      } else if (line.startsWith('Q:')) {
        final tempoStr = line.substring(2).trim();
        if (tempoStr.contains('=')) {
          final afterEqual = tempoStr.split('=').last.trim();
          final match = RegExp(r'\d+').firstMatch(afterEqual);
          if (match != null) {
            bpm = (int.tryParse(match.group(0)!) ?? 120).clamp(20, 300);
          }
        } else {
          final match = RegExp(r'\d+').firstMatch(tempoStr);
          if (match != null) {
            bpm = (int.tryParse(match.group(0)!) ?? 120).clamp(20, 300);
          }
        }
      } else if (line.startsWith('K:')) {
        final rawKey = line.substring(2).trim();
        if (!seenKeyHeader) {
          keySignature = rawKey;
          seenKeyHeader = true;
        } else {
          melodyLines.add('[K:$rawKey]');
        }
      } else if (!RegExp(r'^[A-Za-z]:').hasMatch(line)) {
        melodyLines.add(line);
      }
    }

    final rawMusic = melodyLines.join(' ');
    final initialKeySpec = AbcScoreParserHelpers.parseAbcKeySpec(keySignature);
    final parsedMeasures = _parseMelodyToMeasures(
      rawMusic,
      unitLengthTicks960,
      timeSignature,
      initialKeySpec: initialKeySpec,
    );

    if (parsedMeasures.measures.isEmpty) {
      throw FormatException(
        'El archivo "$fileName" no contiene notación ABC válida.',
      );
    }

    int totalNotes = 0;
    for (final m in parsedMeasures.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: parsedMeasures.measures,
      schemaVersion: parsedMeasures.usesPpq960
          ? HierarchicalScore.currentSchemaVersion
          : HierarchicalScore.legacySchemaVersion,
      ticksPerQuarter: parsedMeasures.usesPpq960
          ? theory.ppq
          : theory.legacyTicksPerQuarter,
      keyMap: parsedMeasures.keyMap,
    );

    final track = AudioTrack(
      id: 'abc_track_1',
      title: title,
      instrumentIcon: 'music_note',
      volume: 1.0,
    );

    final pkg = SongPackage(
      id: 'abc_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      composer: composer,
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: bpm,
      tracks: [track],
      score: score,
    );

    return ParsedScoreResult(
      package: pkg,
      format: 'ABC',
      totalMeasures: score.measures.length,
      totalNotes: totalNotes,
      warnings: const [],
    );
  }

  ({List<MeasureEntity> measures, bool usesPpq960, theory.KeyMap keyMap})
  _parseMelodyToMeasures(
    String rawMusic,
    double unitLengthTicks960,
    TimeSignature timeSignature, {
    required AbcKeySpec initialKeySpec,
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

    final rawMeasures960 = <MeasureEntity>[];
    final keyChanges = <theory.KeyChange>[
      theory.KeyChange(
        tick: 0,
        fifths: initialKeySpec.fifths,
        mode: initialKeySpec.mode,
      ),
    ];

    int measureIndex = 0;
    int absTick960 = 0;
    bool usesPpq960 = false;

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
          currentTimeSignature = AbcScoreParserHelpers.parseAbcMeter(
            fieldValue,
            fallback: currentTimeSignature,
          );
        } else if (fieldKey == 'L') {
          currentUnitLengthTicks960 =
              AbcScoreParserHelpers.parseUnitLengthTicks960(
                fieldValue,
                fallback: currentUnitLengthTicks960,
              );
        } else if (fieldKey == 'K') {
          final nextKey = AbcScoreParserHelpers.parseAbcKeySpec(fieldValue);
          if (nextKey.fifths != currentKeySpec.fifths ||
              nextKey.mode != currentKeySpec.mode) {
            keyChanges.add(
              theory.KeyChange(
                tick: absTick960,
                fifths: nextKey.fifths,
                mode: nextKey.mode,
              ),
            );
          }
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
        activeTiedNoteNames: activeTiedNoteNames,
      );
      if (barResult.notes.isNotEmpty) {
        if (barResult.requiresPpq960) {
          usesPpq960 = true;
        }
        rawMeasures960.add(
          MeasureEntity(
            index: measureIndex++,
            timeSignature: currentTimeSignature,
            notes: barResult.notes,
            keySignatureFifths: currentKeySpec.fifths,
            ticksPerQuarter: theory.ppq,
          ),
        );
        absTick960 += maxTicks960;
      }
    }

    final keyMap = theory.KeyMap.fromChanges(
      keyChanges,
      defaultFifths: initialKeySpec.fifths,
      defaultMode: initialKeySpec.mode,
    );

    if (usesPpq960) {
      return (measures: rawMeasures960, usesPpq960: true, keyMap: keyMap);
    }

    // Proyeccion exacta a rejilla legacy 1/16 (4 ticks por negra) cuando no hay tuplas
    final legacyMeasures = rawMeasures960
        .map(
          (m) => m.copyWith(
            ticksPerQuarter: theory.legacyTicksPerQuarter,
            notes: m.notes
                .map(
                  (n) => n.copyWith(
                    startTick: n.startTick ~/ theory.legacyTickToPpq960Factor,
                    durationTicks:
                        (n.durationTicks ~/ theory.legacyTickToPpq960Factor)
                            .clamp(1, 1 << 20),
                  ),
                )
                .toList(),
          ),
        )
        .toList();

    return (measures: legacyMeasures, usesPpq960: false, keyMap: keyMap);
  }

  _ParsedBarResult _parseNotesInBar(
    String barText,
    double unitLengthTicks960,
    int maxTicks960, {
    required TimeSignature timeSignature,
    Map<String, String> keyAccidentals = const {},
    Set<String>? activeTiedNoteNames,
  }) {
    final tiedNoteNames = activeTiedNoteNames ?? <String>{};
    final notes = <HierarchicalNote>[];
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
      final tupletMatch = tupletRegex.matchAsPrefix(barText, pos);
      if (tupletMatch != null) {
        final p = int.tryParse(tupletMatch.group(1)!) ?? 0;
        final qRaw = tupletMatch.group(2);
        final rRaw = tupletMatch.group(3);
        if (p >= 2) {
          final q = (qRaw != null && qRaw.isNotEmpty)
              ? (int.tryParse(qRaw) ?? 0)
              : AbcScoreParserHelpers.defaultTupletNormalNotes(
                  p,
                  timeSignature,
                );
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
        final trailingMultiplier =
            AbcScoreParserHelpers.parseDurationMultiplier(trailingMod);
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
        final nextTiedNoteNames = <String>{};

        for (final inner in innerMatches) {
          final explicitAccidental = inner.group(1) ?? '';
          final noteChar = inner.group(2)!;
          final octaveMod = inner.group(3) ?? '';
          final innerDurationMod = inner.group(4) ?? '';
          final innerTieMarker = inner.group(5) ?? '';

          final durationDouble960 =
              unitLengthTicks960 *
              AbcScoreParserHelpers.parseDurationMultiplier(innerDurationMod) *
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
            final step = noteChar.toUpperCase();
            final octave = AbcScoreParserHelpers.resolveAbcOctave(
              noteChar,
              octaveMod,
            );
            final accidental = AbcScoreParserHelpers.resolveBarAccidental(
              step: step,
              octave: octave,
              explicitAccidental: explicitAccidental,
              barAccidentals: barAccidentals,
              keyAccidentals: keyAccidentals,
            );
            final solfege = AbcScoreParserHelpers.formatSolfege(
              step,
              accidental,
              octave,
            );
            final isTied = chordHasTrailingTie || innerTieMarker == '-';
            final tieStop = tiedNoteNames.contains(solfege);
            if (isTied) {
              nextTiedNoteNames.add(solfege);
            }
            notes.add(
              HierarchicalNote.note(
                startTick: chordStartTick960,
                durationTicks: noteDurationTicks960,
                noteName: solfege,
                isTied: isTied,
                tieStop: tieStop,
              ),
            );
          }
        }

        tiedNoteNames
          ..clear()
          ..addAll(nextTiedNoteNames);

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
            AbcScoreParserHelpers.parseDurationMultiplier(durationMod) *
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
          final step = noteChar.toUpperCase();
          final octave = AbcScoreParserHelpers.resolveAbcOctave(
            noteChar,
            octaveMod,
          );
          final accidental = AbcScoreParserHelpers.resolveBarAccidental(
            step: step,
            octave: octave,
            explicitAccidental: explicitAccidental,
            barAccidentals: barAccidentals,
            keyAccidentals: keyAccidentals,
          );
          final solfege = AbcScoreParserHelpers.formatSolfege(
            step,
            accidental,
            octave,
          );
          final isTied = tieMarker == '-';
          final tieStop = tiedNoteNames.contains(solfege);
          tiedNoteNames.clear();
          if (isTied) {
            tiedNoteNames.add(solfege);
          }
          notes.add(
            HierarchicalNote.note(
              startTick: intCursor960,
              durationTicks: durationTicks960,
              noteName: solfege,
              isTied: isTied,
              tieStop: tieStop,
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
      return const (notes: <HierarchicalNote>[], requiresPpq960: false);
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

    return (notes: notes, requiresPpq960: requiresPpq960);
  }
}
