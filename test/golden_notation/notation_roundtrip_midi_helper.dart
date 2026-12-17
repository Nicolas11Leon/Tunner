import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pitch_notation_codec.dart';

import 'notation_corpus_catalog.dart';

void assertMidiParsedScore({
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
    final pitchedNotes = score.measures
        .expand((m) => m.notes)
        .where((n) => !n.isRest)
        .toList();
    expect(
      pitchedNotes.any((n) => n.noteName == 'Do2'),
      isFalse,
      reason:
          '${piece.id} [$stage] Channel 10 percussion imported as melodic Do2/Re2/Fa#2 notes',
    );
    return;
  }

  final expectedMidiSounding = _expectedMidiSoundingEvents(exp);
  final actualPitched =
      <
        ({
          int measureIndex,
          double startQuarter,
          double durationQuarters,
          int? midiPitch,
          String noteName,
          int voice,
          int staff,
        })
      >[];

  final activeTies = <(int staff, int voice, int? midiPitch), int>{};

  for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
    final measure = score.measures[mIdx];
    final tpq = measure.ticksPerQuarter > 0 ? measure.ticksPerQuarter : 4;
    for (final n in measure.notes) {
      if (n.isRest) continue;
      final midiPitch = CanonicalPitchNotationCodec.noteNameToMidi(n.noteName);
      final durationQuarters = n.durationTicks / tpq;
      final tieKey = (n.staff, n.voice, midiPitch);

      if (n.tieStop) {
        final openIdx = activeTies[tieKey];
        expect(
          openIdx,
          isNotNull,
          reason:
              '${piece.id} [$stage] m$mIdx ${n.noteName} has tieStop without preceding isTied',
        );
        final prev = actualPitched[openIdx!];
        actualPitched[openIdx] = (
          measureIndex: prev.measureIndex,
          startQuarter: prev.startQuarter,
          durationQuarters: prev.durationQuarters + durationQuarters,
          midiPitch: prev.midiPitch,
          noteName: prev.noteName,
          voice: prev.voice,
          staff: prev.staff,
        );
        if (!n.isTied) {
          activeTies.remove(tieKey);
        }
        continue;
      }

      actualPitched.add((
        measureIndex: mIdx,
        startQuarter: n.startTick / tpq,
        durationQuarters: durationQuarters,
        midiPitch: midiPitch,
        noteName: n.noteName,
        voice: n.voice,
        staff: n.staff,
      ));
      if (n.isTied) {
        activeTies[tieKey] = actualPitched.length - 1;
      }
    }
  }

  expect(
    activeTies,
    isEmpty,
    reason: '${piece.id} [$stage] unclosed isTied chain at end of score',
  );

  expect(
    actualPitched.length,
    equals(expectedMidiSounding.length),
    reason:
        '${piece.id} [$stage] sounding note count mismatch: actual=${actualPitched.length}, expected=${expectedMidiSounding.length}',
  );

  for (int i = 0; i < expectedMidiSounding.length; i++) {
    final en = expectedMidiSounding[i];
    final an = actualPitched[i];
    expect(
      an.measureIndex,
      equals(en.measureIndex),
      reason: '${piece.id} [$stage] note[$i] measureIndex',
    );
    expect(
      an.startQuarter,
      closeTo(en.startQuarter, 0.01),
      reason: '${piece.id} [$stage] note[$i] startQuarter',
    );
    expect(
      an.durationQuarters,
      closeTo(en.durationQuarters, 0.01),
      reason: '${piece.id} [$stage] note[$i] durationQuarters',
    );
    expect(
      an.midiPitch,
      equals(en.midiPitch),
      reason: '${piece.id} [$stage] note[$i] midiPitch',
    );
    expect(
      an.voice,
      equals(en.voice),
      reason: '${piece.id} [$stage] note[$i] voice',
    );
    expect(
      an.staff,
      equals(en.staff),
      reason: '${piece.id} [$stage] note[$i] staff',
    );
    if (en.spelledNoteName != null &&
        en.spelledNoteName!.contains('b') &&
        !en.spelledNoteName!.contains('bb')) {
      expect(
        an.noteName,
        equals(en.spelledNoteName),
        reason: '${piece.id} [$stage] note[$i] flat spelling lost',
      );
    }
  }
}

