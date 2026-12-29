import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/midi_multitrack_models.dart';
import '../domain/midi_quantizer_960.dart';
import '../domain/parsed_score_result_entity.dart';

part 'midi_score_parser_track_decoder.dart';
part 'midi_score_parser_score_assembler.dart';

const int _midiPercussionChannel = 9;
const int _midiFallbackSourcePpq = 480;
const int _midiMaxMeasuresCap = 8192;

/// Decodificador binario en Dart puro para archivos Standard MIDI File (.mid / .midi).
/// Soporta SMF Format 0 y Format 1, TempoMap completo (0x51), armaduras (0x59),
/// emparejamiento FIFO por (pista, canal, pitch), partes independientes con aislamiento
/// de percusion GM en canal 9, division de notas en barra de compas con ligaduras,
/// cuantizacion PPQ 960 con tresillos, decodificacion UTF-8 segura y rango MIDI 0..127.
class MidiScoreParser
    with _MidiScoreTrackDecoder, _MidiScoreScoreAssembler
    implements IScoreParserService {
  const MidiScoreParser();

  @override
  bool canParse(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.mid') || lower.endsWith('.midi')) {
      return true;
    }
    // Deteccion por firma magica MIDI: "MThd" (0x4D, 0x54, 0x68, 0x64)
    if (bytes.length >= 4) {
      return bytes[0] == 0x4D &&
          bytes[1] == 0x54 &&
          bytes[2] == 0x68 &&
          bytes[3] == 0x64;
    }
    return false;
  }

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (bytes.length < 14) {
      throw const FormatException(
        'El archivo MIDI es demasiado corto o esta corrupto.',
      );
    }

    final byteData = ByteData.sublistView(bytes);
    final magic = String.fromCharCodes(bytes.sublist(0, 4));
    if (magic != 'MThd') {
      throw const FormatException(
        'Cabecera MThd no encontrada. Archivo MIDI no valido.',
      );
    }

    final headerLength = byteData.getUint32(4);
    final numTracks = byteData.getUint16(10);
    final rawDivision = byteData.getUint16(12);

    // PPQ protegido contra division cero o codificacion SMPTE (bit 15 = 1).
    final sourcePpq = ((rawDivision & 0x8000) == 0 && rawDivision > 0)
        ? rawDivision
        : _midiFallbackSourcePpq;

    final songTitle = _deriveSongTitle(fileName);
    final parsedChunks = _parseAllTrackChunks(
      bytes: bytes,
      byteData: byteData,
      startOffset: 8 + headerLength,
      numTracks: numTracks,
      sourcePpq: sourcePpq,
    );

    final tempoMap = _buildTempoMap(parsedChunks.tempoEvents);
    final keyMap = _buildKeyMap(parsedChunks.keyChanges);
    final initialBpm = tempoMap.quarterBpmAtTick(0).round().clamp(20, 300);

    final groupedStreams = _groupStreamsByTrackAndChannel(
      rawNotes: parsedChunks.rawNotes,
      trackMeta: parsedChunks.trackMeta,
    );

    // Determinar fin maximo en PPQ 960 tras cuantizar para construir la linea de compases.
    final quantizedByStream =
        <
          (int trackIndex, int channel),
          List<({int start960, int end960, _RawMidiNote raw})>
        >{};
    var maxEnd960 = 0;

    for (final entry in groupedStreams.entries) {
      final list = <({int start960, int end960, _RawMidiNote raw})>[];
      for (final raw in entry.value.notes) {
        final span = MidiQuantizer960.quantizeSpan960(
          rawStartMidiTick: raw.startTick,
          rawDurationMidiTicks: raw.durationTicks,
          sourcePpq: sourcePpq,
        );
        if (span.end960 > maxEnd960) {
          maxEnd960 = span.end960;
        }
        list.add((start960: span.start960, end960: span.end960, raw: raw));
      }
      list.sort((a, b) {
        final startCmp = a.start960.compareTo(b.start960);
        if (startCmp != 0) return startCmp;
        return a.raw.pitch.compareTo(b.raw.pitch);
      });
      quantizedByStream[entry.key] = list;
    }

    final measureWindows = _buildMeasureWindows(
      timeSigChanges: parsedChunks.timeSigChanges,
      keyMap: keyMap,
      maxEndTick960: maxEnd960,
    );

    final melodicLayout = _assignMelodicStaffAndVoice(
      groupedStreams: groupedStreams,
    );

    final midiParts = <MidiImportedPart>[];
    final theoryParts = <theory.Part>[];
    final audioTracks = <AudioTrack>[];
    final instrumentParts = <InstrumentPartEntity>[];
    final stemScores = <String, HierarchicalScore>{};

    // La percusión va detrás de los pentagramas melódicos, uno por parte.
    final melodicStaffCount = melodicLayout.values.fold<int>(
      0,
      (count, layout) => math.max(count, layout.staff),
    );
    var percussionSeq = 0;

    var melodicSeq = 0;
    for (final entry in groupedStreams.entries) {
      final key = entry.key;
      final stream = entry.value;
      final isPercussion = key.$2 == _midiPercussionChannel;
      final layout = melodicLayout[key];
      final staff = isPercussion ? 1 : (layout?.staff ?? 1);
      final voice = isPercussion ? 1 : (layout?.voice ?? (++melodicSeq));

      final spans = quantizedByStream[key] ?? const [];
      final partNotes = _splitSpansAcrossMeasures(
        spans: spans,
        windows: measureWindows,
        keyMap: keyMap,
        isPercussion: isPercussion,
        lyricsByTick960: stream.lyricsByTick960,
      );

      final partId = isPercussion
          ? 'midi_perc_t${key.$1}_c${key.$2}'
          : 'midi_part_t${key.$1}_c${key.$2}';
      final partName = _resolvePartName(
        trackTitle: stream.title,
        instrumentName: stream.instrumentName,
        trackIndex: key.$1,
        channel: key.$2,
        isPercussion: isPercussion,
        hasMultipleChannelsOnTrack: stream.hasMultipleChannelsOnTrack,
      );

      final theoryPart = _buildTheoryPart(
        id: partId,
        name: partName,
        gmProgram: stream.gmProgram,
        bank: stream.bank,
        channel: key.$2,
        isPercussion: isPercussion,
        notes: partNotes,
      );

      final partScore960 = HierarchicalScore(
        title: partName,
        baseBpm: initialBpm,
        staffCount: 1,
        schemaVersion: HierarchicalScore.currentSchemaVersion,
        ticksPerQuarter: theory.ppq,
        tempoMap: tempoMap,
        keyMap: keyMap,
        measures: _buildHierarchicalMeasures(
          windows: measureWindows,
          notes: partNotes,
          staffSelector: (_) => 1,
          voiceSelector: (_) => 1,
          ticksPerQuarter: theory.ppq,
        ),
      );

      midiParts.add(
        MidiImportedPart(
          part: theoryPart,
          name: partName,
          trackIndex: key.$1,
          channel: key.$2,
          gmProgram: stream.gmProgram,
          bank: stream.bank,
          isPercussion: isPercussion,
          staff: staff,
          voice: voice,
          notes: partNotes,
          score960: partScore960,
        ),
      );
      theoryParts.add(theoryPart);
      audioTracks.add(
        AudioTrack(
          id: partId,
          title: partName,
          instrumentIcon: isPercussion
              ? 'drums'
              : _inferInstrumentIcon(stream.gmProgram, key.$1),
          volume: 0.85,
          midiChannel: key.$2 + 1,
          isPercussion: isPercussion,
          scoreStaff: isPercussion
              ? melodicStaffCount + (++percussionSeq)
              : staff,
          scoreVoice:
              !isPercussion &&
                  melodicLayout.values.where((l) => l.staff == staff).length > 1
              ? voice
              : null,
        ),
      );
      instrumentParts.add(
        InstrumentPartEntity(
          partId: partId,
          instrumentId: isPercussion ? 'drums' : partId,
          instrumentName: partName,
          partName: partName,
          midiChannel: key.$2 + 1,
          midiBank: isPercussion ? 128 : stream.bank,
          midiProgram: stream.gmProgram,
          clef: isPercussion
              ? InstrumentClef.percussion
              : (theoryPart.staves.first.clef == theory.ClefType.bass
                    ? InstrumentClef.bass
                    : InstrumentClef.treble),
          transpositionSemitones: 0,
          role: isPercussion
              ? EnsembleVoiceRole.fullPolyphonic
              : (staff == 1
                    ? EnsembleVoiceRole.sopranoLead
                    : EnsembleVoiceRole.bassLine),
          score: partScore960,
        ),
      );
      stemScores[partId] = partScore960;
    }

    // Construir partituras consolidadas (PPQ 960 canonica y proyeccion retrocompatible 1/16).
    final melodicParts = midiParts.where((p) => !p.isPercussion).toList();
    final percussionParts = midiParts.where((p) => p.isPercussion).toList();
    final totalStaffCount = math.max(
      1,
      melodicStaffCount + percussionParts.length,
    );

    final allScoreNotes = <_PositionedPartNote>[];
    for (final part in melodicParts) {
      for (final note in part.notes) {
        allScoreNotes.add(
          _PositionedPartNote(note: note, staff: part.staff, voice: part.voice),
        );
      }
    }
    for (int i = 0; i < percussionParts.length; i++) {
      final part = percussionParts[i];
      final percStaff = melodicStaffCount + i + 1; // El de su AudioTrack.
      for (final note in part.notes) {
        allScoreNotes.add(
          _PositionedPartNote(note: note, staff: percStaff, voice: 1),
        );
      }
    }

    final ppq960Measures = _buildHierarchicalMeasuresFromPositioned(
      windows: measureWindows,
      notes: allScoreNotes,
      ticksPerQuarter: theory.ppq,
    );
    final ppq960Score = HierarchicalScore(
      title: songTitle,
      baseBpm: initialBpm,
      measures: ppq960Measures,
      staffCount: totalStaffCount,
      schemaVersion: HierarchicalScore.currentSchemaVersion,
      ticksPerQuarter: theory.ppq,
      tempoMap: tempoMap,
      keyMap: keyMap,
    );

    final legacyMeasures = _buildHierarchicalMeasuresFromPositioned(
      windows: measureWindows,
      notes: allScoreNotes,
      ticksPerQuarter: theory.legacyTicksPerQuarter,
    );
    final legacyScore = HierarchicalScore(
      title: songTitle,
      baseBpm: initialBpm,
      measures: legacyMeasures,
      staffCount: totalStaffCount,
      schemaVersion: HierarchicalScore.legacySchemaVersion,
      ticksPerQuarter: theory.legacyTicksPerQuarter,
      tempoMap: tempoMap,
      keyMap: keyMap,
    );

    final fullSongScore = _buildFullSongScore(
      title: songTitle,
      composer: parsedChunks.copyright.isNotEmpty
          ? parsedChunks.copyright
          : 'Secuencia MIDI',
      initialBpm: initialBpm.toDouble(),
      parts: theoryParts,
      midiParts: midiParts,
      windows: measureWindows,
    );

    final fallbackTracks = parsedChunks.trackMeta.isNotEmpty
        ? [
            for (final meta in parsedChunks.trackMeta)
              AudioTrack(
                id: 'midi_track_${meta.trackIndex}',
                title: meta.title.isNotEmpty
                    ? meta.title
                    : 'Pista ${meta.trackIndex + 1}',
                instrumentIcon: meta.trackIndex == 0 ? 'music_note' : 'piano',
                volume: 0.85,
              ),
          ]
        : const [
            AudioTrack(
              id: 'main',
              title: 'Pista MIDI',
              instrumentIcon: 'music_note',
              volume: 0.9,
            ),
          ];

    final requiresPpq960 =
        measureWindows.any(
          (w) => w.durationTicks960 % theory.legacyTickToPpq960Factor != 0,
        ) ||
        allScoreNotes.any(
          (n) =>
              n.note.startTick960 % theory.legacyTickToPpq960Factor != 0 ||
              n.note.durationTicks960 % theory.legacyTickToPpq960Factor != 0,
        );
    final packageScore = requiresPpq960 ? ppq960Score : legacyScore;

    final songPackage = SongPackage(
      id: 'midi_${DateTime.now().millisecondsSinceEpoch}',
      title: songTitle,
      composer: parsedChunks.copyright.isNotEmpty
          ? parsedChunks.copyright
          : 'Secuencia MIDI',
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: initialBpm,
      score: packageScore,
      tracks: audioTracks.isNotEmpty ? audioTracks : fallbackTracks,
      stemScores: stemScores,
      instrumentParts: instrumentParts,
    );

    return ParsedScoreResult(
      package: songPackage,
      format: 'MIDI',
      totalMeasures: packageScore.measures.length,
      totalNotes: parsedChunks.rawNotes.length,
      warnings: List<String>.unmodifiable(parsedChunks.warnings),
      fullSongScore: fullSongScore,
      ppq960Score: ppq960Score,
      midiParts: List<MidiImportedPart>.unmodifiable(midiParts),
    );
  }
}

