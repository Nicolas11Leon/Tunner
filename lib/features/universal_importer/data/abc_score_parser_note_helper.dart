import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/abc_percussion_helper.dart';
import '../domain/parsed_score_result_entity.dart';
import 'abc_voice_and_key_helper.dart';

/// Utilidades auxiliares para construccion de notas y paquete en `AbcScoreParser`.
abstract final class AbcScoreParserNoteHelper {
  static final RegExp decorationRegex = RegExp(r'!([^!]*)!');
  static final RegExp _tupletRegex = RegExp(r'\((\d+)(?::(\d*)(?::(\d*))?)?');

  /// Parsea un prefijo de tupla `(p[:q[:r]])` en [barText] desde [pos].
  static ({
    int endPos,
    int actualP,
    int normalQ,
    int remainingItems,
    bool requiresPpq960,
  })?
  tryParseTupletPrefix(String barText, int pos, TimeSignature timeSignature) {
    final match = _tupletRegex.matchAsPrefix(barText, pos);
    if (match == null) return null;
    final p = int.tryParse(match.group(1)!) ?? 0;
    final qRaw = match.group(2);
    final rRaw = match.group(3);
    if (p >= 2) {
      final q = (qRaw != null && qRaw.isNotEmpty)
          ? (int.tryParse(qRaw) ?? 0)
          : AbcVoiceAndKeyHelper.defaultTupletNormalNotes(p, timeSignature);
      final r = (rRaw != null && rRaw.isNotEmpty)
          ? (int.tryParse(rRaw) ?? 0)
          : p;
      if (q > 0 && r > 0) {
        return (
          endPos: match.end,
          actualP: p,
          normalQ: q,
          remainingItems: r,
          requiresPpq960: p != q,
        );
      }
    }
    return (
      endPos: match.end,
      actualP: 1,
      normalQ: 1,
      remainingItems: 0,
      requiresPpq960: false,
    );
  }

  static const Set<String> supportedDynamicMarkings = {
    'ppppp',
    'pppp',
    'ppp',
    'pp',
    'p',
    'mp',
    'mf',
    'f',
    'ff',
    'fff',
    'ffff',
    'fffff',
    'fp',
    'sf',
    'sfp',
    'sfpp',
    'sfz',
    'sffz',
    'fz',
    'rf',
    'rfz',
  };

  /// Normaliza una decoracion `!...!` y retorna la marcacion dinamica si es valida.
  static String? parseDynamicDecoration(String rawDecoration) {
    final normalized = rawDecoration.trim().toLowerCase();
    if (supportedDynamicMarkings.contains(normalized)) {
      return normalized;
    }
    return null;
  }

