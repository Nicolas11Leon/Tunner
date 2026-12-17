import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import 'package:xml/xml.dart';

import 'notation_corpus_catalog.dart';

void assertScoreMatchesExpectation({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String format,
}) {
  final exp = piece.expected;
  expect(
    score.baseBpm,
    equals(exp.initialBpm),
    reason: '${piece.id} [$format] initial BPM mismatch',
  );
  expect(
    score.measures.length,
    equals(exp.measures.length),
    reason: '${piece.id} [$format] measure count mismatch',
  );
  expect(
    score.staffCount,
    equals(exp.staffCount),
    reason: '${piece.id} [$format] staffCount mismatch',
  );

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final expectedMeasure = exp.measures[mIdx];
    final actualMeasure = score.measures[mIdx];
    expect(
      actualMeasure.timeSignature.numerator,
      equals(expectedMeasure.beats),
      reason: '${piece.id} [$format] measure $mIdx beats mismatch',
    );
    expect(
      actualMeasure.timeSignature.denominator,
      equals(expectedMeasure.beatType),
      reason: '${piece.id} [$format] measure $mIdx beatType mismatch',
    );
    expect(
      actualMeasure.keySignatureFifths,
      equals(expectedMeasure.keyFifths),
      reason: '${piece.id} [$format] measure $mIdx keyFifths mismatch',
    );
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
          '${piece.id} [$format] measure $mIdx note count mismatch: actual=${actualNotes.map((n) => "${n.noteName}@${n.startTick}+${n.durationTicks}").toList()}',
    );

    for (int i = 0; i < expectedNotes.length; i++) {
      final en = expectedNotes[i];
      final an = actualNotes[i];

      expect(
        an.isRest,
        equals(en.isRest),
        reason: '${piece.id} [$format] m$mIdx[$i] isRest mismatch',
      );
      expect(
        an.voice,
        equals(en.voice),
        reason: '${piece.id} [$format] m$mIdx[$i] voice mismatch',
      );
      expect(
        an.staff,
        equals(en.staff),
        reason: '${piece.id} [$format] m$mIdx[$i] staff mismatch',
      );

      final expectedStartTicks =
          en.startQuarter * score.measures[mIdx].ticksPerQuarter;
      final expectedDurTicks =
          en.durationQuarters * score.measures[mIdx].ticksPerQuarter;
      expect(
        an.startTick.toDouble(),
        closeTo(expectedStartTicks, 0.01),
        reason:
            '${piece.id} [$format] m$mIdx[$i] startTick=${an.startTick}, expected rational=$expectedStartTicks',
      );
      expect(
        an.durationTicks.toDouble(),
        closeTo(expectedDurTicks, 0.01),
        reason:
            '${piece.id} [$format] m$mIdx[$i] durationTicks=${an.durationTicks}, expected rational=$expectedDurTicks',
      );

      if (!en.isRest && !en.isPercussion) {
        expect(
          an.noteName,
          equals(en.spelledNoteName),
          reason: '${piece.id} [$format] m$mIdx[$i] spelled noteName mismatch',
        );
        if (en.midiPitch != null) {
          final parsedMidi = CanonicalPitchNotationCodec.noteNameToMidi(
            an.noteName,
          );
          expect(
            parsedMidi,
            equals(en.midiPitch),
            reason: '${piece.id} [$format] m$mIdx[$i] MIDI pitch mismatch',
          );
        }
      }
      if (en.isTiedStart) {
        expect(
          an.isTied,
          isTrue,
          reason: '${piece.id} [$format] m$mIdx[$i] expected isTied=true',
        );
      }
    }
  }
}

void assertMusicXmlSpecificSemantics({
  required String xmlContent,
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
}) {
  final doc = XmlDocument.parse(xmlContent);
  final exp = piece.expected;

  if (exp.hasTies) {
    final tieTypes = doc
        .findAllElements('tie')
        .map((e) => e.getAttribute('type'))
        .toList();
    expect(
      tieTypes.where((t) => t == 'start').length,
      greaterThan(0),
      reason: '${piece.id} [MusicXML $stage] missing <tie type="start"/>',
    );
    expect(
      tieTypes.where((t) => t == 'stop').length,
      equals(tieTypes.where((t) => t == 'start').length),
      reason:
          '${piece.id} [MusicXML $stage] unbalanced tie start/stop in XML: $tieTypes',
    );
  }

  if (exp.tempoMap.length > 1) {
    final tempos = doc
        .findAllElements('sound')
        .map((s) => double.tryParse(s.getAttribute('tempo') ?? '')?.round())
        .whereType<int>()
        .toList();
    expect(
      tempos,
      equals(exp.tempoMap.map((t) => t.bpm).toList()),
      reason: '${piece.id} [MusicXML $stage] tempo map lost in XML: $tempos',
    );
  }

  if (exp.dynamics.isNotEmpty) {
    final dynTags = doc
        .findAllElements('dynamics')
        .expand((d) => d.childElements.map((c) => c.name.local))
        .toList();
    expect(
      dynTags,
      equals(exp.dynamics.map((d) => d.marking).toList()),
      reason:
          '${piece.id} [MusicXML $stage] dynamics markings lost in XML: $dynTags',
    );
  }

  if (exp.isPercussion) {
    final clefSigns = doc
        .findAllElements('sign')
        .map((e) => e.innerText.trim())
        .toList();
    expect(
      clefSigns,
      contains('percussion'),
      reason: '${piece.id} [MusicXML $stage] missing percussion clef',
    );
    final unpitched = doc.findAllElements('unpitched').toList();
    expect(
      unpitched.length,
      equals(exp.notes.length),
      reason:
          '${piece.id} [MusicXML $stage] expected ${exp.notes.length} <unpitched> notes, got ${unpitched.length}',
    );
  }

  if (exp.hasTuplets) {
    final timeMods = doc.findAllElements('time-modification').toList();
    expect(
      timeMods,
      isNotEmpty,
      reason: '${piece.id} [MusicXML $stage] missing <time-modification>',
    );
  }

  if (piece.id == 'P10' && stage == 'exported') {
    final accidentals = doc
        .findAllElements('accidental')
        .map((e) => e.innerText.trim())
        .toList();
    expect(
      accidentals,
      contains('natural'),
      reason:
          '${piece.id} [MusicXML exported] missing <accidental>natural</accidental>',
    );
  }
}
