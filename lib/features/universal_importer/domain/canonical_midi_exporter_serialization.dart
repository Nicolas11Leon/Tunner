import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Prioridad determinista de eventos MIDI en el mismo tick absoluto.
/// Orden estricto: Meta < ProgramChange < NoteOff < NoteOn < EndOfTrack.
enum MidiEventPriority {
  meta(0),
  programChange(1),
  noteOff(2),
  noteOn(3),
  endOfTrack(4);

  final int value;
  const MidiEventPriority(this.value);
}

/// Evento interno para la secuenciacion determinista y estable de bytes MIDI.
class MidiEvent {
  final int absoluteTick;
  final MidiEventPriority priority;
  final int originalIndex;
  final List<int> data;

  const MidiEvent({
    required this.absoluteTick,
    required this.priority,
    required this.originalIndex,
    required this.data,
  });
}

/// Colector secuencial que asigna [originalIndex] para garantizar estabilidad total.
class TrackEventCollector {
  final List<MidiEvent> _events = <MidiEvent>[];

  void add({
    required int absoluteTick,
    required MidiEventPriority priority,
    required List<int> data,
  }) {
    _events.add(
      MidiEvent(
        absoluteTick: absoluteTick,
        priority: priority,
        originalIndex: _events.length,
        data: data,
      ),
    );
  }

  List<MidiEvent> toList() => _events;
}

/// Span temporal de nota antes de la fusion de ligaduras.
class NoteSpan {
  final int staff;
  final int voice;
  final int channel;
  final int midiPitch;
  final int startTick;
  int endTick;
  final int velocity;
  final bool tieStart;
  final bool tieStop;
  final int originalOrder;

  NoteSpan({
    required this.staff,
    required this.voice,
    required this.channel,
    required this.midiPitch,
    required this.startTick,
    required this.endTick,
    required this.velocity,
    required this.tieStart,
    required this.tieStop,
    required this.originalOrder,
  });
}

/// Utilidades de serializacion SMF y mapeo de eventos MIDI para [CanonicalMidiExporter].
abstract final class CanonicalMidiSerialization {
  static const int defaultNoteVelocity = 96;
  static const int _linearTempoStepTicks960 = theory.ppq ~/ 4;

  static int computeTotalScoreMidiTicks({
    required HierarchicalScore score,
    required int targetPpq,
  }) {
    int total = 0;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      total += (measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }
    return total;
  }

  static int measureTicks960(HierarchicalScore score, int measureIndex) {
    final measure = score.measures[measureIndex];
    if (measureIndex == 0 &&
        score.anacrusis != null &&
        score.anacrusis!.isIncompleteMeasure) {
      return score.anacrusis!.durationTicks;
    }
    return measure.timeSignature.totalTicks960;
  }

  static void appendGlobalMetaEvents({
    required TrackEventCollector collector,
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int targetPpq,
  }) {
    final nameBytes = utf8.encode(trackName);
    collector.add(
      absoluteTick: 0,
      priority: MidiEventPriority.meta,
      data: [0xFF, 0x03, ...encodeVlq(nameBytes.length), ...nameBytes],
    );

    final scoreTempoMap = score.tempoMap;
    final useScoreTempoMap =
        scoreTempoMap != null &&
        (requestedBpm == null ||
            requestedBpm == score.baseBpm ||
            requestedBpm == scoreTempoMap.events.first.quarterBpm.round());
    final effectiveTempoMap = useScoreTempoMap
        ? scoreTempoMap
        : theory.TempoMap.constant(resolvedBpm.toDouble());

    appendTempoMapEvents(
      collector: collector,
      tempoMap: effectiveTempoMap,
      targetPpq: targetPpq,
    );

    if (score.measures.isEmpty) {
      appendMetaEvent(
        collector,
        timeSignatureEvent(0, TimeSignature.commonTime44),
      );
      if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
        appendKeyMapEvents(
          collector: collector,
          keyMap: score.keyMap!,
          targetPpq: targetPpq,
        );
      } else {
        appendMetaEvent(collector, keySignatureEvent(0, 0, modeByte: 0x00));
      }
      return;
    }

    int measureBaseTick = 0;
    TimeSignature? prevTs;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      if (prevTs == null || measure.timeSignature != prevTs) {
        appendMetaEvent(
          collector,
          timeSignatureEvent(measureBaseTick, measure.timeSignature),
        );
        prevTs = measure.timeSignature;
      }
      measureBaseTick +=
          (measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }

