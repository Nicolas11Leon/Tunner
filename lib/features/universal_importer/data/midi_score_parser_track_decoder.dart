part of 'midi_score_parser.dart';

mixin _MidiScoreTrackDecoder {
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

  _VlqResult _readVariableLength(Uint8List bytes, int offset) {
    var value = 0;
    var cursor = offset;
    for (int i = 0; i < 4 && cursor < bytes.length; i++) {
      final b = bytes[cursor++];
      value = (value << 7) | (b & 0x7F);
      if ((b & 0x80) == 0) break;
    }
    return _VlqResult(value, cursor);
  }

  String _decodeUtf8Text(List<int> rawBytes) {
    if (rawBytes.isEmpty) return '';
    final cleaned = rawBytes.where((b) => b != 0).toList(growable: false);
    if (cleaned.isEmpty) return '';
    return utf8.decode(cleaned, allowMalformed: true).trim();
  }

  String _deriveSongTitle(String fileName) {
    final stripped = fileName.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    return stripped.isEmpty ? 'Secuencia MIDI' : stripped;
  }

  TimeSignature? _parseTimeSignatureMeta(int num, int denShift) {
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

  theory.TempoMap _buildTempoMap(List<theory.TempoEvent> events) {
    if (events.isEmpty) {
      return theory.TempoMap.constant(120.0);
    }
    final sorted = List<theory.TempoEvent>.from(events)
      ..sort((a, b) => a.tick.compareTo(b.tick));
    return theory.TempoMap.fromEvents(sorted, defaultBpm: sorted.first.bpm);
  }

  theory.KeyMap _buildKeyMap(List<theory.KeyChange> changes) {
    if (changes.isEmpty) {
      return theory.KeyMap.constant();
    }
    return theory.KeyMap.fromChanges(changes);
  }

  Map<(int, int), _TrackChannelStream> _groupStreamsByTrackAndChannel({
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
}
