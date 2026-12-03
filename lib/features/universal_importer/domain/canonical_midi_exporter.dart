import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

/// Prioridad determinista de eventos MIDI en el mismo tick absoluto.
/// Orden estricto: Meta < ProgramChange < NoteOff < NoteOn < EndOfTrack.
enum _MidiEventPriority {
  meta(0),
  programChange(1),
  noteOff(2),
  noteOn(3),
  endOfTrack(4);

  final int value;
  const _MidiEventPriority(this.value);
}

/// Evento interno para la secuenciacion determinista y estable de bytes MIDI.
class _MidiEvent {
  final int absoluteTick;
  final _MidiEventPriority priority;
  final int originalIndex;
  final List<int> data;

  const _MidiEvent({
    required this.absoluteTick,
    required this.priority,
    required this.originalIndex,
    required this.data,
  });
}

/// Colector secuencial que asigna [originalIndex] para garantizar estabilidad total.
class _TrackEventCollector {
  final List<_MidiEvent> _events = <_MidiEvent>[];

  void add({
    required int absoluteTick,
    required _MidiEventPriority priority,
    required List<int> data,
  }) {
    _events.add(
      _MidiEvent(
        absoluteTick: absoluteTick,
        priority: priority,
        originalIndex: _events.length,
        data: data,
      ),
    );
  }

  List<_MidiEvent> toList() => _events;
}

/// Span temporal de nota antes de la fusion de ligaduras.
class _NoteSpan {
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