    if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
      appendKeyMapEvents(
        collector: collector,
        keyMap: score.keyMap!,
        targetPpq: targetPpq,
      );
    } else {
      int keyTick = 0;
      (int fifths, int modeByte)? prevKey;
      for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
        final measure = score.measures[mIdx];
        final clampedFifths = measure.keySignatureFifths.clamp(-7, 7);
        final modeByte = keyModeToMidiByte(measure.keyMode);
        if (prevKey == null ||
            clampedFifths != prevKey.$1 ||
            modeByte != prevKey.$2) {
          appendMetaEvent(
            collector,
            keySignatureEvent(keyTick, clampedFifths, modeByte: modeByte),
          );
          prevKey = (clampedFifths, modeByte);
        }
        keyTick += (measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
      }
    }
  }

  static void appendTempoMapEvents({
    required TrackEventCollector collector,
    required theory.TempoMap tempoMap,
    required int targetPpq,
  }) {
    final events = tempoMap.events;
    if (events.isEmpty) {
      appendMetaEvent(collector, tempoEvent(0, 500000));
      return;
    }
    for (int i = 0; i < events.length; i++) {
      final current = events[i];
      final evTickMidi = (current.tick * targetPpq) ~/ theory.ppq;
      final usPerBeat = current.microsecondsPerQuarter.clamp(1, 0xFFFFFF);
      appendMetaEvent(collector, tempoEvent(evTickMidi, usPerBeat));

      if (current.curve == theory.TempoCurveType.linear &&
          i + 1 < events.length) {
        final next = events[i + 1];
        final span960 = next.tick - current.tick;
        if (span960 > 0 &&
            (next.quarterBpm - current.quarterBpm).abs() > 1e-6) {
          final step960 = span960 <= theory.ppq
              ? math.max(60, span960 ~/ 4)
              : _linearTempoStepTicks960;
          for (int t = current.tick + step960; t < next.tick; t += step960) {
            final stepUs = tempoMap
                .microsecondsPerQuarterAtTick(t)
                .clamp(1, 0xFFFFFF);
            final stepTickMidi = (t * targetPpq) ~/ theory.ppq;
            appendMetaEvent(collector, tempoEvent(stepTickMidi, stepUs));
          }
        }
      }
    }
  }

  static void appendKeyMapEvents({
    required TrackEventCollector collector,
    required theory.KeyMap keyMap,
    required int targetPpq,
  }) {
    (int fifths, int modeByte)? prevKey;
    for (final change in keyMap.changes) {
      final tickMidi = (change.tick * targetPpq) ~/ theory.ppq;
      final fifths = change.fifths.clamp(-7, 7);
      final modeByte = keyModeToMidiByte(change.mode);
      if (prevKey == null || fifths != prevKey.$1 || modeByte != prevKey.$2) {
        appendMetaEvent(
          collector,
          keySignatureEvent(tickMidi, fifths, modeByte: modeByte),
        );
        prevKey = (fifths, modeByte);
      }
    }
  }

  static void appendMetaEvent(
    TrackEventCollector collector,
    ({int tick, List<int> data}) meta,
  ) {
    collector.add(
      absoluteTick: meta.tick,
      priority: MidiEventPriority.meta,
      data: meta.data,
    );
  }

  static ({int tick, List<int> data}) tempoEvent(
    int absoluteTick,
    int usPerBeat,
  ) {
    return (
      tick: absoluteTick,
      data: [
        0xFF,
        0x51,
        0x03,
        (usPerBeat >> 16) & 0xFF,
        (usPerBeat >> 8) & 0xFF,
        usPerBeat & 0xFF,
      ],
    );
  }

  static ({int tick, List<int> data}) timeSignatureEvent(
    int absoluteTick,
    TimeSignature ts,
  ) {
    final denomPower = switch (ts.denominator) {
      1 => 0,
      2 => 1,
      4 => 2,
      8 => 3,
      16 => 4,
      32 => 5,
      64 => 6,
      _ => 2,
    };
    final isCompound =
        ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0;
    final clocksPerClick = isCompound ? 36 : 24;

    return (
      tick: absoluteTick,
      data: [
        0xFF,
        0x58,
        0x04,
        ts.numerator.clamp(1, 255),
        denomPower,
        clocksPerClick,
        8,
      ],
    );
  }

  static ({int tick, List<int> data}) keySignatureEvent(
    int absoluteTick,
    int fifths, {
    int modeByte = 0x00,
  }) {
    final sfByte = fifths < 0 ? (256 + fifths) & 0xFF : fifths & 0xFF;
    return (
      tick: absoluteTick,
      data: [0xFF, 0x59, 0x02, sfByte, modeByte & 0x01],
    );
  }

  static int keyModeToMidiByte(theory.KeyMode mode) {
    return switch (mode) {
      theory.KeyMode.major ||
      theory.KeyMode.lydian ||
      theory.KeyMode.mixolydian => 0x00,
      theory.KeyMode.minor ||
      theory.KeyMode.harmonicMinor ||
      theory.KeyMode.melodicMinor ||
      theory.KeyMode.dorian ||
      theory.KeyMode.phrygian ||
      theory.KeyMode.locrian => 0x01,
    };
  }

  static void appendScoreNoteEvents({
    required TrackEventCollector collector,
    required HierarchicalScore score,
    required int channel,
    required int targetPpq,
    int? filterStaff,
    int? filterVoice,
  }) {
    final rawSpans = <NoteSpan>[];
    int measureBaseTick = 0;
    int orderCounter = 0;

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureTpq = measure.ticksPerQuarter > 0
          ? measure.ticksPerQuarter
          : (score.ticksPerQuarter > 0
                ? score.ticksPerQuarter
                : theory.legacyTicksPerQuarter);
      final measureTicksTotal =
          (measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;

      for (final note in measure.notes) {
        if (isRestNote(note)) continue;
        if (filterStaff != null && note.staff != filterStaff) continue;
        if (filterVoice != null && note.voice != filterVoice) continue;

        final midiPitch = note.midiPitch ?? noteNameToMidiPitch(note.noteName);
        final noteChannel = note.isPercussion ? 9 : channel;
        final startMidiTick =
            measureBaseTick + ((note.startTick * targetPpq) ~/ measureTpq);
        final durationMidiTicks =
            (note.durationTicks * targetPpq) ~/ measureTpq;
        if (durationMidiTicks <= 0) continue;

        final velocity = resolveVelocity(
          explicitVelocity: note.velocity,
          dynamicMarking: note.dynamicMarking,
        );

        rawSpans.add(
          NoteSpan(
            staff: note.staff,
            voice: note.voice,
            channel: noteChannel,
            midiPitch: midiPitch,
            startTick: startMidiTick,
            endTick: startMidiTick + durationMidiTicks,
            velocity: velocity,
            tieStart: note.tieStart,
            tieStop: note.tieStop,
            originalOrder: orderCounter++,
          ),
        );
      }

      measureBaseTick += measureTicksTotal;
    }

    emitMergedNoteSpans(collector: collector, rawSpans: rawSpans);
  }

  static void emitMergedNoteSpans({
    required TrackEventCollector collector,
    required List<NoteSpan> rawSpans,
  }) {
    if (rawSpans.isEmpty) return;

    rawSpans.sort((a, b) {
      final tickCmp = a.startTick.compareTo(b.startTick);
      if (tickCmp != 0) return tickCmp;
      final staffCmp = a.staff.compareTo(b.staff);
      if (staffCmp != 0) return staffCmp;
      final voiceCmp = a.voice.compareTo(b.voice);
      if (voiceCmp != 0) return voiceCmp;
      final pitchCmp = a.midiPitch.compareTo(b.midiPitch);
      if (pitchCmp != 0) return pitchCmp;
      return a.originalOrder.compareTo(b.originalOrder);
    });

    final mergedSpans = <NoteSpan>[];
    final activeTies = <(int staff, int voice, int midiPitch), NoteSpan>{};

    for (final span in rawSpans) {
      final key = (span.staff, span.voice, span.midiPitch);
      final openTie = activeTies[key];

      if (openTie != null) {
        final isContiguous = span.startTick == openTie.endTick;
        final isExplicitOverlapStop =
            span.tieStop &&
            span.startTick >= openTie.startTick &&
            span.startTick <= openTie.endTick;
        if (isContiguous || isExplicitOverlapStop) {
          if (span.endTick > openTie.endTick) {
            openTie.endTick = span.endTick;
          }
          if (!span.tieStart) {
            activeTies.remove(key);
          }
          continue;
        }
        activeTies.remove(key);
      }

      mergedSpans.add(span);
      if (span.tieStart) {
        activeTies[key] = span;
      }
    }

    for (final span in mergedSpans) {
      collector.add(
        absoluteTick: span.startTick,
        priority: MidiEventPriority.noteOn,
        data: [0x90 | span.channel, span.midiPitch, span.velocity],
      );
      collector.add(
        absoluteTick: span.endTick,
        priority: MidiEventPriority.noteOff,
        data: [0x80 | span.channel, span.midiPitch, 0],
      );
    }
  }

  static Uint8List serializeTrackEvents(
    List<MidiEvent> events, {
    int minEndTick = 0,
  }) {
    events.sort((a, b) {
      final tickCmp = a.absoluteTick.compareTo(b.absoluteTick);
      if (tickCmp != 0) return tickCmp;
      final prioCmp = a.priority.value.compareTo(b.priority.value);
      if (prioCmp != 0) return prioCmp;
      return a.originalIndex.compareTo(b.originalIndex);
    });

    final int lastEventTick = events.isNotEmpty ? events.last.absoluteTick : 0;
    final int eotTick = math.max(minEndTick, lastEventTick);
    final allEvents = <MidiEvent>[
      ...events,
      MidiEvent(
        absoluteTick: eotTick,
        priority: MidiEventPriority.endOfTrack,
        originalIndex: events.length,
        data: const [0xFF, 0x2F, 0x00],
      ),
    ];

    final trackBytes = BytesBuilder(copy: false);
    int previousTick = 0;

    for (final event in allEvents) {
      final int deltaTick = math.max(0, event.absoluteTick - previousTick);
      trackBytes.add(encodeVlq(deltaTick));
      trackBytes.add(event.data);
      previousTick = event.absoluteTick;
    }

    return trackBytes.toBytes();
  }

  static Uint8List assembleMidiFile({
    required int format,
    required List<Uint8List> tracks,
    required int targetPpq,
  }) {
    final midiFile = BytesBuilder(copy: false);
    final trackCount = tracks.length;

    midiFile.add([0x4D, 0x54, 0x68, 0x64]);
    midiFile.add([0x00, 0x00, 0x00, 0x06]);
    midiFile.add([(format >> 8) & 0xFF, format & 0xFF]);
    midiFile.add([(trackCount >> 8) & 0xFF, trackCount & 0xFF]);
    midiFile.add([(targetPpq >> 8) & 0xFF, targetPpq & 0xFF]);

    for (final trackData in tracks) {
      midiFile.add([0x4D, 0x54, 0x72, 0x6B]);
      final trackLength = trackData.length;
      midiFile.add([
        (trackLength >> 24) & 0xFF,
        (trackLength >> 16) & 0xFF,
        (trackLength >> 8) & 0xFF,
        trackLength & 0xFF,
      ]);
      midiFile.add(trackData);
    }

    return midiFile.toBytes();
  }

  static int resolveVelocity({
    int? explicitVelocity,
    String? dynamicMarking,
    int fallbackVelocity = defaultNoteVelocity,
  }) {
    if (explicitVelocity != null) {
      return explicitVelocity.clamp(1, 127);
    }
    final mapped = dynamicToMidiVelocity(dynamicMarking);
    if (mapped != null) {
      return mapped;
    }
    return fallbackVelocity.clamp(1, 127);
  }

  static int? dynamicToMidiVelocity(String? marking) {
    if (marking == null) return null;
    final normalized = marking.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    return switch (normalized) {
      'pppp' => 8,
      'ppp' => 16,
      'pp' => 32,
      'p' => 48,
      'mp' => 64,
      'mf' => 80,
      'f' => 96,
      'ff' => 112,
      'fff' || 'ffff' => 127,
      'fp' => 96,
      'sf' || 'sfz' || 'fz' || 'rf' || 'rfz' => 112,
      _ => null,
    };
  }

  static bool isRestNote(HierarchicalNote note) {
    return note.isRest ||
        note.noteName == '--' ||
        note.noteName.toLowerCase() == 'rest' ||
        note.noteName.isEmpty;
  }

  static List<int> encodeVlq(int value) {
    if (value <= 0) return [0];
    final reversed = <int>[value & 0x7F];
    int remaining = value >> 7;
    while (remaining > 0) {
      reversed.add((remaining & 0x7F) | 0x80);
      remaining >>= 7;
    }
    return reversed.reversed.toList();
  }

  static int noteNameToMidiPitch(String rawName) {
    return theory.PitchConverter.noteNameToMidi(rawName);
  }
}
