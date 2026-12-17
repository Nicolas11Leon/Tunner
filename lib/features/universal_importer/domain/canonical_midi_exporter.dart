import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'canonical_midi_exporter_full_song.dart';
import 'canonical_midi_exporter_serialization.dart';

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
  static const int defaultNoteVelocity =
      CanonicalMidiSerialization.defaultNoteVelocity;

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
        if (!CanonicalMidiSerialization.isRestNote(note) && note.isPercussion) {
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
        if (!CanonicalMidiSerialization.isRestNote(note)) {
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
    final totalScoreMidiTicks =
        CanonicalMidiSerialization.computeTotalScoreMidiTicks(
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
            (n) =>
                !CanonicalMidiSerialization.isRestNote(n) &&
                n.staff == singleStaff &&
                n.isPercussion,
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
      return CanonicalMidiFullSongExporter.exportFullSongMultiPart(
        score: score,
        bpm: bpm,
        trackName: trackName,
      );
    }
    return CanonicalMidiFullSongExporter.exportFullSongWithMaps(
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
    final collector = TrackEventCollector();

    CanonicalMidiSerialization.appendGlobalMetaEvents(
      collector: collector,
      score: score,
      requestedBpm: requestedBpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      targetPpq: targetPpq,
    );

    collector.add(
      absoluteTick: 0,
      priority: MidiEventPriority.programChange,
      data: [0xC0 | (channel & 0x0F), programNumber.clamp(0, 127)],
    );

    CanonicalMidiSerialization.appendScoreNoteEvents(
      collector: collector,
      score: score,
      channel: channel & 0x0F,
      targetPpq: targetPpq,
    );

    final trackData = CanonicalMidiSerialization.serializeTrackEvents(
      collector.toList(),
      minEndTick: totalScoreMidiTicks,
    );
    return CanonicalMidiSerialization.assembleMidiFile(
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

    final metaCollector = TrackEventCollector();
    CanonicalMidiSerialization.appendGlobalMetaEvents(
      collector: metaCollector,
      score: score,
      requestedBpm: requestedBpm,
      resolvedBpm: resolvedBpm,
      trackName: trackName,
      targetPpq: targetPpq,
    );
    tracks.add(
      CanonicalMidiSerialization.serializeTrackEvents(
        metaCollector.toList(),
        minEndTick: totalScoreMidiTicks,
      ),
    );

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

      final trackCollector = TrackEventCollector();
      final subTrackName = utf8.encode(
        '$trackName - Staff $staff Voice $voice',
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: MidiEventPriority.meta,
        data: [0xFF, 0x03, ...encodeVlq(subTrackName.length), ...subTrackName],
      );
      trackCollector.add(
        absoluteTick: 0,
        priority: MidiEventPriority.programChange,
        data: [0xC0 | channel, streamProgram],
      );
      CanonicalMidiSerialization.appendScoreNoteEvents(
        collector: trackCollector,
        score: score,
        channel: channel,
        targetPpq: targetPpq,
        filterStaff: staff,
        filterVoice: voice,
      );

      tracks.add(
        CanonicalMidiSerialization.serializeTrackEvents(
          trackCollector.toList(),
          minEndTick: totalScoreMidiTicks,
        ),
      );
    }

    return CanonicalMidiSerialization.assembleMidiFile(
      format: 1,
      tracks: tracks,
      targetPpq: targetPpq,
    );
  }

  /// Resuelve la velocity MIDI [1..127] desde una velocity explicita,
  /// una marcacion dinamica (`pp..ff`) o el valor de respaldo [fallbackVelocity].
  static int resolveVelocity({
    int? explicitVelocity,
    String? dynamicMarking,
    int fallbackVelocity = defaultNoteVelocity,
  }) => CanonicalMidiSerialization.resolveVelocity(
    explicitVelocity: explicitVelocity,
    dynamicMarking: dynamicMarking,
    fallbackVelocity: fallbackVelocity,
  );

  /// Mapea marcaciones dinamicas estandar (`pppp`..`ffff`, `sfz`, `fp`) a velocity MIDI [1..127].
  static int? dynamicToMidiVelocity(String? marking) =>
      CanonicalMidiSerialization.dynamicToMidiVelocity(marking);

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
    return 0;
  }

  /// Codifica un numero entero a representacion MIDI de longitud variable (VLQ)
  /// de forma segura para compilacion Web (32-bit) y sin bucles `while (true)`.
  static List<int> encodeVlq(int value) =>
      CanonicalMidiSerialization.encodeVlq(value);

  /// Convierte un nombre de nota musical (ej: "Do4", "Fa#5", "A4", "Bb3")
  /// a numero de nota MIDI estandar [0..127] mediante [theory.PitchConverter].
  /// Lanza [FormatException] ante entradas invalidas sin fallback silencioso a C4.
  static int noteNameToMidiPitch(String rawName) =>
      CanonicalMidiSerialization.noteNameToMidiPitch(rawName);
}
