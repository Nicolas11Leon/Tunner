import 'dart:math' as math;

import 'package:tunner/core/music_domain/score_tree.dart';

/// Parser puro de notación melódica textual (solfeo / internacional, acordes `[...]`,
/// y capas polifónicas `&`) hacia [MeasureEntity].
class MelodyNotationParser {
  const MelodyNotationParser._();

  /// Normaliza nombres de notas internacionales (C, D, E...) o solfeo (Do, Re, Mi...) a formato canónico.
  static String normalizeNoteName(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty ||
        clean == '_' ||
        clean.toLowerCase() == 'r' ||
        clean.toLowerCase() == 'sil') {
      return '';
    }

    final lower = clean.toLowerCase();

    const solfege = ['sol', 'do', 're', 'mi', 'fa', 'la', 'si'];
    for (final s in solfege) {
      if (lower.startsWith(s)) {
        final syllable = s[0].toUpperCase() + s.substring(1);
        final remainder = clean.substring(s.length);
        return '$syllable$remainder';
      }
    }

    const letterMap = {
      'c': 'Do',
      'd': 'Re',
      'e': 'Mi',
      'f': 'Fa',
      'g': 'Sol',
      'a': 'La',
      'b': 'Si',
    };

    final firstChar = lower[0];
    if (letterMap.containsKey(firstChar)) {
      String accidental = '';
      String octave = '4';
      String rest = clean.substring(1);

      if (rest.startsWith('#')) {
        accidental = '#';
        rest = rest.substring(1);
      } else if (rest.startsWith('b') || rest.startsWith('♭')) {
        accidental = 'b';
        rest = rest.substring(1);
      }

      if (rest.isNotEmpty && int.tryParse(rest[0]) != null) {
        octave = rest[0];
      }

      return '${letterMap[firstChar]}$accidental$octave';
    }

    if (clean.length >= 2) {
      return clean[0].toUpperCase() + clean.substring(1);
    }
    return clean;
  }

  /// Parsea una cadena de texto melódico libre y la estructura en compases matemáticamente válidos.
  static List<MeasureEntity> parseMelodyText(
    String input,
    TimeSignature timeSignature,
  ) {
    final measures = <MeasureEntity>[];
    final rawMeasureBlocks = input.split('|');

    for (final rawBlock in rawMeasureBlocks) {
      final block = rawBlock.trim();
      if (block.isEmpty) continue;

      if (block.contains('&')) {
        final layers = block.split('&');
        final combinedNotes = <HierarchicalNote>[];
        for (final layer in layers) {
          final layerMeasures = _parseSequentialTokens(
            layer.trim(),
            timeSignature,
          );
          if (layerMeasures.isNotEmpty) {
            combinedNotes.addAll(
              layerMeasures.first.notes.where((n) => !n.isRest),
            );
          }
        }
        measures.add(
          padUncoveredTicksWithRests(
            combinedNotes,
            measures.length,
            timeSignature,
          ),
        );
      } else {
        final parsed = _parseSequentialTokens(
          block,
          timeSignature,
          startMeasureIndex: measures.length,
        );
        measures.addAll(parsed);
      }
    }

    if (measures.isEmpty) {
      measures.add(
        MeasureEntity(
          index: 0,
          timeSignature: timeSignature,
          notes: [
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: timeSignature.totalTicks,
            ),
          ],
        ),
      );
    }

    return measures;
  }

  static List<MeasureEntity> _parseSequentialTokens(
    String block,
    TimeSignature timeSignature, {
    int startMeasureIndex = 0,
  }) {
    final measures = <MeasureEntity>[];
    final ticksPerMeasure = timeSignature.totalTicks;
    int currentMeasureIndex = startMeasureIndex;
    int currentTickInMeasure = 0;
    var currentMeasureNotes = <HierarchicalNote>[];

    void commitCurrentMeasure() {
      if (currentTickInMeasure < ticksPerMeasure) {
        currentMeasureNotes.add(
          HierarchicalNote.rest(
            startTick: currentTickInMeasure,
            durationTicks: ticksPerMeasure - currentTickInMeasure,
          ),
        );
      }
      measures.add(
        MeasureEntity(
          index: currentMeasureIndex++,
          timeSignature: timeSignature,
          notes: List.unmodifiable(currentMeasureNotes),
        ),
      );
      currentTickInMeasure = 0;
      currentMeasureNotes = [];
    }

    final tokens = block.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    for (final token in tokens) {
      String notePart = token;
      int durationTicks = 4;

      if (token.contains(':')) {
        final parts = token.split(':');
        notePart = parts[0];
        final parsedDuration = int.tryParse(parts[1]);
        if (parsedDuration != null && parsedDuration > 0) {
          durationTicks = parsedDuration;
        }
      }

      if (currentTickInMeasure + durationTicks > ticksPerMeasure) {
        commitCurrentMeasure();
      }

      final stripped = notePart.replaceAll('[', '').replaceAll(']', '');
      final chordParts = stripped
          .split(RegExp(r'[,+]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      if (chordParts.length > 1) {
        final validNotes = chordParts
            .map(normalizeNoteName)
            .where((n) => n.isNotEmpty)
            .toList();
        if (validNotes.isEmpty) {
          currentMeasureNotes.add(
            HierarchicalNote.rest(
              startTick: currentTickInMeasure,
              durationTicks: durationTicks,
            ),
          );
        } else {
          for (final n in validNotes) {
            currentMeasureNotes.add(
              HierarchicalNote.note(
                startTick: currentTickInMeasure,
                durationTicks: durationTicks,
                noteName: n,
              ),
            );
          }
        }
      } else {
        final normalized = normalizeNoteName(stripped);
        final isRest = normalized.isEmpty;
        currentMeasureNotes.add(
          isRest
              ? HierarchicalNote.rest(
                  startTick: currentTickInMeasure,
                  durationTicks: durationTicks,
                )
              : HierarchicalNote.note(
                  startTick: currentTickInMeasure,
                  durationTicks: durationTicks,
                  noteName: normalized,
                ),
        );
      }

      currentTickInMeasure += durationTicks;

      if (currentTickInMeasure == ticksPerMeasure) {
        commitCurrentMeasure();
      }
    }

    if (currentMeasureNotes.isNotEmpty) {
      commitCurrentMeasure();
    }

    return measures;
  }

  static MeasureEntity padUncoveredTicksWithRests(
    List<HierarchicalNote> notes,
    int measureIndex,
    TimeSignature timeSignature,
  ) {
    final totalTicks = math.max(1, timeSignature.totalTicks);
    final occupied = List<bool>.filled(totalTicks, false);
    for (final n in notes) {
      final start = n.startTick.clamp(0, totalTicks - 1);
      final end = (n.startTick + n.durationTicks).clamp(start + 1, totalTicks);
      for (int t = start; t < end; t++) {
        occupied[t] = true;
      }
    }

    final result = List<HierarchicalNote>.from(notes);
    int cursor = 0;
    while (cursor < totalTicks) {
      if (occupied[cursor]) {
        cursor++;
        continue;
      }
      final gapStart = cursor;
      while (cursor < totalTicks && !occupied[cursor]) {
        cursor++;
      }
      result.add(
        HierarchicalNote.rest(
          startTick: gapStart,
          durationTicks: cursor - gapStart,
        ),
      );
    }

    result.sort((a, b) => a.startTick.compareTo(b.startTick));
    return MeasureEntity(
      index: measureIndex,
      timeSignature: timeSignature,
      notes: result,
    );
  }
}