class _ActiveMidiNote {
  final int startTick;
  final int velocity;
  final int channel;

  const _ActiveMidiNote({
    required this.startTick,
    required this.velocity,
    required this.channel,
  });
}

class _RawMidiNote {
  final int pitch;
  final int startTick;
  final int durationTicks;
  final int trackIndex;
  final int channel;
  final int velocity;

  const _RawMidiNote({
    required this.pitch,
    required this.startTick,
    required this.durationTicks,
    required this.trackIndex,
    required this.channel,
    required this.velocity,
  });
}

class _TimeSigChange {
  final int tick960;
  final TimeSignature timeSignature;

  const _TimeSigChange({required this.tick960, required this.timeSignature});
}

class _TrackMeta {
  final int trackIndex;
  final String title;
  final String instrumentName;
  final Map<int, int> programByChannel;
  final Map<int, int> bankMsbByChannel;
  final Map<int, int> bankLsbByChannel;
  final Map<int, String> lyricsByTick960;

  const _TrackMeta({
    required this.trackIndex,
    required this.title,
    required this.instrumentName,
    required this.programByChannel,
    required this.bankMsbByChannel,
    required this.bankLsbByChannel,
    required this.lyricsByTick960,
  });
}

class _ParsedTracksBundle {
  final List<_RawMidiNote> rawNotes;
  final List<theory.TempoEvent> tempoEvents;
  final List<_TimeSigChange> timeSigChanges;
  final List<theory.KeyChange> keyChanges;
  final List<_TrackMeta> trackMeta;
  final List<String> warnings;
  final String copyright;