  _NoteSpan({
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

/// Serializador canonico en Pure Dart de partituras a archivos Standard MIDI File (SMF Format 0 y Format 1).
/// Produce un [Uint8List] binario reproducible en cualquier DAW o reproductor multimedia,
/// soportando ordenacion estable determinista, fusion de ligaduras, velocity dinamica,
/// modo mayor/menor en meta eventos 0x59, alineacion de End-Of-Track al fin de compas
/// y exportacion completa de [theory.TempoMap].
class CanonicalMidiExporter {
  /// Pulsos por negra (PPQN - Pulses Per Quarter Note) para partituras legacy v1.
  static const int ppqn = 480;

  /// Relacion de ticks: en Tunner v1 1 negra = 4 ticks -> cada tick equivale a 120 ticks MIDI.
  static const int midiTicksPerTunnerTick = 120;

  /// Velocity MIDI por defecto para notas sin marcacion dinamica ni velocity explicita.
  static const int defaultNoteVelocity = 96;

  /// Paso de muestreo en ticks PPQ 960 para segmentos de tempo con curva lineal.
  static const int _linearTempoStepTicks960 = theory.ppq ~/ 4;

  const CanonicalMidiExporter();

  /// Exporta un [SongPackage] a un arreglo binario Standard MIDI File.
  /// Si [programNumber] no se especifica, infiere un programa General MIDI coherente
  /// a partir de las pistas del paquete (por defecto 0 = Acoustic Grand Piano).
  Uint8List exportToMidi(
    SongPackage package, {
    int? programNumber,
    int? format,
    Map<int, int>? staffProgramNumbers,
    Set<int>? percussionStaves,
  }) {
    final resolvedProgram = programNumber ?? _inferGeneralMidiProgram(package);
    final resolvedPercussion =
        percussionStaves ?? _inferPercussionStaves(package);
    return exportScore(
      score: package.score,
      bpm: package.defaultBpm,
      trackName: package.title,
      programNumber: resolvedProgram,
      format: format,
      staffProgramNumbers: staffProgramNumbers,
      percussionStaves: resolvedPercussion,
    );
  }

  static Set<int> _inferPercussionStaves(SongPackage package) {
    final result = <int>{};
    for (int i = 0; i < package.tracks.length; i++) {
      final track = package.tracks[i];
      if (track.isPercussion || track.midiChannel == 10) {
        result.add(i + 1);
      }
    }
    return result;
  }

  /// Exporta un [HierarchicalScore] a bytes Standard MIDI File.
  /// - Cuando la partitura tiene multiples flujos `(staff, voice)`, `staffCount > 1` o `format == 1`,
  ///   emite **SMF Format 1** (pista 0 de tempo/metrica/armadura + 1 pista por `(staff, voice)`).
  /// - En partituras de un solo flujo y `format != 1`, emite **SMF Format 0** (1 pista consolidada).
  /// - Cuando [bpm] es `null`, usa `score.baseBpm` y preserva integramente `score.tempoMap`.
  Uint8List exportScore({
    required HierarchicalScore score,
    int? bpm,
    String trackName = 'Tunner Composition',
    int programNumber = 0,
    int? format,
    Map<int, int>? staffProgramNumbers,
    Set<int>? percussionStaves,
  }) {
    final streamSet = <(int, int)>{};
    for (final measure in score.measures) {
      for (final note in measure.notes) {
        if (!_isRestNote(note)) {
          streamSet.add((note.staff, note.voice));
        }
      }
    }
    if (streamSet.isEmpty) {
      streamSet.add((1, 1));
    }
    final streams = streamSet.toList()
      ..sort((a, b) {
        final staffCmp = a.$1.compareTo(b.$1);
        if (staffCmp != 0) return staffCmp;
        return a.$2.compareTo(b.$2);
      });

    final useFormat1 =
        (format == 1) ||
        (format == null && (streams.length > 1 || score.staffCount > 1));
    final targetPpq =
        score.schemaVersion >= HierarchicalScore.currentSchemaVersion ||
            score.ticksPerQuarter == theory.ppq
        ? theory.ppq
        : ppqn;

    final resolvedBpm = (bpm ?? score.baseBpm).clamp(20, 300);
    final totalScoreMidiTicks = _computeTotalScoreMidiTicks(
      score: score,
      targetPpq: targetPpq,
    );

    if (useFormat1) {
      return _exportSmfFormat1(
        score: score,
        requestedBpm: bpm,
        resolvedBpm: resolvedBpm,
        trackName: trackName,
        defaultProgramNumber: programNumber,
        staffProgramNumbers: staffProgramNumbers,
        percussionStaves: percussionStaves,
        streams: streams,
        targetPpq: targetPpq,
        totalScoreMidiTicks: totalScoreMidiTicks,
      );
    }

    return _exportSmfFormat0(
      score: score,
      requestedBpm: bpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      programNumber: programNumber,
      targetPpq: targetPpq,
      totalScoreMidiTicks: totalScoreMidiTicks,
    );
  }

  /// Exporta un [theory.FullSongScore] a SMF Format 0/1 en resolucion PPQ 960.
  /// Soporta tanto invocacion posicional con [tempoMap]/[keyMap] como invocacion
  /// con nombre (`score`, `bpm`, `trackName`) desde el render offline.
  Uint8List exportFullSong({
    required theory.FullSongScore score,
    int? bpm,
    String? trackName,
    theory.TempoMap? tempoMap,
    theory.KeyMap? keyMap,
    int? format,
  }) {
    if (tempoMap == null && keyMap == null && format == null) {
      return _exportFullSongMultiPart(
        score: score,
        bpm: bpm,
        trackName: trackName,
      );
    }
    return _exportFullSongWithMaps(
      score,
      tempoMap: tempoMap,
      keyMap: keyMap,
      format: format,
    );
  }

  Uint8List _exportFullSongMultiPart({
    required theory.FullSongScore score,
    int? bpm,
    String? trackName,
  }) {
    const int targetPpq = theory.ppq;
    final int safeBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final String resolvedTitle =
        (trackName != null && trackName.trim().isNotEmpty)
        ? trackName.trim()
        : score.metadata.title;

    final tracks = <Uint8List>[];

    // Pista 0: Conductor (Nombre, Tempo, Time Signatures)
    final metaCollector = _TrackEventCollector();
    final titleBytes = utf8.encode(resolvedTitle);
    metaCollector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [0xFF, 0x03, ...encodeVlq(titleBytes.length), ...titleBytes],
    );
    final int usPerBeat = (60000000.0 / safeBpm).round().clamp(1, 0xFFFFFF);
    metaCollector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [
        0xFF,
        0x51,
        0x03,
        (usPerBeat >> 16) & 0xFF,
        (usPerBeat >> 8) & 0xFF,
        usPerBeat & 0xFF,
      ],
    );
    final refMeasures = score.parts.isNotEmpty
        ? score.measuresForPart(score.parts.first)
        : score.measures;
    if (refMeasures.isEmpty) {
      final tsEv = _timeSignatureEvent(0, TimeSignature.commonTime44);
      metaCollector.add(
        absoluteTick: tsEv.tick,
        priority: _MidiEventPriority.meta,
        data: tsEv.data,
      );
    } else {
      int measureBaseTick = 0;
      TimeSignature? prevTs;
      for (final m in refMeasures) {
        final ts = TimeSignature.fromTheory(m.timeSignature);
        if (prevTs == null || ts != prevTs) {
          final tsEv = _timeSignatureEvent(measureBaseTick, ts);
          metaCollector.add(
            absoluteTick: tsEv.tick,
            priority: _MidiEventPriority.meta,
            data: tsEv.data,
          );
          prevTs = ts;
        }
        measureBaseTick += m.timeSignature.totalTicks;
      }
    }
    tracks.add(_serializeTrackEvents(metaCollector.toList()));

    // Pistas 1..N: Una pista por Part
    int melodicChannelIdx = 0;
    for (final part in score.parts) {
      int channel;
      if (part.isPercussion) {
        channel = 9;
      } else {
        channel = melodicChannelIdx % 15;
        if (channel >= 9) channel += 1;
        melodicChannelIdx++;
      }

      final trackCollector = _TrackEventCollector();
      final partNameBytes = utf8.encode(
        part.id.isNotEmpty ? part.id : part.instrumentId,
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.meta,
        data: [
          0xFF,
          0x03,
          ...encodeVlq(partNameBytes.length),
          ...partNameBytes,
        ],
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );

      final measures = score.measuresForPart(part);
      final int transp = part.isPercussion ? 0 : part.transposition.semitones;
      int measureStartTick = 0;
      for (final m in measures) {
        for (final voiceNotes in m.voices.values) {
          int cursor = 0;
          for (final note in voiceNotes) {
            if (note.grace) continue;
            final int noteTicks = note.ticks;
            final int startTick = measureStartTick + cursor;
            final int endTick = startTick + noteTicks;
            cursor += noteTicks;

            final int? rawMidi = note.effectiveMidiPitch;
            if (rawMidi == null) continue;
            final int midiPitch = (rawMidi + transp).clamp(0, 127);
            final int vel = note.velocity.clamp(1, 127);

            trackCollector.add(
              absoluteTick: startTick,
              priority: _MidiEventPriority.noteOn,
              data: [0x90 | channel, midiPitch, vel],
            );
            trackCollector.add(
              absoluteTick: endTick,
              priority: _MidiEventPriority.noteOff,
              data: [0x80 | channel, midiPitch, 0],
            );
          }
        }
        measureStartTick += m.timeSignature.totalTicks;
      }

      tracks.add(_serializeTrackEvents(trackCollector.toList()));
    }
    return _assembleMidiFile(format: 1, tracks: tracks, targetPpq: targetPpq);
  }

  /// Exporta un [theory.FullSongScore] a bytes Standard MIDI File en resolucion canonica PPQ = 960.
  Uint8List _exportFullSongWithMaps(
    theory.FullSongScore song, {
    theory.TempoMap? tempoMap,
    theory.KeyMap? keyMap,
    int? format,
  }) {
    const targetPpq = theory.ppq;
    final initialBpm = song.metadata.initialTempo > 0
        ? song.metadata.initialTempo.clamp(20.0, 300.0)
        : 120.0;
    final effectiveTempoMap =
        tempoMap ?? theory.TempoMap.constant(initialBpm.toDouble());
    final effectiveKeyMap = keyMap ?? theory.KeyMap.constant();
    final trackName = song.metadata.title.isNotEmpty
        ? song.metadata.title
        : 'Tunner Composition';

    int totalScoreMidiTicks = 0;
    for (final measure in song.measures) {
      totalScoreMidiTicks += measure.timeSignature.totalTicks;
    }

    final parts = song.parts.isNotEmpty
        ? song.parts
        : <theory.Part>[
            theory.Part(
              id: 'part_1',
              instrumentId: 'acoustic_grand_piano',
              gmProgram: 0,
              bank: 0,
              channel: 0,
              staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
              transposition: theory.Interval.unison,
              range: theory.Range(
                minPitch: theory.SpelledPitch.fromMidi(0),
                maxPitch: theory.SpelledPitch.fromMidi(127),
              ),
            ),
          ];

    final useFormat1 = (format == 1) || (format == null && parts.length > 1);

    if (!useFormat1) {
      final collector = _TrackEventCollector();
      final part = parts.first;
      final channel = part.channel & 0x0F;
      _appendFullSongMetaEvents(
        collector: collector,
        song: song,
        trackName: trackName,
        tempoMap: effectiveTempoMap,
        keyMap: effectiveKeyMap,
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );
      _appendFullSongNotes(
        collector: collector,
        measures: song.measures,
        channel: channel,
        staff: 1,
      );
      final trackData = _serializeTrackEvents(
        collector.toList(),
        minEndTick: totalScoreMidiTicks,
      );
      return _assembleMidiFile(
        format: 0,
        tracks: [trackData],
        targetPpq: targetPpq,
      );
    }

    final tracks = <Uint8List>[];
    final metaCollector = _TrackEventCollector();
    _appendFullSongMetaEvents(
      collector: metaCollector,
      song: song,
      trackName: trackName,
      tempoMap: effectiveTempoMap,
      keyMap: effectiveKeyMap,
    );
    tracks.add(
      _serializeTrackEvents(
        metaCollector.toList(),
        minEndTick: totalScoreMidiTicks,
      ),
    );

    for (int i = 0; i < parts.length; i++) {
      final part = parts[i];
      final channel = part.channel & 0x0F;
      final collector = _TrackEventCollector();
      final partNameBytes = utf8.encode(
        part.instrumentId.isNotEmpty ? part.instrumentId : part.id,
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.meta,
        data: [
          0xFF,
          0x03,
          ...encodeVlq(partNameBytes.length),
          ...partNameBytes,
        ],
      );
      collector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, part.gmProgram.clamp(0, 127)],
      );
      // En FullSongScore con multiples partes, la primera parte consume todas las voces si no hay filtro por parte.
      if (i == 0) {
        _appendFullSongNotes(
          collector: collector,
          measures: song.measures,
          channel: channel,
          staff: i + 1,
        );
      }
      tracks.add(
        _serializeTrackEvents(
          collector.toList(),
          minEndTick: totalScoreMidiTicks,
        ),
      );
    }