  static ParsedScoreResult buildParsedScoreResult({
    required String title,
    required String composer,
    required List<MeasureEntity> measures,
    required bool usesPpq960,
    required int staffCount,
    required theory.KeyMap keyMap,
    required int primaryTranspose,
    required theory.TempoMap tempoMap,
    Set<int> percussionStaves = const {},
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

    final tracks = _buildTracks(
      title: title,
      staffCount: staffCount,
      percussionStaves: percussionStaves,
    );
    final instrumentParts = _buildInstrumentParts(
      title: title,
      score: score,
      staffCount: staffCount,
      primaryTranspose: primaryTranspose,
      percussionStaves: percussionStaves,
    );

    return ParsedScoreResult(
      package: SongPackage(
        id: 'abc_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        composer: composer,
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.intermediate,
        defaultBpm: bpm,
        tracks: tracks,
        score: score,
        instrumentParts: instrumentParts,
      ),
      format: 'ABC',
      totalMeasures: score.measures.length,
      totalNotes: totalNotes,
      warnings: const [],
    );
  }

  static List<AudioTrack> _buildTracks({
    required String title,
    required int staffCount,
    required Set<int> percussionStaves,
  }) {
    if (percussionStaves.isEmpty) {
      return [
        AudioTrack(
          id: 'abc_track_1',
          title: title,
          instrumentIcon: 'music_note',
          volume: 1.0,
        ),
      ];
    }
    return [
      for (int staff = 1; staff <= staffCount; staff++)
        AudioTrack(
          id: 'abc_track_$staff',
          title: staffCount == 1 ? title : '$title ($staff)',
          instrumentIcon: percussionStaves.contains(staff)
              ? 'drums'
              : 'music_note',
          volume: 1.0,
          midiChannel: percussionStaves.contains(staff) ? 10 : null,
          isPercussion: percussionStaves.contains(staff),
          scoreStaff: staff,
        ),
    ];
  }

  static List<InstrumentPartEntity> _buildInstrumentParts({
    required String title,
    required HierarchicalScore score,
    required int staffCount,
    required int primaryTranspose,
    required Set<int> percussionStaves,
  }) {
    if (percussionStaves.isEmpty && primaryTranspose == 0) {
      return const <InstrumentPartEntity>[];
    }
    return [
      for (int staff = 1; staff <= staffCount; staff++)
        if (percussionStaves.contains(staff))
          InstrumentPartEntity(
            partId: 'abc_part_$staff',
            instrumentId: 'drums',
            instrumentName: staffCount == 1 ? title : 'Drum Kit',
            midiChannel: 10,
            midiBank: 128,
            clef: InstrumentClef.percussion,
            transpositionSemitones: 0,
            role: EnsembleVoiceRole.fullPolyphonic,
            score: score,
          )
        else
          InstrumentPartEntity(
            partId: 'abc_part_$staff',
            instrumentId: 'abc_instrument_$staff',
            instrumentName: title,
            clef: staff >= 2 ? InstrumentClef.bass : InstrumentClef.treble,
            transpositionSemitones: staff == 1 ? primaryTranspose : 0,
            role: staff == 1
                ? EnsembleVoiceRole.sopranoLead
                : EnsembleVoiceRole.bassLine,
            score: score,
          ),
    ];
  }

  static HierarchicalNote buildParsedAbcNote({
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
    bool isPercussion = false,
    String? dynamicMarking,
  }) {
    if (isPercussion) {
      final step = noteChar.toUpperCase();
      final octave = AbcVoiceAndKeyHelper.resolveAbcOctave(noteChar, octaveMod);
      final alter = switch (explicitAccidental) {
        '^^' => 2,
        '^' => 1,
        '__' => -2,
        '_' => -1,
        _ => 0,
      };
      final fallbackSolfege = AbcVoiceAndKeyHelper.formatSolfege(
        step,
        explicitAccidental == '=' ? '' : explicitAccidental,
        octave,
      );
      final midiPitch = AbcPercussionHelper.resolveGmPitchFromAbc(
        step: step,
        octave: octave,
        alter: alter,
        fallbackSolfege: fallbackSolfege,
      );
      final percNote = AbcPercussionHelper.buildPercussionNote(
        startTick: startTick,
        durationTicks: durationTicks,
        midiPitch: midiPitch,
        isTied: isTied,
        tiedNoteNames: tiedNoteNames,
      );
      return dynamicMarking == null
          ? percNote
          : percNote.copyWith(dynamicMarking: dynamicMarking);
    }
    return buildTransposedNote(
      noteChar: noteChar,
      octaveMod: octaveMod,
      explicitAccidental: explicitAccidental,
      barAccidentals: barAccidentals,
      keyAccidentals: keyAccidentals,
      transposeSemitones: transposeSemitones,
      concertFifths: concertFifths,
      startTick: startTick,
      durationTicks: durationTicks,
      isTied: isTied,
      tiedNoteNames: tiedNoteNames,
      dynamicMarking: dynamicMarking,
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
    String? dynamicMarking,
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
      dynamicMarking: dynamicMarking,
    );
  }

  /// Rellena con silencio canonico si [intCursor960] no alcanza [safeMaxTicks960].
  static bool padTrailingRestIfNeeded({
    required List<HierarchicalNote> notes,
    required int intCursor960,
    required int safeMaxTicks960,
  }) {
    if (intCursor960 >= safeMaxTicks960) return false;
    final restDuration960 = safeMaxTicks960 - intCursor960;
    notes.add(
      HierarchicalNote.rest(
        startTick: intCursor960,
        durationTicks: restDuration960,
      ),
    );
    return intCursor960 % theory.legacyTickToPpq960Factor != 0 ||
        restDuration960 % theory.legacyTickToPpq960Factor != 0;
  }
}
