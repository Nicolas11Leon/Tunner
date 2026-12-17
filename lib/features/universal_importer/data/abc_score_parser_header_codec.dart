import 'dart:convert';
import 'dart:typed_data';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../../core/domain/theory/theory.dart' as theory;
import '../domain/abc_percussion_helper.dart';
import 'abc_voice_and_key_helper.dart';

/// Especificacion interna de tempo resuelta desde una cabecera `Q:` o `[Q:...]`.
typedef AbcTempoSpec = ({double bpm, theory.MusicalDuration beatUnit});

/// Cabeceras y cuerpo normalizado extraidos de un archivo ABC.
typedef AbcExtractedDocument = ({
  String title,
  String composer,
  AbcTempoSpec initialTempoSpec,
  TimeSignature timeSignature,
  double unitLengthTicks960,
  List<String> melodyLines,
  List<AbcRawVoiceDecl> headerVoiceDecls,
  String keySignature,
  int? headerMidiChannel,
});

/// Utilidades de parseo de tempo para cabeceras y campos inline ABC (`Q:` / `[Q:...]`).
abstract final class AbcHeaderCodec {
  static bool canParseAbc(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.abc')) {
      return true;
    }
    if (bytes.isNotEmpty) {
      final text = utf8.decode(bytes.take(500).toList(), allowMalformed: true);
      return text.contains(RegExp(r'(^|\n)X:\s*\d+', multiLine: true)) ||
          (text.contains(RegExp(r'(^|\n)K:\s*[A-Ga-g]', multiLine: true)) &&
              text.contains(RegExp(r'(^|\n)T:', multiLine: true)));
    }
    return false;
  }

  static List<MeasureEntity> projectMeasures960ToLegacy(
    List<MeasureEntity> measures960,
  ) {
    return measures960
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
  }

  /// Parsea una especificacion de tempo ABC (`1/4=120`, `3/8=80`, `120`, `"Allegro" 1/4=120`).
  /// Retorna `null` si no contiene un valor numerico de BPM valido.
  static AbcTempoSpec? parseAbcTempoSpec(String rawTempo) {
    final cleaned = rawTempo.replaceAll(RegExp(r'"[^"]*"'), ' ').trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.contains('=')) {
      final eqIndex = cleaned.indexOf('=');
      final beatStr = cleaned.substring(0, eqIndex).trim();
      final bpmStr = cleaned.substring(eqIndex + 1).trim();
      final bpmMatch = RegExp(r'\d+(?:\.\d+)?').firstMatch(bpmStr);
      if (bpmMatch == null) return null;
      final bpm = double.tryParse(bpmMatch.group(0)!);
      if (bpm == null || !bpm.isFinite || bpm <= 0.0) return null;
      final beatUnit = _parseBeatUnit(beatStr);
      return (bpm: bpm.clamp(1.0, 999.0), beatUnit: beatUnit);
    }

    final bpmMatch = RegExp(r'\d+(?:\.\d+)?').firstMatch(cleaned);
    if (bpmMatch == null) return null;
    final bpm = double.tryParse(bpmMatch.group(0)!);
    if (bpm == null || !bpm.isFinite || bpm <= 0.0) return null;
    return (
      bpm: bpm.clamp(1.0, 999.0),
      beatUnit: theory.MusicalDuration.quarter,
    );
  }

  static theory.MusicalDuration _parseBeatUnit(String beatStr) {
    final trimmed = beatStr.trim();
    if (!trimmed.contains('/')) {
      return theory.MusicalDuration.quarter;
    }
    final parts = trimmed.split('/');
    if (parts.length != 2) {
      return theory.MusicalDuration.quarter;
    }
    final num = int.tryParse(parts[0].trim()) ?? 1;
    final den = int.tryParse(parts[1].trim()) ?? 4;
    if (num <= 0 || den <= 0) {
      return theory.MusicalDuration.quarter;
    }

    if (num == 1) {
      return switch (den) {
        1 => theory.MusicalDuration.whole,
        2 => theory.MusicalDuration.half,
        4 => theory.MusicalDuration.quarter,
        8 => theory.MusicalDuration.eighth,
        16 => theory.MusicalDuration.sixteenth,
        32 => theory.MusicalDuration.thirtySecond,
        64 => theory.MusicalDuration.sixtyFourth,
        _ => theory.MusicalDuration.quarter,
      };
    }
    if (num == 3) {
      return switch (den) {
        2 => theory.MusicalDuration(
          base: theory.NoteDurationBase.whole,
          dots: 1,
        ),
        4 => theory.MusicalDuration.dottedHalf,
        8 => theory.MusicalDuration.dottedQuarter,
        16 => theory.MusicalDuration(
          base: theory.NoteDurationBase.eighth,
          dots: 1,
        ),
        32 => theory.MusicalDuration(
          base: theory.NoteDurationBase.sixteenth,
          dots: 1,
        ),
        _ => theory.MusicalDuration.quarter,
      };
    }
    return theory.MusicalDuration.quarter;
  }

  static HierarchicalNote buildParsedNote({
    required String noteChar,
    required String octaveMod,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
    required int startTick,
    required int durationTicks,
    required bool isTied,
    required Set<String> tiedNoteNames,
  }) {
    final step = noteChar.toUpperCase();
    final octave = AbcVoiceAndKeyHelper.resolveAbcOctave(noteChar, octaveMod);
    final accidental = AbcVoiceAndKeyHelper.resolveBarAccidental(
      step: step,
      octave: octave,
      explicitAccidental: explicitAccidental,
      barAccidentals: barAccidentals,
      keyAccidentals: keyAccidentals,
    );
    final solfege = AbcVoiceAndKeyHelper.formatSolfege(
      step,
      accidental,
      octave,
    );
    final tieStop = tiedNoteNames.contains(solfege);
    if (isTied) {
      tiedNoteNames.add(solfege);
    } else {
      tiedNoteNames.remove(solfege);
    }
    return HierarchicalNote.note(
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: solfege,
      isTied: isTied,
      tieStop: tieStop,
    );
  }

  /// Extrae cabeceras estandar, voces `V:`, directivas `%%MIDI channel` y lineas de musica.
  static AbcExtractedDocument extractAbcHeaderAndLines(List<String> lines) {
    String title = 'Partitura ABC';
    String composer = 'Desconocido';
    AbcTempoSpec initialTempoSpec = (
      bpm: 120.0,
      beatUnit: theory.MusicalDuration.quarter,
    );
    TimeSignature timeSignature = TimeSignature.commonTime44;
    double unitLengthTicks960 = theory.ppq.toDouble();
    final melodyLines = <String>[];
    final headerVoiceDecls = <AbcRawVoiceDecl>[];
    String keySignature = 'C';
    int? headerMidiChannel;
    bool seenKeyHeader = false;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('%')) {
        final midiCh = AbcPercussionHelper.parseMidiChannelDirective(line);
        if (midiCh != null) {
          if (!seenKeyHeader) {
            headerMidiChannel = midiCh;
          } else {
            melodyLines.add('[MIDI_CH:$midiCh]');
          }
        }
        continue;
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
          final parsed = parseAbcTempoSpec(tempoStr);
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

    return (
      title: title,
      composer: composer,
      initialTempoSpec: initialTempoSpec,
      timeSignature: timeSignature,
      unitLengthTicks960: unitLengthTicks960,
      melodyLines: melodyLines,
      headerVoiceDecls: headerVoiceDecls,
      keySignature: keySignature,
      headerMidiChannel: headerMidiChannel,
    );
  }
}