void assertExportedMidiBinary({
  required Uint8List bytes,
  required CorpusPiece piece,
}) {
  expect(String.fromCharCodes(bytes.sublist(0, 4)), equals('MThd'));
  final parsedSmf = _inspectSmf(bytes);
  final exp = piece.expected;

  for (int t = 0; t < parsedSmf.tracks.length; t++) {
    final tick0Events = parsedSmf.tracks[t].where((e) => e.tick == 0).toList();
    bool seenNoteOn = false;
    for (final ev in tick0Events) {
      if (ev.isNoteOn) {
        seenNoteOn = true;
      } else if (ev.isMeta || ev.isProgramChange) {
        expect(
          seenNoteOn,
          isFalse,
          reason:
              '${piece.id} [MIDI binary] Track $t has Meta/ProgramChange after NoteOn at tick 0',
        );
      }
    }
  }

  if (exp.hasTies) {
    final noteOnCount = parsedSmf.noteEvents.length;
    final expectedSoundingCount = _expectedMidiSoundingEvents(exp).length;
    expect(
      noteOnCount,
      equals(expectedSoundingCount),
      reason:
          '${piece.id} [MIDI binary] tied notes were re-articulated: NoteOn=$noteOnCount, expected=$expectedSoundingCount',
    );
  }

  if (exp.dynamics.isNotEmpty) {
    final velocities = parsedSmf.noteEvents.map((n) => n.velocity).toList();
    final expectedVelocities = exp.notes
        .where((n) => !n.isRest)
        .map((n) => n.velocity)
        .toList();
    expect(
      velocities,
      equals(expectedVelocities),
      reason:
          '${piece.id} [MIDI binary] dynamic velocities lost: $velocities vs $expectedVelocities',
    );
  }

  if (exp.isPercussion && exp.expectedMidiChannel != null) {
    final channels = parsedSmf.noteEvents.map((n) => n.channel).toSet();
    expect(
      channels,
      contains(exp.expectedMidiChannel),
      reason:
          '${piece.id} [MIDI binary] expected percussion channel ${exp.expectedMidiChannel}, got $channels',
    );
  }

  if (exp.tempoMap.length > 1) {
    expect(
      parsedSmf.tempos,
      equals(exp.tempoMap.map((t) => t.bpm).toList()),
      reason: '${piece.id} [MIDI binary] tempo map lost: ${parsedSmf.tempos}',
    );
  }
}

List<CorpusNoteSpec> _expectedMidiSoundingEvents(CorpusExpectation exp) {
  final result = <CorpusNoteSpec>[];
  final pitched = exp.notes.where((n) => !n.isRest).toList();
  for (int i = 0; i < pitched.length; i++) {
    final n = pitched[i];
    if (n.isTiedStop) {
      continue;
    }
    if (n.isTiedStart) {
      double totalQuarters = n.durationQuarters;
      for (int j = i + 1; j < pitched.length; j++) {
        final next = pitched[j];
        if (next.midiPitch == n.midiPitch && next.voice == n.voice) {
          totalQuarters += next.durationQuarters;
          if (!next.isTiedStart) break;
        }
      }
      result.add(
        CorpusNoteSpec(
          measureIndex: n.measureIndex,
          startQuarter: n.startQuarter,
          durationQuarters: totalQuarters,
          spelledNoteName: n.spelledNoteName,
          midiPitch: n.midiPitch,
          voice: n.voice,
          staff: n.staff,
          isTiedStart: true,
        ),
      );
      continue;
    }
    result.add(n);
  }
  return result;
}

class _SmfEvent {
  final int tick;
  final bool isMeta;
  final bool isProgramChange;
  final bool isNoteOn;