    return _assembleMidiFile(format: 1, tracks: tracks, targetPpq: targetPpq);
  }

  Uint8List _exportSmfFormat0({
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int programNumber,
    required int targetPpq,
    required int totalScoreMidiTicks,
  }) {
    final collector = _TrackEventCollector();

    // 1. Meta Eventos globales (nombre, tempo map, metrica, armadura + modo)
    _appendGlobalMetaEvents(
      collector: collector,
      score: score,
      requestedBpm: requestedBpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      targetPpq: targetPpq,
    );

    // 2. Program Change configurable en Canal 0
    collector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.programChange,
      data: [0xC0, programNumber.clamp(0, 127)],
    );

    // 3. Eventos NoteOn y NoteOff con fusion de ligaduras y velocity dinamica
    _appendScoreNoteEvents(
      collector: collector,
      score: score,
      channel: 0,
      targetPpq: targetPpq,
    );

    final trackData = _serializeTrackEvents(
      collector.toList(),
      minEndTick: totalScoreMidiTicks,
    );
    return _assembleMidiFile(
      format: 0,
      tracks: [trackData],
      targetPpq: targetPpq,
    );
  }

  Uint8List _exportSmfFormat1({
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int defaultProgramNumber,
    required Map<int, int>? staffProgramNumbers,
    Set<int>? percussionStaves,
    required List<(int, int)> streams,
    required int targetPpq,
    required int totalScoreMidiTicks,
  }) {
    final tracks = <Uint8List>[];

    // Pista 0: Conductor / Meta Track (Nombre, TempoMap, Time Signatures, Key Signatures)
    final metaCollector = _TrackEventCollector();
    _appendGlobalMetaEvents(
      collector: metaCollector,
      score: score,
      requestedBpm: requestedBpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      targetPpq: targetPpq,
    );
    tracks.add(
      _serializeTrackEvents(
        metaCollector.toList(),
        minEndTick: totalScoreMidiTicks,
      ),
    );

    // Pistas 1..N: Una pista MTrk por cada flujo (staff, voice)
    int melodicIndex = 0;
    for (int i = 0; i < streams.length; i++) {
      final stream = streams[i];
      final staff = stream.$1;
      final voice = stream.$2;
      final isPercussion = percussionStaves?.contains(staff) ?? false;
      int channel;
      if (isPercussion) {
        // Canal MIDI 10 (0-based 9) reservado para percusión General MIDI.
        channel = 9;
      } else {
        // Evitar canal 9 (percusion GM) en asignacion melodica automatica
        channel = melodicIndex % 15;
        if (channel >= 9) channel += 1;
        melodicIndex++;
      }

      final streamProgram = isPercussion
          ? 0
          : ((staffProgramNumbers != null &&
                    staffProgramNumbers.containsKey(staff))
                ? staffProgramNumbers[staff]!.clamp(0, 127)
                : defaultProgramNumber.clamp(0, 127));

      final trackCollector = _TrackEventCollector();
      final subTrackName = utf8.encode(
        '$trackName - Staff $staff Voice $voice',
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.meta,
        data: [0xFF, 0x03, ...encodeVlq(subTrackName.length), ...subTrackName],
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: _MidiEventPriority.programChange,
        data: [0xC0 | channel, streamProgram],
      );
      _appendScoreNoteEvents(
        collector: trackCollector,
        score: score,
        channel: channel,
        targetPpq: targetPpq,
        filterStaff: staff,
        filterVoice: voice,
      );

      tracks.add(
        _serializeTrackEvents(
          trackCollector.toList(),
          minEndTick: totalScoreMidiTicks,
        ),
      );
    }

    return _assembleMidiFile(format: 1, tracks: tracks, targetPpq: targetPpq);
  }

  int _computeTotalScoreMidiTicks({
    required HierarchicalScore score,
    required int targetPpq,
  }) {
    int total = 0;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      total += (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }
    return total;
  }

  int _measureTicks960(HierarchicalScore score, int measureIndex) {
    final measure = score.measures[measureIndex];
    if (measureIndex == 0 &&
        score.anacrusis != null &&
        score.anacrusis!.isIncompleteMeasure) {
      return score.anacrusis!.durationTicks;
    }
    return measure.timeSignature.totalTicks960;
  }

  void _appendGlobalMetaEvents({
    required _TrackEventCollector collector,
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int targetPpq,
  }) {
    // Nombre de la pista en tick 0 (UTF-8)
    final nameBytes = utf8.encode(trackName);
    collector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [0xFF, 0x03, ...encodeVlq(nameBytes.length), ...nameBytes],
    );

    // TempoMap: preserva score.tempoMap salvo sobrescritura explicita de BPM distinto al inicial
    final scoreTempoMap = score.tempoMap;
    final useScoreTempoMap =
        scoreTempoMap != null &&
        (requestedBpm == null ||
            requestedBpm == score.baseBpm ||
            requestedBpm == scoreTempoMap.events.first.quarterBpm.round());
    final effectiveTempoMap = useScoreTempoMap
        ? scoreTempoMap
        : theory.TempoMap.constant(resolvedBpm.toDouble());

    _appendTempoMapEvents(
      collector: collector,
      tempoMap: effectiveTempoMap,
      targetPpq: targetPpq,
    );

    if (score.measures.isEmpty) {
      _appendMetaEvent(
        collector,
        _timeSignatureEvent(0, TimeSignature.commonTime44),
      );
      if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
        _appendKeyMapEvents(
          collector: collector,
          keyMap: score.keyMap!,
          targetPpq: targetPpq,
        );
      } else {
        _appendMetaEvent(collector, _keySignatureEvent(0, 0, modeByte: 0x00));
      }
      return;
    }

    int measureBaseTick = 0;
    TimeSignature? prevTs;
    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      if (prevTs == null || measure.timeSignature != prevTs) {
        _appendMetaEvent(
          collector,
          _timeSignatureEvent(measureBaseTick, measure.timeSignature),
        );
        prevTs = measure.timeSignature;
      }
      measureBaseTick +=
          (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
    }

    // Armadura y modo (0x59): usa score.keyMap si existe; en caso contrario usa cada compas
    if (score.keyMap != null && score.keyMap!.changes.isNotEmpty) {
      _appendKeyMapEvents(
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
        final modeByte = _keyModeToMidiByte(measure.keyMode);
        if (prevKey == null ||
            clampedFifths != prevKey.$1 ||
            modeByte != prevKey.$2) {
          _appendMetaEvent(
            collector,
            _keySignatureEvent(keyTick, clampedFifths, modeByte: modeByte),
          );
          prevKey = (clampedFifths, modeByte);
        }
        keyTick += (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;
      }
    }
  }

  void _appendFullSongMetaEvents({
    required _TrackEventCollector collector,
    required theory.FullSongScore song,
    required String trackName,
    required theory.TempoMap tempoMap,
    required theory.KeyMap keyMap,
  }) {
    final nameBytes = utf8.encode(trackName);
    collector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.meta,
      data: [0xFF, 0x03, ...encodeVlq(nameBytes.length), ...nameBytes],
    );

    _appendTempoMapEvents(
      collector: collector,
      tempoMap: tempoMap,
      targetPpq: theory.ppq,
    );

    if (song.measures.isEmpty) {
      _appendMetaEvent(
        collector,
        _timeSignatureEvent(0, TimeSignature.commonTime44),
      );
    } else {
      int tick = 0;
      theory.TimeSignature? prevTs;
      for (final measure in song.measures) {
        if (prevTs == null || measure.timeSignature != prevTs) {
          _appendMetaEvent(
            collector,
            _timeSignatureEvent(
              tick,
              TimeSignature.fromTheory(measure.timeSignature),
            ),
          );
          prevTs = measure.timeSignature;
        }
        tick += measure.timeSignature.totalTicks;
      }
    }

    _appendKeyMapEvents(
      collector: collector,
      keyMap: keyMap,
      targetPpq: theory.ppq,
    );
  }

  void _appendTempoMapEvents({
    required _TrackEventCollector collector,
    required theory.TempoMap tempoMap,
    required int targetPpq,
  }) {
    final events = tempoMap.events;
    for (int i = 0; i < events.length; i++) {
      final current = events[i];
      final evTickMidi = (current.tick * targetPpq) ~/ theory.ppq;
      final usPerBeat = current.microsecondsPerQuarter.clamp(1, 0xFFFFFF);
      _appendMetaEvent(collector, _tempoEvent(evTickMidi, usPerBeat));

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
            _appendMetaEvent(collector, _tempoEvent(stepTickMidi, stepUs));
          }
        }
      }
    }
  }

  void _appendKeyMapEvents({
    required _TrackEventCollector collector,
    required theory.KeyMap keyMap,
    required int targetPpq,
  }) {
    (int fifths, int modeByte)? prevKey;
    for (final change in keyMap.changes) {
      final tickMidi = (change.tick * targetPpq) ~/ theory.ppq;
      final fifths = change.fifths.clamp(-7, 7);
      final modeByte = _keyModeToMidiByte(change.mode);
      if (prevKey == null || fifths != prevKey.$1 || modeByte != prevKey.$2) {
        _appendMetaEvent(
          collector,
          _keySignatureEvent(tickMidi, fifths, modeByte: modeByte),
        );
        prevKey = (fifths, modeByte);
      }
    }
  }

  void _appendMetaEvent(
    _TrackEventCollector collector,
    ({int tick, List<int> data}) meta,
  ) {
    collector.add(
      absoluteTick: meta.tick,
      priority: _MidiEventPriority.meta,
      data: meta.data,
    );
  }

  ({int tick, List<int> data}) _tempoEvent(int absoluteTick, int usPerBeat) {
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

  ({int tick, List<int> data}) _timeSignatureEvent(
    int absoluteTick,
    TimeSignature ts,
  ) {
    int denomPower = 2; // 2^2 = 4 (denominador de negras)
    if (ts.denominator == 1) denomPower = 0;
    if (ts.denominator == 2) denomPower = 1;
    if (ts.denominator == 8) denomPower = 3;
    if (ts.denominator == 16) denomPower = 4;
    if (ts.denominator == 32) denomPower = 5;

    return (
      tick: absoluteTick,
      data: [0xFF, 0x58, 0x04, ts.numerator, denomPower, 24, 8],
    );
  }

  ({int tick, List<int> data}) _keySignatureEvent(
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

  static int _keyModeToMidiByte(theory.KeyMode mode) {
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

  void _appendScoreNoteEvents({
    required _TrackEventCollector collector,
    required HierarchicalScore score,
    required int channel,
    required int targetPpq,
    int? filterStaff,
    int? filterVoice,
  }) {
    final rawSpans = <_NoteSpan>[];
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
          (_measureTicks960(score, mIdx) * targetPpq) ~/ theory.ppq;

      for (final note in measure.notes) {
        if (_isRestNote(note)) continue;
        if (filterStaff != null && note.staff != filterStaff) continue;
        if (filterVoice != null && note.voice != filterVoice) continue;

        final midiPitch = noteNameToMidiPitch(note.noteName);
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
          _NoteSpan(
            staff: note.staff,
            voice: note.voice,
            channel: channel,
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

    _emitMergedNoteSpans(collector: collector, rawSpans: rawSpans);
  }

  void _appendFullSongNotes({
    required _TrackEventCollector collector,
    required List<theory.TheoryMeasure> measures,
    required int channel,
    required int staff,
  }) {
    final rawSpans = <_NoteSpan>[];
    int measureBaseTick = 0;
    int orderCounter = 0;

    for (final measure in measures) {
      final sortedVoiceKeys = measure.voices.keys.toList()..sort();
      for (final voiceId in sortedVoiceKeys) {
        int cursorTick = 0;
        for (final note in measure.voices[voiceId]!) {
          if (note.grace) continue;
          final durationTicks = note.ticks;
          if (durationTicks <= 0) continue;

          if (note.pitch != null) {
            final velocity = note.velocity != 64
                ? note.velocity.clamp(1, 127)
                : resolveVelocity(
                    dynamicMarking: note.dynamic,
                    fallbackVelocity: note.velocity,
                  );
            rawSpans.add(
              _NoteSpan(
                staff: staff,
                voice: note.voice,
                channel: channel,
                midiPitch: note.pitch!.midi,
                startTick: measureBaseTick + cursorTick,
                endTick: measureBaseTick + cursorTick + durationTicks,
                velocity: velocity,
                tieStart: note.tie.start,
                tieStop: note.tie.stop,
                originalOrder: orderCounter++,
              ),
            );
          }

          cursorTick += durationTicks;
        }
      }
      measureBaseTick += measure.timeSignature.totalTicks;
    }

    _emitMergedNoteSpans(collector: collector, rawSpans: rawSpans);
  }

  void _emitMergedNoteSpans({
    required _TrackEventCollector collector,
    required List<_NoteSpan> rawSpans,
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

    final mergedSpans = <_NoteSpan>[];
    final activeTies = <(int staff, int voice, int midiPitch), _NoteSpan>{};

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
        priority: _MidiEventPriority.noteOn,
        data: [0x90 | span.channel, span.midiPitch, span.velocity],
      );
      collector.add(
        absoluteTick: span.endTick,
        priority: _MidiEventPriority.noteOff,
        data: [0x80 | span.channel, span.midiPitch, 0],
      );
    }
  }

  Uint8List _serializeTrackEvents(
    List<_MidiEvent> events, {
    int minEndTick = 0,
  }) {
    // Ordenacion determinista y estable: tick -> prioridad (meta < PC < NoteOff < NoteOn) -> originalIndex
    events.sort((a, b) {
      final tickCmp = a.absoluteTick.compareTo(b.absoluteTick);
      if (tickCmp != 0) return tickCmp;
      final prioCmp = a.priority.value.compareTo(b.priority.value);
      if (prioCmp != 0) return prioCmp;
      return a.originalIndex.compareTo(b.originalIndex);
    });

    final int lastEventTick = events.isNotEmpty ? events.last.absoluteTick : 0;
    final int eotTick = math.max(minEndTick, lastEventTick);
    final allEvents = <_MidiEvent>[
      ...events,
      _MidiEvent(
        absoluteTick: eotTick,
        priority: _MidiEventPriority.endOfTrack,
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

  Uint8List _assembleMidiFile({
    required int format,
    required List<Uint8List> tracks,
    required int targetPpq,
  }) {
    final midiFile = BytesBuilder(copy: false);
    final trackCount = tracks.length;

    // MThd Header (14 bytes)
    midiFile.add([0x4D, 0x54, 0x68, 0x64]); // "MThd"
    midiFile.add([0x00, 0x00, 0x00, 0x06]); // Chunk length = 6
    midiFile.add([(format >> 8) & 0xFF, format & 0xFF]); // Format 0 o 1
    midiFile.add([(trackCount >> 8) & 0xFF, trackCount & 0xFF]); // Track count
    midiFile.add([
      (targetPpq >> 8) & 0xFF,
      targetPpq & 0xFF,
    ]); // PPQN (480 v1 o 960 v2)

    for (final trackData in tracks) {
      midiFile.add([0x4D, 0x54, 0x72, 0x6B]); // "MTrk"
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

  /// Resuelve la velocity MIDI [1..127] desde una velocity explicita,
  /// una marcacion dinamica (`pp..ff`) o el valor de respaldo [fallbackVelocity].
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

  /// Mapea marcaciones dinamicas estandar (`pppp`..`ffff`, `sfz`, `fp`) a velocity MIDI [1..127].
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

  static bool _isRestNote(HierarchicalNote note) {
    return note.isRest ||
        note.noteName == '--' ||
        note.noteName.toLowerCase() == 'rest' ||
        note.noteName.isEmpty;
  }

  static int _inferGeneralMidiProgram(SongPackage package) {
    final hints = <String>[
      package.title.toLowerCase(),
      ...package.tracks.map(
        (t) => '${t.title} ${t.instrumentIcon}'.toLowerCase(),
      ),
    ].join(' ');

    if (hints.contains('piano') ||
        hints.contains('teclado') ||
        hints.contains('clave')) {
      return 0;
    }
    if (hints.contains('guitar') || hints.contains('guitarra')) return 24;
    if (hints.contains('bass') || hints.contains('bajo')) return 32;
    if (hints.contains('violin') || hints.contains('violín')) return 40;
    if (hints.contains('cello') || hints.contains('violonchelo')) return 42;
    if (hints.contains('trumpet') || hints.contains('trompeta')) return 56;
    if (hints.contains('sax')) return 65;
    if (hints.contains('flute') || hints.contains('flauta')) return 73;
    return 0; // Acoustic Grand Piano por defecto
  }

  /// Codifica un numero entero a representacion MIDI de longitud variable (VLQ)
  /// de forma segura para compilacion Web (32-bit) y sin bucles `while (true)`.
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

  /// Convierte un nombre de nota musical (ej: "Do4", "Fa#5", "A4", "Bb3")
  /// a numero de nota MIDI estandar [0..127] mediante [theory.PitchConverter].
  /// Lanza [FormatException] ante entradas invalidas sin fallback silencioso a C4.
  static int noteNameToMidiPitch(String rawName) {
    return theory.PitchConverter.noteNameToMidi(rawName);
  }
}
