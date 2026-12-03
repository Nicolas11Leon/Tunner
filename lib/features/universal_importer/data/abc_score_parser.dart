import 'dart:convert';
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/parsed_score_result_entity.dart';

/// Especificacion interna de armadura y modo resuelta desde una cabecera `K:` o `[K:...]`.
typedef _AbcKeySpec = ({
  int fifths,
  theory.KeyMode mode,
  Map<String, String> accidentals,
});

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
        final parsedMeter = _parseAbcMeter(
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
          unitLengthTicks960 = _parseUnitLengthTicks960(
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
    final initialKeySpec = _parseAbcKeySpec(keySignature);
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
    required _AbcKeySpec initialKeySpec,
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

    final inlineFieldRegex = RegExp(r'\[([MLK]):([^\]]*)\]');

    for (final rawBar in rawBarTokens) {
      var barContent = rawBar.trim();
      if (barContent.isEmpty) continue;

      // Procesar campos inline [M:...], [L:...], [K:...] antes de parsear las notas del compas
      for (final fieldMatch in inlineFieldRegex.allMatches(barContent)) {
        final fieldKey = fieldMatch.group(1)!;
        final fieldValue = fieldMatch.group(2)!.trim();
        if (fieldKey == 'M') {
          currentTimeSignature = _parseAbcMeter(
            fieldValue,
            fallback: currentTimeSignature,
          );
        } else if (fieldKey == 'L') {
          currentUnitLengthTicks960 = _parseUnitLengthTicks960(
            fieldValue,
            fallback: currentUnitLengthTicks960,
          );
        } else if (fieldKey == 'K') {
          final nextKey = _parseAbcKeySpec(fieldValue);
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
  }) {
    final notes = <HierarchicalNote>[];
    final safeMaxTicks960 = maxTicks960 > 0 ? maxTicks960 : 4 * theory.ppq;
    final maxSingleNoteTicks960 = safeMaxTicks960 > 4 * theory.ppq
        ? safeMaxTicks960
        : 4 * theory.ppq;

    // Estado de alteraciones por compas indexado por (step, octave). Se reinicia en cada barra |.
    final barAccidentals = <(String step, int octave), String>{};

    final tupletRegex = RegExp(r'\((\d+)(?::(\d*)(?::(\d*))?)?');
    final chordRegex = RegExp(r"\[([^\]:\[]+)\](\d*(?:/+\d*)?)");
    final singleNoteRegex = RegExp(
      r"(\^{1,2}|_{1,2}|={0,1})([A-Ga-gzx])([,']*)(\d*(?:/+\d*)?)",
    );
    final validChordInteriorRegex = RegExp(
      r"^(?:\s*(?:\^{1,2}|_{1,2}|={0,1})[A-Ga-gzx][,']*(?:\d*(?:/+\d*)?))+\s*$",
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
              : _defaultTupletNormalNotes(p, timeSignature);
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
        final trailingMultiplier = _parseDurationMultiplier(trailingMod);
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

          final durationDouble960 =
              unitLengthTicks960 *
              _parseDurationMultiplier(innerDurationMod) *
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
            final octave = _resolveAbcOctave(noteChar, octaveMod);
            final accidental = _resolveBarAccidental(
              step: step,
              octave: octave,
              explicitAccidental: explicitAccidental,
              barAccidentals: barAccidentals,
              keyAccidentals: keyAccidentals,
            );
            final solfege = _formatSolfege(step, accidental, octave);
            notes.add(
              HierarchicalNote.note(
                startTick: chordStartTick960,
                durationTicks: noteDurationTicks960,
                noteName: solfege,
              ),
            );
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

        final tupletFactor = remainingTupletItems > 0
            ? (tupletNormalQ / tupletActualP)
            : 1.0;
        if (remainingTupletItems > 0) {
          remainingTupletItems--;
        }

        final durationDouble960 =
            unitLengthTicks960 *
            _parseDurationMultiplier(durationMod) *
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
          notes.add(
            HierarchicalNote.rest(
              startTick: intCursor960,
              durationTicks: durationTicks960,
            ),
          );
        } else {
          final step = noteChar.toUpperCase();
          final octave = _resolveAbcOctave(noteChar, octaveMod);
          final accidental = _resolveBarAccidental(
            step: step,
            octave: octave,
            explicitAccidental: explicitAccidental,
            barAccidentals: barAccidentals,
            keyAccidentals: keyAccidentals,
          );
          final solfege = _formatSolfege(step, accidental, octave);
          notes.add(
            HierarchicalNote.note(
              startTick: intCursor960,
              durationTicks: durationTicks960,
              noteName: solfege,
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

  /// Resuelve el valor por defecto de `q` cuando se omite en una tupla `(p` en ABC.
  /// En compas compuesto (`6/8`, `9/8`, `12/8`) los grupos impares usan base ternaria `3`/`6`.
  int _defaultTupletNormalNotes(int p, TimeSignature ts) {
    final isCompound =
        ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0;
    return switch (p) {
      2 => 3,
      3 => 2,
      4 => 3,
      5 => isCompound ? 3 : 4,
      6 => 4,
      7 => isCompound ? 6 : 4,
      8 => isCompound ? 6 : 4,
      9 => isCompound ? 6 : 8,
      _ => 2,
    };
  }

  String _resolveBarAccidental({
    required String step,
    required int octave,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
  }) {
    if (explicitAccidental.isNotEmpty) {
      barAccidentals[(step, octave)] = explicitAccidental;
      return explicitAccidental;
    }
    final barAcc = barAccidentals[(step, octave)];
    if (barAcc != null) {
      return barAcc;
    }
    return keyAccidentals[step] ?? '';
  }

  int _resolveAbcOctave(String noteChar, String octaveMod) {
    // Octava base: mayuscula = 4, minuscula = 5; soporta rango completo 0..8
    int octave = (noteChar == noteChar.toLowerCase()) ? 5 : 4;
    for (int i = 0; i < octaveMod.length; i++) {
      if (octaveMod[i] == ',') {
        octave--;
      } else if (octaveMod[i] == "'") {
        octave++;
      }
    }
    return octave.clamp(0, 8);
  }

  double _parseDurationMultiplier(String durationMod) {
    if (durationMod.isEmpty) return 1.0;
    if (RegExp(r'^/+$').hasMatch(durationMod)) {
      return 1.0 / (1 << durationMod.length);
    }
    if (durationMod.contains('/')) {
      final parts = durationMod.split('/');
      final num = parts[0].isEmpty ? 1.0 : (double.tryParse(parts[0]) ?? 1.0);
      final den = parts[1].isEmpty ? 2.0 : (double.tryParse(parts[1]) ?? 2.0);
      final safeDen = (den == 0.0) ? 1.0 : den;
      return num / safeDen;
    }
    return double.tryParse(durationMod) ?? 1.0;
  }

  TimeSignature _parseAbcMeter(
    String meterRaw, {
    TimeSignature fallback = TimeSignature.commonTime44,
  }) {
    final meter = meterRaw.trim();
    if (meter.isEmpty || meter.toLowerCase() == 'none') return fallback;
    if (meter == 'C') return TimeSignature.commonTime44;
    if (meter == 'C|') return const TimeSignature(2, 2);

    if (meter.contains('/')) {
      final parts = meter.split('/');
      if (parts.length == 2) {
        final rawNum = parts[0].trim().replaceAll('(', '').replaceAll(')', '');
        final int num;
        if (rawNum.contains('+')) {
          final sum = rawNum
              .split('+')
              .map((p) => int.tryParse(p.trim()) ?? 0)
              .fold<int>(0, (acc, v) => acc + v);
          num = sum > 0 ? sum : fallback.numerator;
        } else {
          final parsed = int.tryParse(rawNum) ?? 0;
          num = parsed > 0 ? parsed : fallback.numerator;
        }

        final denMatch = RegExp(r'\d+').firstMatch(parts[1].trim());
        final rawDen = denMatch != null
            ? (int.tryParse(denMatch.group(0)!) ?? 4)
            : 4;
        final den = (rawDen > 0 && (16 ~/ rawDen) > 0 && (16 % rawDen) == 0)
            ? rawDen
            : 4;

        if (num == 4 && den == 4) return TimeSignature.commonTime44;
        if (num == 3 && den == 4) return TimeSignature.waltzTime34;
        if (num == 2 && den == 4) return TimeSignature.marchTime24;
        if (num == 6 && den == 8) return TimeSignature.compoundTime68;
        if (num == 9 && den == 8) return TimeSignature.compoundTime98;
        if (num == 12 && den == 8) return TimeSignature.compoundTime128;
        if (num == 5 && den == 4) return TimeSignature.complexTime54;
        return TimeSignature(num, den);
      }
    }
    return fallback;
  }

  double _parseUnitLengthTicks960(String lenRaw, {double fallback = 960.0}) {
    final lenStr = lenRaw.trim();
    if (!lenStr.contains('/')) return fallback;
    final parts = lenStr.split('/');
    if (parts.length != 2) return fallback;
    final num = double.tryParse(parts[0].trim()) ?? 1.0;
    final den = double.tryParse(parts[1].trim()) ?? 4.0;
    if (num <= 0 || den <= 0) return fallback;
    // En PPQ 960, la redonda (1/1) equivale a 4 * 960 = 3840 ticks.
    return (4.0 * theory.ppq * (num / den)).clamp(15.0, 8.0 * theory.ppq);
  }

  String _formatSolfege(String stepUpper, String accidental, int octave) {
    const letterToSolfege = {
      'C': 'Do',
      'D': 'Re',
      'E': 'Mi',
      'F': 'Fa',
      'G': 'Sol',
      'A': 'La',
      'B': 'Si',
    };

    final baseSolfege = letterToSolfege[stepUpper] ?? 'Do';

    String accSymbol = '';
    if (accidental == '^') accSymbol = '#';
    if (accidental == '^^') accSymbol = '##';
    if (accidental == '_') accSymbol = 'b';
    if (accidental == '__') accSymbol = 'bb';

    return '$baseSolfege$accSymbol$octave';
  }

  /// Resuelve las 15 armaduras estandar (-7 a +7 alteraciones) y el [theory.KeyMode]
  /// segun el circulo de quintas, soportando tonalidades mayores, menores y modos eclesiasticos.
  _AbcKeySpec _parseAbcKeySpec(String keyRaw) {
    final trimmed = keyRaw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'none') {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final match = RegExp(
      r'^([A-Ga-g])([#b]?)\s*([A-Za-z]*)',
    ).firstMatch(trimmed);
    if (match == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final tonic =
        '${match.group(1)!.toUpperCase()}${match.group(2)!.toLowerCase()}';
    final modeRaw = (match.group(3) ?? '').toLowerCase();

    const majorFifths = <String, int>{
      'Cb': -7,
      'Gb': -6,
      'Db': -5,
      'Ab': -4,
      'Eb': -3,
      'Bb': -2,
      'F': -1,
      'C': 0,
      'G': 1,
      'D': 2,
      'A': 3,
      'E': 4,
      'B': 5,
      'F#': 6,
      'C#': 7,
      'G#': 8,
      'D#': 9,
      'A#': 10,
    };

    final baseFifths = majorFifths[tonic];
    if (baseFifths == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final theory.KeyMode mode;
    if (modeRaw == 'm' ||
        modeRaw.startsWith('min') ||
        modeRaw.startsWith('aeo')) {
      mode = theory.KeyMode.minor;
    } else if (modeRaw.startsWith('dor')) {
      mode = theory.KeyMode.dorian;
    } else if (modeRaw.startsWith('phr')) {
      mode = theory.KeyMode.phrygian;
    } else if (modeRaw.startsWith('lyd')) {
      mode = theory.KeyMode.lydian;
    } else if (modeRaw.startsWith('mix')) {
      mode = theory.KeyMode.mixolydian;
    } else if (modeRaw.startsWith('loc')) {
      mode = theory.KeyMode.locrian;
    } else {
      mode = theory.KeyMode.major;
    }

    final fifths = (baseFifths + mode.fifthsOffset).clamp(-7, 7);
    final accidentals = <String, String>{};

    const sharpOrder = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
    const flatOrder = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];

    if (fifths > 0) {
      for (int i = 0; i < fifths; i++) {
        accidentals[sharpOrder[i]] = '^';
      }
    } else if (fifths < 0) {
      for (int i = 0; i < -fifths; i++) {
        accidentals[flatOrder[i]] = '_';
      }
    }

    // Soportar alteraciones explicitas adicionales en la cabecera K: (ej. K:D =c)
    final tail = trimmed.substring(match.end);
    for (final token in tail.split(RegExp(r'\s+'))) {
      final accMatch = RegExp(
        r'^(\^{1,2}|_{1,2}|=)([A-Ga-g])$',
      ).firstMatch(token);
      if (accMatch != null) {
        final sym = accMatch.group(1)!;
        final step = accMatch.group(2)!.toUpperCase();
        if (sym == '=') {
          accidentals.remove(step);
        } else {
          accidentals[step] = sym;
        }
      }
    }

    return (fifths: fifths, mode: mode, accidentals: accidentals);
  }
}