  const _SmfEvent({
    required this.tick,
    this.isMeta = false,
    this.isProgramChange = false,
    this.isNoteOn = false,
  });
}

class _SmfNote {
  final int channel;
  final int pitch;
  final int velocity;
  final int startTick;
  final int durationTicks;

  const _SmfNote({
    required this.channel,
    required this.pitch,
    required this.velocity,
    required this.startTick,
    required this.durationTicks,
  });
}

class _SmfInspection {
  final List<List<_SmfEvent>> tracks;
  final List<_SmfNote> noteEvents;
  final List<int> tempos;

  const _SmfInspection({
    required this.tracks,
    required this.noteEvents,
    required this.tempos,
  });
}

_SmfInspection _inspectSmf(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  final headerLen = bd.getUint32(4);
  final numTracks = bd.getUint16(10);
  int offset = 8 + headerLen;

  final tracks = <List<_SmfEvent>>[];
  final notes = <_SmfNote>[];
  final tempos = <int>[];

  for (int t = 0; t < numTracks && offset + 8 <= bytes.length; t++) {
    final trackLen = bd.getUint32(offset + 4);
    offset += 8;
    final trackEnd = (offset + trackLen).clamp(0, bytes.length);
    int cursor = offset;
    int absTick = 0;
    int runningStatus = 0;
    final trackEvents = <_SmfEvent>[];
    final active = <(int ch, int pitch), (int tick, int vel)>{};

    while (cursor < trackEnd) {
      int delta = 0;
      for (int i = 0; i < 4 && cursor < trackEnd; i++) {
        final b = bytes[cursor++];
        delta = (delta << 7) | (b & 0x7F);
        if ((b & 0x80) == 0) break;
      }
      absTick += delta;
      if (cursor >= trackEnd) break;

      int status = bytes[cursor];
      if (status < 0x80) {
        if (runningStatus == 0) break;
        status = runningStatus;
      } else {
        cursor++;
        runningStatus = status >= 0xF0 ? 0 : status;
      }

      if (status == 0xFF) {
        if (cursor >= trackEnd) break;
        final metaType = bytes[cursor++];
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        final dataEnd = (cursor + len).clamp(0, trackEnd);
        if (metaType == 0x51 && dataEnd - cursor >= 3) {
          final us =
              (bytes[cursor] << 16) |
              (bytes[cursor + 1] << 8) |
              bytes[cursor + 2];
          if (us > 0) tempos.add((60000000 / us).round());
        }
        trackEvents.add(_SmfEvent(tick: absTick, isMeta: true));
        cursor = dataEnd;
      } else if (status == 0xF0 || status == 0xF7) {
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        cursor = (cursor + len).clamp(0, trackEnd);
      } else {
        final type = status & 0xF0;
        final ch = status & 0x0F;
        if (type == 0xC0 || type == 0xD0) {
          if (cursor < trackEnd) cursor++;
          if (type == 0xC0) {
            trackEvents.add(_SmfEvent(tick: absTick, isProgramChange: true));
          }
        } else if (type == 0x90 || type == 0x80) {
          if (cursor + 1 >= trackEnd) break;
          final pitch = bytes[cursor++];
          final vel = bytes[cursor++];
          if (type == 0x90 && vel > 0) {
            trackEvents.add(_SmfEvent(tick: absTick, isNoteOn: true));
            active[(ch, pitch)] = (absTick, vel);
          } else {
            final start = active.remove((ch, pitch));
            if (start != null) {
              notes.add(
                _SmfNote(
                  channel: ch,
                  pitch: pitch,
                  velocity: start.$2,
                  startTick: start.$1,
                  durationTicks: absTick - start.$1,
                ),
              );
            }
          }
        } else {
          if (cursor + 1 < trackEnd) cursor += 2;
        }
      }
    }

    tracks.add(trackEvents);
    offset = trackEnd;
  }

  return _SmfInspection(tracks: tracks, noteEvents: notes, tempos: tempos);
}
