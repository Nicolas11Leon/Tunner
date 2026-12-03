import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/midi_multitrack_models.dart';
import '../domain/midi_quantizer_960.dart';
import '../domain/parsed_score_result_entity.dart';

/// Decodificador binario en Dart puro para archivos Standard MIDI File (.mid / .midi).
/// Soporta SMF Format 0 y Format 1, TempoMap completo (0x51), armaduras (0x59),
/// emparejamiento FIFO por (pista, canal, pitch), partes independientes con aislamiento
/// de percusion GM en canal 9, division de notas en barra de compas con ligaduras,
/// cuantizacion PPQ 960 con tresillos, decodificacion UTF-8 segura y rango MIDI 0..127.
class MidiScoreParser implements IScoreParserService {
  static const int _percussionChannel = 9;
  static const int _fallbackSourcePpq = 480;
  static const int _maxMeasuresCap = 8192;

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
        : _fallbackSourcePpq;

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
    final stemScores = <String, HierarchicalScore>{};

    var melodicSeq = 0;
    for (final entry in groupedStreams.entries) {
      final key = entry.key;
      final stream = entry.value;
      final isPercussion = key.$2 == _percussionChannel;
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
          notes: isPercussion ? const [] : partNotes,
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
        ),
      );
      stemScores[partId] = partScore960;
    }

    // Construir partituras consolidadas (PPQ 960 canonica y proyeccion retrocompatible 1/16).
    final melodicParts = midiParts.where((p) => !p.isPercussion).toList();
    final melodicStaffCount = melodicParts.isEmpty
        ? 1
        : melodicParts.map((p) => p.staff).reduce(math.max);

    final allMelodicNotes = <_PositionedPartNote>[];
    for (final part in melodicParts) {
      for (final note in part.notes) {
        allMelodicNotes.add(
          _PositionedPartNote(note: note, staff: part.staff, voice: part.voice),
        );
      }
    }

    final ppq960Measures = _buildHierarchicalMeasuresFromPositioned(
      windows: measureWindows,
      notes: allMelodicNotes,
      ticksPerQuarter: theory.ppq,
    );
    final ppq960Score = HierarchicalScore(
      title: songTitle,
      baseBpm: initialBpm,
      measures: ppq960Measures,
      staffCount: melodicStaffCount,
      schemaVersion: HierarchicalScore.currentSchemaVersion,
      ticksPerQuarter: theory.ppq,
      tempoMap: tempoMap,
      keyMap: keyMap,
    );

    final legacyMeasures = _buildHierarchicalMeasuresFromPositioned(
      windows: measureWindows,
      notes: allMelodicNotes,
      ticksPerQuarter: theory.legacyTicksPerQuarter,
    );
    final legacyScore = HierarchicalScore(
      title: songTitle,
      baseBpm: initialBpm,
      measures: legacyMeasures,
      staffCount: melodicStaffCount,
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

    final songPackage = SongPackage(
      id: 'midi_${DateTime.now().millisecondsSinceEpoch}',
      title: songTitle,
      composer: parsedChunks.copyright.isNotEmpty
          ? parsedChunks.copyright
          : 'Secuencia MIDI',
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: initialBpm,
      score: legacyScore,
      tracks: audioTracks.isNotEmpty ? audioTracks : fallbackTracks,
      stemScores: stemScores,
    );

    return ParsedScoreResult(
      package: songPackage,
      format: 'MIDI',
      totalMeasures: legacyMeasures.length,
      totalNotes: parsedChunks.rawNotes.length,
      warnings: List<String>.unmodifiable(parsedChunks.warnings),
      fullSongScore: fullSongScore,
      ppq960Score: ppq960Score,
      midiParts: List<MidiImportedPart>.unmodifiable(midiParts),
    );
  }

  _ParsedTracksBundle _parseAllTrackChunks({
    required Uint8List bytes,
    required ByteData byteData,
    required int startOffset,
    required int numTracks,
    required int sourcePpq,
  }) {
    var offset = startOffset;
    final rawNotes = <_RawMidiNote>[];
    final tempoEvents = <theory.TempoEvent>[];
    final timeSigChanges = <_TimeSigChange>[];
    final keyChanges = <theory.KeyChange>[];
    final trackMeta = <_TrackMeta>[];
    final warnings = <String>[];
    var copyright = '';

    for (int t = 0; t < numTracks && offset + 8 <= bytes.length; t++) {
      final trackMagic = String.fromCharCodes(
        bytes.sublist(offset, offset + 4),
      );
      final trackLength = byteData.getUint32(offset + 4);
      offset += 8;

      if (trackMagic != 'MTrk') {
        offset = (offset + trackLength).clamp(0, bytes.length);
        continue;
      }

      final trackEnd = (offset + trackLength).clamp(0, bytes.length);
      var cursor = offset;
      var absoluteTicks = 0;
      var runningStatus = 0;

      // Cola FIFO indexada por (canal, pitch) dentro de la pista actual.
      final activeNotes = <(int, int), Queue<_ActiveMidiNote>>{};
      final programByChannel = <int, int>{};
      final bankMsbByChannel = <int, int>{};
      final bankLsbByChannel = <int, int>{};
      final lyricsByTick960 = <int, String>{};
      var trackTitle = '';
      var instrumentName = '';
      var seenEndOfTrack = false;

      while (cursor < trackEnd && !seenEndOfTrack) {
        final delta = _readVariableLength(bytes, cursor);
        absoluteTicks += delta.value;
        cursor = delta.nextOffset;

        if (cursor >= trackEnd) break;

        var status = bytes[cursor];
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
          final len = _readVariableLength(bytes, cursor);
          cursor = len.nextOffset;

          final dataEnd = (cursor + len.value).clamp(0, trackEnd);
          final metaBytes = bytes.sublist(cursor, dataEnd);
          cursor = dataEnd;

          if (metaType == 0x2F) {
            seenEndOfTrack = true;
          } else if (metaType == 0x02) {
            final decoded = _decodeUtf8Text(metaBytes);
            if (decoded.isNotEmpty && copyright.isEmpty) {
              copyright = decoded;
            }
          } else if (metaType == 0x03) {
            final decoded = _decodeUtf8Text(metaBytes);
            if (decoded.isNotEmpty) {
              trackTitle = decoded;
            }
          } else if (metaType == 0x04) {
            final decoded = _decodeUtf8Text(metaBytes);
            if (decoded.isNotEmpty) {
              instrumentName = decoded;
            }
          } else if (metaType == 0x05) {
            final decoded = _decodeUtf8Text(metaBytes);
            if (decoded.isNotEmpty) {
              final tick960 = MidiQuantizer960.midiTickTo960(
                absoluteTicks,
                sourcePpq,
              );
              lyricsByTick960[tick960] = decoded;
            }
          } else if (metaType == 0x51 && metaBytes.length >= 3) {
            final microsecs =
                (metaBytes[0] << 16) | (metaBytes[1] << 8) | metaBytes[2];
            if (microsecs > 0) {
              final tick960 = MidiQuantizer960.midiTickTo960(
                absoluteTicks,
                sourcePpq,
              );
              final bpmVal = theory.TempoMap.bpmFromMicrosecondsPerQuarter(
                microsecs,
              );
              tempoEvents.add(theory.TempoEvent(tick: tick960, bpm: bpmVal));
            }
          } else if (metaType == 0x58 && metaBytes.length >= 2) {
            final ts = _parseTimeSignatureMeta(metaBytes[0], metaBytes[1]);
            if (ts != null) {
              final tick960 = MidiQuantizer960.midiTickTo960(
                absoluteTicks,
                sourcePpq,
              );
              timeSigChanges.add(
                _TimeSigChange(tick960: tick960, timeSignature: ts),
              );
            }
          } else if (metaType == 0x59 && metaBytes.length >= 2) {
            final rawSf = metaBytes[0];
            final signedSf = (rawSf >= 128 ? rawSf - 256 : rawSf).clamp(-7, 7);
            final mode = metaBytes[1] == 1
                ? theory.KeyMode.minor
                : theory.KeyMode.major;
            final tick960 = MidiQuantizer960.midiTickTo960(
              absoluteTicks,
              sourcePpq,
            );
            keyChanges.add(
              theory.KeyChange(tick: tick960, fifths: signedSf, mode: mode),
            );
          }
          continue;
        }

        if (status == 0xF0 || status == 0xF7) {
          final len = _readVariableLength(bytes, cursor);
          cursor = (len.nextOffset + len.value).clamp(0, trackEnd);
          continue;
        }

        final eventType = status & 0xF0;
        final channel = status & 0x0F;

        if (eventType == 0x90 || eventType == 0x80) {
          if (cursor + 1 >= trackEnd) break;
          final pitch = bytes[cursor++].clamp(
            theory.SpelledPitch.minMidi,
            theory.SpelledPitch.maxMidi,
          );
          final velocity = bytes[cursor++];
          final isNoteOn = eventType == 0x90 && velocity > 0;
          final noteKey = (channel, pitch);

          if (isNoteOn) {
            activeNotes
                .putIfAbsent(noteKey, Queue<_ActiveMidiNote>.new)
                .addLast(
                  _ActiveMidiNote(
                    startTick: absoluteTicks,
                    velocity: velocity,
                    channel: channel,
                  ),
                );
          } else {
            final queue = activeNotes[noteKey];
            if (queue != null && queue.isNotEmpty) {
              final started = queue.removeFirst();
              if (absoluteTicks > started.startTick) {
                rawNotes.add(
                  _RawMidiNote(
                    pitch: pitch,
                    startTick: started.startTick,
                    durationTicks: absoluteTicks - started.startTick,
                    trackIndex: t,
                    channel: channel,
                    velocity: started.velocity,
                  ),
                );
              }
            }
          }
        } else if (eventType == 0xC0) {
          if (cursor < trackEnd) {
            programByChannel[channel] = bytes[cursor++] & 0x7F;
          }
        } else if (eventType == 0xD0) {
          if (cursor < trackEnd) cursor++;
        } else if (eventType == 0xB0) {
          if (cursor + 1 >= trackEnd) break;
          final cc = bytes[cursor++];
          final val = bytes[cursor++] & 0x7F;
          if (cc == 0) {
            bankMsbByChannel[channel] = val;
          } else if (cc == 32) {
            bankLsbByChannel[channel] = val;
          }
        } else if (eventType == 0xA0 || eventType == 0xE0) {
          if (cursor + 1 >= trackEnd) break;
          cursor += 2;
        }
      }

      // Cerrar de forma segura cualquier NoteOn sin NoteOff al fin de pista.
      for (final entry in activeNotes.entries) {
        final queue = entry.value;
        final pitch = entry.key.$2;
        while (queue.isNotEmpty) {
          final unclosed = queue.removeFirst();
          if (absoluteTicks > unclosed.startTick) {
            rawNotes.add(
              _RawMidiNote(
                pitch: pitch,
                startTick: unclosed.startTick,
                durationTicks: absoluteTicks - unclosed.startTick,
                trackIndex: t,
                channel: unclosed.channel,
                velocity: unclosed.velocity,
              ),
            );
            warnings.add(
              'Nota MIDI $pitch en pista $t canal ${unclosed.channel} sin NoteOff cerrada en fin de pista ($absoluteTicks).',
            );
          } else {
            warnings.add(
              'Nota MIDI $pitch en pista $t canal ${unclosed.channel} sin NoteOff y duracion nula descartada.',
            );
          }
        }
      }

      trackMeta.add(
        _TrackMeta(
          trackIndex: t,
          title: trackTitle,
          instrumentName: instrumentName,
          programByChannel: programByChannel,
          bankMsbByChannel: bankMsbByChannel,
          bankLsbByChannel: bankLsbByChannel,
          lyricsByTick960: lyricsByTick960,
        ),
      );

      offset = trackEnd;
    }

    return _ParsedTracksBundle(
      rawNotes: rawNotes,
      tempoEvents: tempoEvents,
      timeSigChanges: timeSigChanges,
      keyChanges: keyChanges,
      trackMeta: trackMeta,
      warnings: warnings,
      copyright: copyright,
    );
  }

  static _VlqResult _readVariableLength(Uint8List bytes, int offset) {
    var value = 0;
    var cursor = offset;
    for (int i = 0; i < 4 && cursor < bytes.length; i++) {
      final b = bytes[cursor++];
      value = (value << 7) | (b & 0x7F);
      if ((b & 0x80) == 0) break;
    }
    return _VlqResult(value, cursor);
  }

  static String _decodeUtf8Text(List<int> rawBytes) {
    if (rawBytes.isEmpty) return '';
    final cleaned = rawBytes.where((b) => b != 0).toList(growable: false);
    if (cleaned.isEmpty) return '';
    return utf8.decode(cleaned, allowMalformed: true).trim();
  }

  static String _deriveSongTitle(String fileName) {
    final stripped = fileName.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    return stripped.isEmpty ? 'Secuencia MIDI' : stripped;
  }

  static TimeSignature? _parseTimeSignatureMeta(int num, int denShift) {
    if (num <= 0 || denShift > 5) return null;
    final den = 1 << denShift;
    if (num == 4 && den == 4) return TimeSignature.commonTime44;
    if (num == 3 && den == 4) return TimeSignature.waltzTime34;
    if (num == 2 && den == 4) return TimeSignature.marchTime24;
    if (num == 6 && den == 8) return TimeSignature.compoundTime68;
    if (num == 9 && den == 8) return TimeSignature.compoundTime98;
    if (num == 12 && den == 8) return TimeSignature.compoundTime128;
    if (num == 5 && den == 4) return TimeSignature.complexTime54;
    return TimeSignature(num, den);
  }

  static theory.TempoMap _buildTempoMap(List<theory.TempoEvent> events) {
    if (events.isEmpty) {
      return theory.TempoMap.constant(120.0);
    }
    final sorted = List<theory.TempoEvent>.from(events)
      ..sort((a, b) => a.tick.compareTo(b.tick));
    return theory.TempoMap.fromEvents(sorted, defaultBpm: sorted.first.bpm);
  }

  static theory.KeyMap _buildKeyMap(List<theory.KeyChange> changes) {
    if (changes.isEmpty) {
      return theory.KeyMap.constant();
    }
    return theory.KeyMap.fromChanges(changes);
  }

  static Map<(int, int), _TrackChannelStream> _groupStreamsByTrackAndChannel({
    required List<_RawMidiNote> rawNotes,
    required List<_TrackMeta> trackMeta,
  }) {
    final metaByTrack = <int, _TrackMeta>{
      for (final meta in trackMeta) meta.trackIndex: meta,
    };
    final notesByStream = <(int, int), List<_RawMidiNote>>{};
    final channelsByTrack = <int, Set<int>>{};

    for (final note in rawNotes) {
      final key = (note.trackIndex, note.channel);
      notesByStream.putIfAbsent(key, () => []).add(note);
      channelsByTrack.putIfAbsent(note.trackIndex, () => {}).add(note.channel);
    }

    final sortedKeys = notesByStream.keys.toList()
      ..sort((a, b) {
        final tCmp = a.$1.compareTo(b.$1);
        if (tCmp != 0) return tCmp;
        return a.$2.compareTo(b.$2);
      });

    final result = <(int, int), _TrackChannelStream>{};
    for (final key in sortedKeys) {
      final meta = metaByTrack[key.$1];
      final ch = key.$2;
      final msb = meta?.bankMsbByChannel[ch] ?? 0;
      final lsb = meta?.bankLsbByChannel[ch] ?? 0;
      result[key] = _TrackChannelStream(
        trackIndex: key.$1,
        channel: ch,
        title: meta?.title ?? '',
        instrumentName: meta?.instrumentName ?? '',
        gmProgram: meta?.programByChannel[ch] ?? 0,
        bank: (msb << 7) | lsb,
        hasMultipleChannelsOnTrack: (channelsByTrack[key.$1]?.length ?? 0) > 1,
        lyricsByTick960: meta?.lyricsByTick960 ?? const {},
        notes: notesByStream[key]!,
      );
    }
    return result;
  }

  static List<_MeasureWindow960> _buildMeasureWindows({
    required List<_TimeSigChange> timeSigChanges,
    required theory.KeyMap keyMap,
    required int maxEndTick960,
  }) {
    final sortedTs = List<_TimeSigChange>.from(timeSigChanges)
      ..sort((a, b) => a.tick960.compareTo(b.tick960));

    final windows = <_MeasureWindow960>[];
    var cursor960 = 0;
    var tsCursor = 0;
    var activeTs = TimeSignature.commonTime44;

    while ((cursor960 < maxEndTick960 || windows.isEmpty) &&
        windows.length < _maxMeasuresCap) {
      while (tsCursor < sortedTs.length &&
          sortedTs[tsCursor].tick960 <= cursor960) {
        activeTs = sortedTs[tsCursor].timeSignature;
        tsCursor++;
      }

      final dur960 = activeTs.totalTicks960 > 0
          ? activeTs.totalTicks960
          : theory.ppq * 4;
      final dur16 = activeTs.totalTicks > 0 ? activeTs.totalTicks : 16;
      final activeKey = keyMap.keyAtTick(cursor960);

      windows.add(
        _MeasureWindow960(
          index: windows.length,
          startTick960: cursor960,
          endTick960: cursor960 + dur960,
          durationTicks960: dur960,
          durationTicks16: dur16,
          timeSignature: activeTs,
          keySignatureFifths: activeKey.fifths,
        ),
      );

      cursor960 += dur960;
    }

    return windows;
  }

  static Map<(int, int), ({int staff, int voice})> _assignMelodicStaffAndVoice({
    required Map<(int, int), _TrackChannelStream> groupedStreams,
  }) {
    final melodicKeys = groupedStreams.keys
        .where((k) => k.$2 != _percussionChannel)
        .toList();
    if (melodicKeys.isEmpty) return const {};

    if (melodicKeys.length == 1) {
      return {melodicKeys.single: (staff: 1, voice: 1)};
    }

    if (melodicKeys.length == 2) {
      final firstMean = _meanMidiPitch(groupedStreams[melodicKeys[0]]!.notes);
      final secondMean = _meanMidiPitch(groupedStreams[melodicKeys[1]]!.notes);
      final hasBassRegisterSeparation =
          (firstMean >= 60.0 && secondMean < 58.0) ||
          (secondMean >= 60.0 && firstMean < 58.0);
      if (hasBassRegisterSeparation) {
        return {
          melodicKeys[0]: (staff: 1, voice: 1),
          melodicKeys[1]: (staff: 2, voice: 2),
        };
      }
      return {
        melodicKeys[0]: (staff: 1, voice: 1),
        melodicKeys[1]: (staff: 1, voice: 2),
      };
    }

    final map = <(int, int), ({int staff, int voice})>{};
    for (int i = 0; i < melodicKeys.length; i++) {
      map[melodicKeys[i]] = (staff: i + 1, voice: i + 1);
    }
    return map;
  }

  static double _meanMidiPitch(List<_RawMidiNote> notes) {
    if (notes.isEmpty) return 60.0;
    final total = notes.fold<int>(0, (acc, n) => acc + n.pitch);
    return total / notes.length;
  }

  static List<MidiImportedNote> _splitSpansAcrossMeasures({
    required List<({int start960, int end960, _RawMidiNote raw})> spans,
    required List<_MeasureWindow960> windows,
    required theory.KeyMap keyMap,
    required bool isPercussion,
    required Map<int, String> lyricsByTick960,
  }) {
    final result = <MidiImportedNote>[];
    if (windows.isEmpty) return result;

    for (final span in spans) {
      final lyric = lyricsByTick960[span.start960];
      theory.SpelledPitch? spelled;
      String? percussionName;

      if (isPercussion) {
        percussionName = theory.GmPercussionMap.getName(span.raw.pitch);
      } else {
        final activeKey = keyMap.keyAtTick(span.start960).toKey();
        spelled = _spellMidiSafely(activeKey, span.raw.pitch);
      }

      var isFirstSegment = true;
      for (final window in windows) {
        if (window.endTick960 <= span.start960) continue;
        if (window.startTick960 >= span.end960) break;

        final segStart = math.max(span.start960, window.startTick960);
        final segEnd = math.min(span.end960, window.endTick960);
        final segDur = segEnd - segStart;
        if (segDur <= 0) continue;

        final tieStart = segEnd < span.end960;
        final tieStop = segStart > span.start960;

        result.add(
          MidiImportedNote(
            measureIndex: window.index,
            startTick960: segStart - window.startTick960,
            durationTicks960: segDur,
            absStartTick960: segStart,
            midiPitch: span.raw.pitch,
            channel: span.raw.channel,
            trackIndex: span.raw.trackIndex,
            velocity: span.raw.velocity,
            isPercussion: isPercussion,
            spelledPitch: spelled,
            percussionInstrumentName: percussionName,
            duration: MidiQuantizer960.primaryDurationFromTicks960(segDur),
            tieStart: tieStart,
            tieStop: tieStop,
            lyric: isFirstSegment ? lyric : null,
          ),
        );
        isFirstSegment = false;
      }
    }

    return result;
  }

  static theory.SpelledPitch _spellMidiSafely(theory.Key key, int rawMidi) {
    final safeMidi = rawMidi.clamp(
      theory.SpelledPitch.minMidi,
      theory.SpelledPitch.maxMidi,
    );
    try {
      return key.spellMidi(safeMidi);
    } on RangeError {
      return theory.SpelledPitch.fromMidi(
        safeMidi,
        preferFlats: key.fifths < 0,
      );
    }
  }

  static String _resolvePartName({
    required String trackTitle,
    required String instrumentName,
    required int trackIndex,
    required int channel,
    required bool isPercussion,
    required bool hasMultipleChannelsOnTrack,
  }) {
    final base = trackTitle.isNotEmpty
        ? trackTitle
        : (instrumentName.isNotEmpty
              ? instrumentName
              : (isPercussion ? 'Percusion GM' : 'Pista ${trackIndex + 1}'));
    if (hasMultipleChannelsOnTrack && trackTitle.isNotEmpty) {
      return '$base (Ch ${channel + 1})';
    }
    return base;
  }

  static theory.Part _buildTheoryPart({
    required String id,
    required String name,
    required int gmProgram,
    required int bank,
    required int channel,
    required bool isPercussion,
    required List<MidiImportedNote> notes,
  }) {
    if (isPercussion) {
      return theory.Part(
        id: id,
        instrumentId: name,
        gmProgram: gmProgram,
        bank: bank,
        channel: channel,
        staves: const [
          theory.StaveConfig(clef: theory.ClefType.percussion, lineCount: 5),
        ],
        transposition: theory.Interval.unison,
        range: theory.Range(
          minPitch: theory.SpelledPitch.fromMidi(35),
          maxPitch: theory.SpelledPitch.fromMidi(81),
        ),
        isPercussion: true,
      );
    }

    final pitched = notes
        .map((n) => n.spelledPitch)
        .whereType<theory.SpelledPitch>()
        .toList();
    theory.SpelledPitch minPitch;
    theory.SpelledPitch maxPitch;
    var sumMidi = 0;

    if (pitched.isEmpty) {
      minPitch = theory.SpelledPitch.fromMidi(60);
      maxPitch = theory.SpelledPitch.fromMidi(72);
      sumMidi = 66;
    } else {
      minPitch = pitched.first;
      maxPitch = pitched.first;
      for (final p in pitched) {
        sumMidi += p.midi;
        if (p.midi < minPitch.midi) minPitch = p;
        if (p.midi > maxPitch.midi) maxPitch = p;
      }
    }

    final meanMidi = pitched.isEmpty ? 60.0 : sumMidi / pitched.length;
    final clef = meanMidi < 58.0
        ? theory.ClefType.bass
        : theory.ClefType.treble;

    return theory.Part(
      id: id,
      instrumentId: name,
      gmProgram: gmProgram,
      bank: bank,
      channel: channel,
      staves: [theory.StaveConfig(clef: clef, lineCount: 5)],
      transposition: theory.Interval.unison,
      range: theory.Range(minPitch: minPitch, maxPitch: maxPitch),
      isPercussion: false,
    );
  }

  static String _inferInstrumentIcon(int gmProgram, int trackIndex) {
    if (gmProgram >= 0 && gmProgram <= 7) return 'piano';
    if (gmProgram >= 32 && gmProgram <= 39) return 'graphic_eq';
    return trackIndex == 0 ? 'music_note' : 'equalizer';
  }

  static List<MeasureEntity> _buildHierarchicalMeasures({
    required List<_MeasureWindow960> windows,
    required List<MidiImportedNote> notes,
    required int Function(MidiImportedNote) staffSelector,
    required int Function(MidiImportedNote) voiceSelector,
    required int ticksPerQuarter,
  }) {
    final positioned = [
      for (final n in notes)
        _PositionedPartNote(
          note: n,
          staff: staffSelector(n),
          voice: voiceSelector(n),
        ),
    ];
    return _buildHierarchicalMeasuresFromPositioned(
      windows: windows,
      notes: positioned,
      ticksPerQuarter: ticksPerQuarter,
    );
  }

  static List<MeasureEntity> _buildHierarchicalMeasuresFromPositioned({
    required List<_MeasureWindow960> windows,
    required List<_PositionedPartNote> notes,
    required int ticksPerQuarter,
  }) {
    final byMeasure = <int, List<_PositionedPartNote>>{};
    for (final item in notes) {
      byMeasure.putIfAbsent(item.note.measureIndex, () => []).add(item);
    }

    final measures = <MeasureEntity>[];
    for (final window in windows) {
      final measureTargetTicks = ticksPerQuarter == theory.ppq
          ? window.durationTicks960
          : window.durationTicks16;
      final measureItems = byMeasure[window.index] ?? const [];

      if (measureItems.isEmpty) {
        measures.add(
          MeasureEntity(
            index: window.index,
            timeSignature: window.timeSignature,
            keySignatureFifths: window.keySignatureFifths,
            ticksPerQuarter: ticksPerQuarter,
            notes: [
              HierarchicalNote.rest(
                startTick: 0,
                durationTicks: measureTargetTicks,
              ),
            ],
          ),
        );
        continue;
      }

      // Agrupar notas del compas por flujo (staff, voice) para rellenar silencios sin colisiones.
      final byStream = <(int, int), List<_PositionedPartNote>>{};
      for (final item in measureItems) {
        byStream.putIfAbsent((item.staff, item.voice), () => []).add(item);
      }

      final streamKeys = byStream.keys.toList()
        ..sort((a, b) {
          final staffCmp = a.$1.compareTo(b.$1);
          if (staffCmp != 0) return staffCmp;
          return a.$2.compareTo(b.$2);
        });

      final measureNotes = <HierarchicalNote>[];
      for (final streamKey in streamKeys) {
        final staff = streamKey.$1;
        final voice = streamKey.$2;
        final streamItems = byStream[streamKey]!;

        // Agrupar notas simultaneas por tick de inicio proyectado en [ticksPerQuarter].
        final groupedByStart = <int, List<_PositionedPartNote>>{};
        for (final item in streamItems) {
          final startTick = _projectStartTick(
            item.note.startTick960,
            ticksPerQuarter,
            measureTargetTicks,
          );
          groupedByStart.putIfAbsent(startTick, () => []).add(item);
        }

        final sortedStarts = groupedByStart.keys.toList()..sort();
        var timelineCursor = 0;

        for (final groupStart in sortedStarts) {
          if (groupStart > timelineCursor) {
            measureNotes.add(
              HierarchicalNote.rest(
                startTick: timelineCursor,
                durationTicks: groupStart - timelineCursor,
                voice: voice,
                staff: staff,
              ),
            );
            timelineCursor = groupStart;
          }

          final chordItems = groupedByStart[groupStart]!
            ..sort((a, b) => a.note.midiPitch.compareTo(b.note.midiPitch));

          var maxGroupEnd = groupStart;
          for (final item in chordItems) {
            final durTicks = _projectDurationTicks(
              start960: item.note.startTick960,
              duration960: item.note.durationTicks960,
              projectedStart: groupStart,
              ticksPerQuarter: ticksPerQuarter,
              measureTargetTicks: measureTargetTicks,
            );
            final noteName =
                item.note.spelledPitch?.solfege ??
                theory.PitchConverter.midiToSolfege(item.note.midiPitch);

            measureNotes.add(
              HierarchicalNote.note(
                startTick: groupStart,
                durationTicks: durTicks,
                noteName: noteName,
                isTied: item.note.tieStart,
                voice: voice,
                staff: staff,
              ),
            );

            final noteEnd = groupStart + durTicks;
            if (noteEnd > maxGroupEnd) {
              maxGroupEnd = noteEnd;
            }
          }

          if (maxGroupEnd > timelineCursor) {
            timelineCursor = maxGroupEnd;
          }
        }

        if (timelineCursor < measureTargetTicks) {
          measureNotes.add(
            HierarchicalNote.rest(
              startTick: timelineCursor,
              durationTicks: measureTargetTicks - timelineCursor,
              voice: voice,
              staff: staff,
            ),
          );
        }
      }

      measures.add(
        MeasureEntity(
          index: window.index,
          timeSignature: window.timeSignature,
          keySignatureFifths: window.keySignatureFifths,
          ticksPerQuarter: ticksPerQuarter,
          notes: measureNotes,
        ),
      );
    }

    return measures;
  }

  static int _projectStartTick(
    int startTick960,
    int targetTicksPerQuarter,
    int measureTargetTicks,
  ) {
    if (targetTicksPerQuarter == theory.ppq) {
      return startTick960.clamp(0, measureTargetTicks - 1);
    }
    final factor = theory.ppq / targetTicksPerQuarter;
    return (startTick960 / factor).round().clamp(0, measureTargetTicks - 1);
  }

  static int _projectDurationTicks({
    required int start960,
    required int duration960,
    required int projectedStart,
    required int ticksPerQuarter,
    required int measureTargetTicks,
  }) {
    if (ticksPerQuarter == theory.ppq) {
      return duration960.clamp(1, measureTargetTicks - projectedStart);
    }
    final factor = theory.ppq / ticksPerQuarter;
    final projectedEnd = ((start960 + duration960) / factor).round().clamp(
      projectedStart + 1,
      measureTargetTicks,
    );
    return projectedEnd - projectedStart;
  }

  static theory.FullSongScore _buildFullSongScore({
    required String title,
    required String composer,
    required double initialBpm,
    required List<theory.Part> parts,
    required List<MidiImportedPart> midiParts,
    required List<_MeasureWindow960> windows,
  }) {
    final theoryMeasures = <theory.TheoryMeasure>[];

    for (final window in windows) {
      final voices = <int, List<theory.ExpressiveNote>>{};
      for (int pIdx = 0; pIdx < midiParts.length; pIdx++) {
        final voiceId = pIdx + 1;
        final partNotes =
            midiParts[pIdx].notes
                .where((n) => n.measureIndex == window.index)
                .toList()
              ..sort((a, b) {
                final tCmp = a.startTick960.compareTo(b.startTick960);
                if (tCmp != 0) return tCmp;
                return a.midiPitch.compareTo(b.midiPitch);
              });

        final voiceNotes = <theory.ExpressiveNote>[];
        var cursor960 = 0;

        for (final note in partNotes) {
          if (note.startTick960 > cursor960) {
            final gap = note.startTick960 - cursor960;
            for (final restDur in MidiQuantizer960.decomposeDuration960(gap)) {
              voiceNotes.add(
                theory.ExpressiveNote(
                  pitch: null,
                  duration: restDur,
                  voice: voiceId,
                ),
              );
            }
            cursor960 = note.startTick960;
          }

          final chunks = MidiQuantizer960.decomposeDuration960(
            note.durationTicks960,
          );
          for (int c = 0; c < chunks.length; c++) {
            final isFirst = c == 0;
            final isLast = c == chunks.length - 1;
            voiceNotes.add(
              theory.ExpressiveNote(
                pitch: note.isPercussion ? null : note.spelledPitch,
                duration: chunks[c],
                voice: voiceId,
                tie: theory.NoteTie(
                  start: isLast ? note.tieStart : true,
                  stop: isFirst ? note.tieStop : true,
                ),
                velocity: note.velocity,
                lyric: isFirst ? note.lyric : null,
              ),
            );
          }

          final noteEnd = note.startTick960 + note.durationTicks960;
          if (noteEnd > cursor960) {
            cursor960 = noteEnd;
          }
        }

        if (cursor960 < window.durationTicks960) {
          final tail = window.durationTicks960 - cursor960;
          for (final restDur in MidiQuantizer960.decomposeDuration960(tail)) {
            voiceNotes.add(
              theory.ExpressiveNote(
                pitch: null,
                duration: restDur,
                voice: voiceId,
              ),
            );
          }
        }

        if (voiceNotes.isNotEmpty) {
          voices[voiceId] = voiceNotes;
        }
      }

      theoryMeasures.add(
        theory.TheoryMeasure(
          measureNumber: window.index + 1,
          timeSignature: window.timeSignature.toTheory(),
          voices: voices,
        ),
      );
    }

    return theory.FullSongScore(
      metadata: theory.SongMetadata(
        title: title,
        composer: composer,
        initialTempo: initialBpm,
      ),
      parts: List<theory.Part>.unmodifiable(parts),
      measures: List<theory.TheoryMeasure>.unmodifiable(theoryMeasures),
      form: const theory.SongForm(sections: []),
      chordTrack: const theory.ChordTrack(entries: {}),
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
