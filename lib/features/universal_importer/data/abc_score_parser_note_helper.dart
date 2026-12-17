import 'dart:convert';
import 'dart:typed_data';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'abc_voice_and_key_helper.dart';

/// Utilidades auxiliares para deteccion y construccion de notas en `AbcScoreParser`.
abstract final class AbcScoreParserNoteHelper {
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

  static HierarchicalNote buildTransposedNote({
    required String noteChar,
    required String octaveMod,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
    required int transposeSemitones,
    required int concertFifths,
    required int startTick,
    required int durationTicks,
    required bool isTied,
    required Set<String> tiedNoteNames,
  }) {
    final solfege = AbcVoiceAndKeyHelper.resolveAbcNoteName(
      noteChar: noteChar,
      octaveMod: octaveMod,
      explicitAccidental: explicitAccidental,
      barAccidentals: barAccidentals,
      keyAccidentals: keyAccidentals,
      transposeSemitones: transposeSemitones,
      concertFifths: concertFifths,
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
}