  const _ParsedTracksBundle({
    required this.rawNotes,
    required this.tempoEvents,
    required this.timeSigChanges,
    required this.keyChanges,
    required this.trackMeta,
    required this.warnings,
    required this.copyright,
  });
}

class _TrackChannelStream {
  final int trackIndex;
  final int channel;
  final String title;
  final String instrumentName;
  final int gmProgram;
  final int bank;
  final bool hasMultipleChannelsOnTrack;
  final Map<int, String> lyricsByTick960;
  final List<_RawMidiNote> notes;

  const _TrackChannelStream({
    required this.trackIndex,
    required this.channel,
    required this.title,
    required this.instrumentName,
    required this.gmProgram,
    required this.bank,
    required this.hasMultipleChannelsOnTrack,
    required this.lyricsByTick960,
    required this.notes,
  });
}

class _MeasureWindow960 {
  final int index;
  final int startTick960;
  final int endTick960;
  final int durationTicks960;
  final int durationTicks16;
  final TimeSignature timeSignature;
  final int keySignatureFifths;

  const _MeasureWindow960({
    required this.index,
    required this.startTick960,
    required this.endTick960,
    required this.durationTicks960,
    required this.durationTicks16,
    required this.timeSignature,
    required this.keySignatureFifths,
  });
}

class _PositionedPartNote {
  final MidiImportedNote note;
  final int staff;
  final int voice;

  const _PositionedPartNote({
    required this.note,
    required this.staff,
    required this.voice,
  });
}

class _VlqResult {
  final int value;
  final int nextOffset;

  const _VlqResult(this.value, this.nextOffset);
}
