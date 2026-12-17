import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

import 'notation_corpus_catalog.dart';

void assertAbcParsedScore({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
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
    fail(
      '${piece.id} [$stage] ABC parser does not distinguish clef=perc / %%MIDI channel 10',
    );
  }
  if (exp.isTransposing) {
    fail(
      '${piece.id} [$stage] ABC parser ignores transpose= parameter in K:/V:',
    );
  }
  if (exp.tempoMap.length > 1) {
    fail(
      '${piece.id} [$stage] ABC parser collapses inline [Q:1/4=...] tempo changes',
    );
  }
  if (exp.dynamics.isNotEmpty) {
    fail('${piece.id} [$stage] ABC parser strips !pp!/!mf!/!ff! dynamics');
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
      if (!en.isRest) {
        expect(
          an.noteName,
          equals(en.spelledNoteName),
          reason: '${piece.id} [$stage] m$mIdx[$i] noteName',
        );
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
