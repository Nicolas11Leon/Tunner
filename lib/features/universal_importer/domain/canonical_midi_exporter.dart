import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

part 'canonical_midi_exporter_full_song.dart';
part 'canonical_midi_exporter_serialization.dart';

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
class CanonicalMidiExporter
    with _CanonicalMidiFullSongExporter, _CanonicalMidiSerialization {
  /// Pulsos por negra (PPQN - Pulses Per Quarter Note) para partituras legacy v1.
  static const int ppqn = 480;

  /// Relacion de ticks: en Tunner v1 1 negra = 4 ticks -> cada tick equivale a 120 ticks MIDI.
  static const int midiTicksPerTunnerTick = 120;

  /// Velocity MIDI por defecto para notas sin marcacion dinamica ni velocity explicita.
  static const int defaultNoteVelocity = 96;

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
    int staffOffset = 0;
    for (final part in package.instrumentParts) {
      if (part.clef == InstrumentClef.percussion || part.midiChannel == 10) {
        result.add(staffOffset + 1);
      }
      staffOffset += math.max(1, part.score.staffCount);
    }
    for (final measure in package.score.measures) {
      for (final note in measure.notes) {
        if (!_isRestNote(note) && note.isPercussion) {
          result.add(note.staff);
        }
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

    final singleStaff = streams.first.$1;
    final isSinglePercussion =
        (percussionStaves?.contains(singleStaff) ?? false) ||
        score.measures.any(
          (m) => m.notes.any(
            (n) => !_isRestNote(n) && n.staff == singleStaff && n.isPercussion,
          ),
        );

    return _exportSmfFormat0(
      score: score,
      requestedBpm: bpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      programNumber: isSinglePercussion ? 0 : programNumber,
      channel: isSinglePercussion ? 9 : 0,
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

  Uint8List _exportSmfFormat0({
    required HierarchicalScore score,
    required int? requestedBpm,
    required int resolvedBpm,
    required String trackName,
    required int programNumber,
    int channel = 0,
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

    // 2. Program Change configurable en canal destino (0 por defecto, 9 para percusion GM)
    collector.add(
      absoluteTick: 0,
      priority: _MidiEventPriority.programChange,
      data: [0xC0 | (channel & 0x0F), programNumber.clamp(0, 127)],
    );

    // 3. Eventos NoteOn y NoteOff con fusion de ligaduras y velocity dinamica
    _appendScoreNoteEvents(
      collector: collector,
      score: score,
      channel: channel & 0x0F,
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
