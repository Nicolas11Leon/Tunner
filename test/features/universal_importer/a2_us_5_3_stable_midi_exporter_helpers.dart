part of 'a2_us_5_3_stable_midi_exporter_test.dart';

enum _EventKind { meta, programChange, noteOff, noteOn, endOfTrack }

class _ParsedSmfEvent {
  final int tick;
  final _EventKind kind;
  final int? pitch;
  final int? velocity;
  final int? channel;

  const _ParsedSmfEvent({
    required this.tick,
    required this.kind,
    this.pitch,
    this.velocity,
    this.channel,
  });
}

class _ParsedNotePair {
  final int channel;
  final int pitch;
  final int velocity;
  final int startTick;
  final int endTick;

  const _ParsedNotePair({
    required this.channel,
    required this.pitch,
    required this.velocity,
    required this.startTick,
    required this.endTick,
  });
}

class _ParsedSmf {
  final int format;
  final int ppqn;
  final List<List<_ParsedSmfEvent>> tracks;
  final List<_ParsedNotePair> notePairs;
  final List<({int tick, int usPerQuarter, int bpm})> tempos;
  final List<({int tick, int fifths, int mode})> keySignatures;
  final List<int> eotTicks;

  const _ParsedSmf({
    required this.format,
    required this.ppqn,
    required this.tracks,
    required this.notePairs,
    required this.tempos,
    required this.keySignatures,
    required this.eotTicks,
  });
}

_ParsedSmf _parseSmf(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  expect(String.fromCharCodes(bytes.sublist(0, 4)), equals('MThd'));
  final headerLen = bd.getUint32(4);
  final format = bd.getUint16(8);
  final numTracks = bd.getUint16(10);
  final ppqn = bd.getUint16(12);

  int offset = 8 + headerLen;
  final tracks = <List<_ParsedSmfEvent>>[];
  final notePairs = <_ParsedNotePair>[];
  final tempos = <({int tick, int usPerQuarter, int bpm})>[];
  final keySignatures = <({int tick, int fifths, int mode})>[];
  final eotTicks = <int>[];

  for (int t = 0; t < numTracks && offset + 8 <= bytes.length; t++) {
    expect(
      String.fromCharCodes(bytes.sublist(offset, offset + 4)),
      equals('MTrk'),
    );
    final trackLen = bd.getUint32(offset + 4);
    offset += 8;
    final trackEnd = (offset + trackLen).clamp(0, bytes.length);

    int cursor = offset;
    int absTick = 0;
    int runningStatus = 0;
    final trackEvents = <_ParsedSmfEvent>[];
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
        status = runningStatus;
      } else {
        cursor++;
        runningStatus = status >= 0xF0 ? 0 : status;
      }

      if (status == 0xFF) {
        final metaType = bytes[cursor++];
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        final dataEnd = (cursor + len).clamp(0, trackEnd);
        if (metaType == 0x2F) {
          eotTicks.add(absTick);
          trackEvents.add(
            _ParsedSmfEvent(tick: absTick, kind: _EventKind.endOfTrack),
          );
        } else {
          if (metaType == 0x51 && dataEnd - cursor >= 3) {
            final us =
                (bytes[cursor] << 16) |
                (bytes[cursor + 1] << 8) |
                bytes[cursor + 2];
            tempos.add((
              tick: absTick,
              usPerQuarter: us,
              bpm: (60000000.0 / us).round(),
            ));
          } else if (metaType == 0x59 && dataEnd - cursor >= 2) {
            final rawSf = bytes[cursor];
            final fifths = rawSf >= 128 ? rawSf - 256 : rawSf;
            final mode = bytes[cursor + 1];
            keySignatures.add((tick: absTick, fifths: fifths, mode: mode));
          }
          trackEvents.add(
            _ParsedSmfEvent(tick: absTick, kind: _EventKind.meta),
          );
        }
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
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.programChange,
                channel: ch,
              ),
            );
          }
        } else if (type == 0x90 || type == 0x80) {
          final pitch = bytes[cursor++];
          final vel = bytes[cursor++];
          if (type == 0x90 && vel > 0) {
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.noteOn,
                pitch: pitch,
                velocity: vel,
                channel: ch,
              ),
            );
            active[(ch, pitch)] = (absTick, vel);
          } else {
            trackEvents.add(
              _ParsedSmfEvent(
                tick: absTick,
                kind: _EventKind.noteOff,
                pitch: pitch,
                velocity: vel,
                channel: ch,
              ),
            );
            final started = active.remove((ch, pitch));
            if (started != null) {
              notePairs.add(
                _ParsedNotePair(
                  channel: ch,
                  pitch: pitch,
                  velocity: started.$2,
                  startTick: started.$1,
                  endTick: absTick,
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

  return _ParsedSmf(
    format: format,
    ppqn: ppqn,
    tracks: tracks,
    notePairs: notePairs,
    tempos: tempos,
    keySignatures: keySignatures,
    eotTicks: eotTicks,
  );
}
