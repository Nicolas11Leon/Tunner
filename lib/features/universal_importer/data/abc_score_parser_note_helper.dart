import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/parsed_score_result_entity.dart';
import 'abc_voice_and_key_helper.dart';

/// Utilidades auxiliares para construccion de notas y paquete en `AbcScoreParser`.
abstract final class AbcScoreParserNoteHelper {
  static ParsedScoreResult buildParsedScoreResult({
    required String title,
    required String composer,
    required List<MeasureEntity> measures,
    required bool usesPpq960,
    required int staffCount,
    required theory.KeyMap keyMap,
    required int primaryTranspose,
    required theory.TempoMap tempoMap,
  }) {
    final totalNotes = measures.fold<int>(
      0,
      (sum, m) => sum + m.notes.where((n) => !n.isRest).length,
    );
    final bpm = tempoMap.quarterBpmAtTick(0).round().clamp(20, 300);
    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: measures,
      staffCount: staffCount,
      schemaVersion: usesPpq960
          ? HierarchicalScore.currentSchemaVersion
          : HierarchicalScore.legacySchemaVersion,
      ticksPerQuarter: usesPpq960 ? theory.ppq : theory.legacyTicksPerQuarter,
      keyMap: keyMap,
      tempoMap: tempoMap,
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
        instrumentParts: primaryTranspose == 0
            ? const <InstrumentPartEntity>[]
            : [
                InstrumentPartEntity(
                  partId: 'abc_part_1',
                  instrumentId: 'abc_instrument_1',
                  instrumentName: title,
                  clef: InstrumentClef.treble,
                  transpositionSemitones: primaryTranspose,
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
