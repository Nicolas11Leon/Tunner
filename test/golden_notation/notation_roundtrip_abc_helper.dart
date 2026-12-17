import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pitch_notation_codec.dart';

import 'notation_corpus_catalog.dart';

void assertAbcParsedScore({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
  List<InstrumentPartEntity> instrumentParts = const [],
  List<AudioTrack> tracks = const [],
  String? exportedAbc,
}) {
  final exp = piece.expected;
  expect(
    score.baseBpm,
    equals(exp.initialBpm),
    reason: '${piece.id} [$stage] initial BPM mismatch',
  );
  expect(
    score.measures.length,
    equals(exp.measures.length),
    reason: '${piece.id} [$stage] measure count mismatch',
  );
  expect(
    score.staffCount,
    equals(exp.staffCount),
    reason: '${piece.id} [$stage] staffCount mismatch',
  );

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final em = exp.measures[mIdx];
    final am = score.measures[mIdx];
    expect(
      am.timeSignature.numerator,
      equals(em.beats),
      reason: '${piece.id} [$stage] m$mIdx beats',
    );
    expect(
      am.timeSignature.denominator,
      equals(em.beatType),
      reason: '${piece.id} [$stage] m$mIdx beatType',
    );
    expect(
      am.keySignatureFifths,
      equals(em.keyFifths),
      reason: '${piece.id} [$stage] m$mIdx keyFifths',
    );
  }

  if (exp.isPercussion) {
    expect(
      instrumentParts,
      isNotEmpty,
      reason: '${piece.id} [$stage] expected percussion instrumentPart',
    );
    expect(
      instrumentParts.any(
        (p) => p.clef == InstrumentClef.percussion && p.midiChannel == 10,
      ),
      isTrue,
      reason:
          '${piece.id} [$stage] expected InstrumentClef.percussion with midiChannel=10',
    );
    if (tracks.isNotEmpty) {
      expect(
        tracks.any((t) => t.isPercussion && t.midiChannel == 10),
        isTrue,
        reason:
            '${piece.id} [$stage] expected AudioTrack isPercussion=true with midiChannel=10',
      );
    }
    if (exportedAbc != null) {
      expect(
        exportedAbc,
        contains('clef=perc'),
        reason: '${piece.id} [$stage] exported ABC missing clef=perc',
      );
      expect(
        exportedAbc,
        contains('%%MIDI channel 10'),
        reason: '${piece.id} [$stage] exported ABC missing %%MIDI channel 10',
      );
    }
  }
  if (exp.isTransposing) {
    expect(
      instrumentParts,
      isNotEmpty,
      reason:
          '${piece.id} [$stage] expected non-empty instrumentParts for transposing instrument',
    );
    expect(
      instrumentParts.first.transpositionSemitones,
      equals(exp.transposeChromatic),
      reason: '${piece.id} [$stage] transpositionSemitones mismatch',
    );
    if (exportedAbc != null) {
      expect(
        exportedAbc,
        contains('transpose=${exp.transposeChromatic}'),
        reason: '${piece.id} [$stage] exported ABC missing transpose=',
      );
    }
  }
  if (exp.tempoMap.length > 1) {
    final tempoMap = score.tempoMap;
    expect(
      tempoMap,
      isNotNull,
      reason: '${piece.id} [$stage] expected non-null score.tempoMap',
    );
    final events = tempoMap!.events;
    expect(
      events.length,
      equals(exp.tempoMap.length),
      reason:
          '${piece.id} [$stage] tempoMap event count mismatch: actual=${events.map((e) => (e.tick, e.quarterBpm)).toList()}',
    );
    final measureStartTicks960 = <int>[];
    int cumTick960 = 0;
    for (final m in score.measures) {
      measureStartTicks960.add(cumTick960);
      cumTick960 += m.timeSignature.totalTicks960;
    }
    for (int i = 0; i < exp.tempoMap.length; i++) {
      final expectedTempo = exp.tempoMap[i];
      final actualEvent = events[i];
      expect(
        actualEvent.tick,
        equals(measureStartTicks960[expectedTempo.measureIndex]),
        reason:
            '${piece.id} [$stage] tempo[$i] tick mismatch (measure ${expectedTempo.measureIndex})',
      );
      expect(
        actualEvent.quarterBpm.round(),
        equals(expectedTempo.bpm),
        reason: '${piece.id} [$stage] tempo[$i] BPM mismatch',
      );
    }
  }
  if (exp.dynamics.isNotEmpty) {
    final actualDynamicCount = score.measures
        .expand((m) => m.notes)
        .where((n) => n.dynamicMarking != null)
        .length;
    expect(
      actualDynamicCount,
      equals(exp.dynamics.length),
      reason:
          '${piece.id} [$stage] dynamic marking count mismatch (expected ${exp.dynamics.length}, got $actualDynamicCount)',
    );
    for (final expectedDyn in exp.dynamics) {
      final measure = score.measures[expectedDyn.measureIndex];
      final expectedTick = expectedDyn.startQuarter * measure.ticksPerQuarter;
      final matching = measure.notes.where(
        (n) =>
            !n.isRest &&
            (n.startTick.toDouble() - expectedTick).abs() < 0.01 &&
            n.dynamicMarking == expectedDyn.marking,
      );
      expect(
        matching,
        isNotEmpty,
        reason:
            '${piece.id} [$stage] missing dynamic ${expectedDyn.marking} at m${expectedDyn.measureIndex} q=${expectedDyn.startQuarter}',
      );
    }
    if (exportedAbc != null) {
      for (final expectedDyn in exp.dynamics) {
        expect(
          exportedAbc,
          contains('!${expectedDyn.marking}!'),
          reason:
              '${piece.id} [$stage] exported ABC missing !${expectedDyn.marking}!',
        );
      }
    }
  }

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final expectedNotes = exp.notes
        .where((n) => n.measureIndex == mIdx)
        .toList();
    final actualNotes = score.measures[mIdx].notes;

    expect(
      actualNotes.length,
      equals(expectedNotes.length),
      reason:
          '${piece.id} [$stage] measure $mIdx note count mismatch: actual=${actualNotes.map((n) => "${n.noteName}@${n.startTick}+${n.durationTicks}").toList()}',
    );

    for (int i = 0; i < expectedNotes.length; i++) {
      final en = expectedNotes[i];
      final an = actualNotes[i];
      expect(
        an.isRest,
        equals(en.isRest),
        reason: '${piece.id} [$stage] m$mIdx[$i] isRest',
      );
      expect(
        an.voice,
        equals(en.voice),
        reason: '${piece.id} [$stage] m$mIdx[$i] voice',
      );
      expect(
        an.staff,
        equals(en.staff),
        reason: '${piece.id} [$stage] m$mIdx[$i] staff',
      );
      final measureTpq = score.measures[mIdx].ticksPerQuarter.toDouble();
      expect(
        an.startTick.toDouble(),
        closeTo(en.startQuarter * measureTpq, 0.01),
        reason: '${piece.id} [$stage] m$mIdx[$i] startTick',
      );
      expect(
        an.durationTicks.toDouble(),
        closeTo(en.durationQuarters * measureTpq, 0.01),
        reason: '${piece.id} [$stage] m$mIdx[$i] durationTicks',
      );
      if (!en.isRest && !en.isPercussion) {
        expect(
          an.noteName,
          equals(en.spelledNoteName),
          reason: '${piece.id} [$stage] m$mIdx[$i] noteName',
        );
        if (en.midiPitch != null) {
          expect(
            CanonicalPitchNotationCodec.noteNameToMidi(an.noteName),
            equals(en.midiPitch),
            reason: '${piece.id} [$stage] m$mIdx[$i] midiPitch',
          );
        }
      } else if (en.isPercussion) {
        expect(
          an.isPercussion,
          isTrue,
          reason: '${piece.id} [$stage] m$mIdx[$i] expected isPercussion=true',
        );
        if (en.midiPitch != null) {
          expect(
            an.midiPitch,
            equals(en.midiPitch),
            reason: '${piece.id} [$stage] m$mIdx[$i] percussion midiPitch',
          );
        }
      }
      if (en.isTiedStart) {
        expect(
          an.isTied,
          isTrue,
          reason: '${piece.id} [$stage] m$mIdx[$i] expected isTied=true',
        );
      }
    }
  }
}
