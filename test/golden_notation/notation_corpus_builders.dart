import 'dart:convert';
import 'dart:typed_data';

class NotationCorpusBuilders {
  const NotationCorpusBuilders._();

  // -------------------------------------------------------------------------
  // XML / ABC / MIDI Fixture Construction Helpers
  // -------------------------------------------------------------------------

  static String wrapMusicXml({
    required String title,
    required String measuresBody,
    int? midiProgram,
  }) {
    final instrXml = midiProgram != null
        ? '''      <score-instrument id="P1-I1">
        <instrument-name>$title</instrument-name>
      </score-instrument>
      <midi-instrument id="P1-I1">
        <midi-channel>1</midi-channel>
        <midi-program>$midiProgram</midi-program>
      </midi-instrument>
'''
        : '';
    return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work>
    <work-title>$title</work-title>
  </work>
  <identification>
    <creator type="composer">Tunner Golden Corpus</creator>
    <encoding>
      <software>Tunner Notation Corpus</software>
    </encoding>
  </identification>
  <part-list>
    <score-part id="P1">
      <part-name>$title</part-name>
$instrXml    </score-part>
  </part-list>
  <part id="P1">
$measuresBody  </part>
</score-partwise>
''';
  }

  static String xmlInitialAttributes({
    required int divisions,
    required int fifths,
    required int beats,
    required int beatType,
    required int bpm,
    int staves = 1,
    String clefSign = 'G',
    int clefLine = 2,
    int? transposeDiatonic,
    int? transposeChromatic,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <attributes>');
    sb.writeln('        <divisions>$divisions</divisions>');
    sb.writeln('        <key>');
    sb.writeln('          <fifths>$fifths</fifths>');
    sb.writeln('        </key>');
    sb.writeln('        <time>');
    sb.writeln('          <beats>$beats</beats>');
    sb.writeln('          <beat-type>$beatType</beat-type>');
    sb.writeln('        </time>');
    if (staves > 1) {
      sb.writeln('        <staves>$staves</staves>');
      for (int s = 1; s <= staves; s++) {
        final sign = s == 2 ? 'F' : 'G';
        final line = s == 2 ? 4 : 2;
        sb.writeln('        <clef number="$s">');
        sb.writeln('          <sign>$sign</sign>');
        sb.writeln('          <line>$line</line>');
        sb.writeln('        </clef>');
      }
    } else {
      sb.writeln('        <clef>');
      sb.writeln('          <sign>$clefSign</sign>');
      sb.writeln('          <line>$clefLine</line>');
      sb.writeln('        </clef>');
    }
    if (transposeChromatic != null) {
      sb.writeln('        <transpose>');
      if (transposeDiatonic != null) {
        sb.writeln('          <diatonic>$transposeDiatonic</diatonic>');
      }
      sb.writeln('          <chromatic>$transposeChromatic</chromatic>');
      sb.writeln('        </transpose>');
    }
    sb.writeln('      </attributes>');
    sb.write(xmlTempoDirection(bpm));
    return sb.toString();
  }

  static String xmlTempoDirection(int bpm) {
    return '''      <direction placement="above">
        <direction-type>
          <metronome>
            <beat-unit>quarter</beat-unit>
            <per-minute>$bpm</per-minute>
          </metronome>
        </direction-type>
        <sound tempo="$bpm"/>
      </direction>
''';
  }

  static String xmlNote({
    required String step,
    required int alter,
    required int octave,
    required int duration,
    required String type,
    int dots = 0,
    String? accidental,
    bool isChord = false,
    bool tieStart = false,
    bool tieStop = false,
    int? actualNotes,
    int? normalNotes,
    bool tupletStart = false,
    bool tupletStop = false,
    int voice = 1,
    int? staff,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <note>');
    if (isChord) {
      sb.writeln('        <chord/>');
    }
    sb.writeln('        <pitch>');
    sb.writeln('          <step>$step</step>');
    if (alter != 0) {
      sb.writeln('          <alter>$alter</alter>');
    }
    sb.writeln('          <octave>$octave</octave>');
    sb.writeln('        </pitch>');
    sb.writeln('        <duration>$duration</duration>');
    if (tieStop) {
      sb.writeln('        <tie type="stop"/>');
    }
    if (tieStart) {
      sb.writeln('        <tie type="start"/>');
    }
    sb.writeln('        <voice>$voice</voice>');
    sb.writeln('        <type>$type</type>');
    for (int d = 0; d < dots; d++) {
      sb.writeln('        <dot/>');
    }
    if (accidental != null) {
      sb.writeln('        <accidental>$accidental</accidental>');
    }
    if (actualNotes != null && normalNotes != null) {
      sb.writeln('        <time-modification>');
      sb.writeln('          <actual-notes>$actualNotes</actual-notes>');
      sb.writeln('          <normal-notes>$normalNotes</normal-notes>');
      sb.writeln('        </time-modification>');
    }
    if (staff != null) {
      sb.writeln('        <staff>$staff</staff>');
    }
    if (tieStop || tieStart || tupletStart || tupletStop) {
      sb.writeln('        <notations>');
      if (tieStop) {
        sb.writeln('          <tied type="stop"/>');
      }
      if (tieStart) {
        sb.writeln('          <tied type="start"/>');
      }
      if (tupletStart) {
        sb.writeln('          <tuplet type="start"/>');
      }
      if (tupletStop) {
        sb.writeln('          <tuplet type="stop"/>');
      }
      sb.writeln('        </notations>');
    }
    sb.writeln('      </note>');
    return sb.toString();
  }

  static String xmlRest({
    required int duration,
    required String type,
    int dots = 0,
    int voice = 1,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <note>');
    sb.writeln('        <rest/>');
    sb.writeln('        <duration>$duration</duration>');
    sb.writeln('        <voice>$voice</voice>');
    sb.writeln('        <type>$type</type>');
    for (int d = 0; d < dots; d++) {
      sb.writeln('        <dot/>');
    }
    sb.writeln('      </note>');
    return sb.toString();
  }

  static String wrapAbc({
    required String title,
    required String meter,
    required String unitLength,
    required int bpm,
    required String key,
    required String body,
  }) {
    return '''X: 1
T: $title
C: Tunner Golden Corpus
M: $meter
L: $unitLength
Q: 1/4=$bpm
K: $key
$body
''';
  }

  static Uint8List buildSimpleSequentialMidi({
    required int bpm,
    required int beats,
    required int beatType,
    required int fifths,
    required List<int> pitches,
    int program = 0,
  }) {
    final events = <RawMidiMsg>[];
    if (program != 0) {
      events.add(RawMidiMsg(0, [0xC0, program & 0x7F]));
    }
    for (int i = 0; i < pitches.length; i++) {
      final start = i * 480;
      events.add(RawMidiMsg(start, [0x90, pitches[i], 96]));
      events.add(RawMidiMsg(start + 480, [0x80, pitches[i], 0]));
    }
    return buildSmf(
      format: 0,
      ppqn: 480,
      tempoMap: [(0, bpm)],
      timeSignatures: [(0, beats, beatType)],
      keySignatures: [(0, fifths)],
      tracks: [events],
    );
  }

  static List<RawMidiMsg> midiFromTimedNotes(
    List<(int startTick, int durationTicks, int pitch)> items, {
    int channel = 0,
    int velocity = 96,
  }) {
    final list = <RawMidiMsg>[];
    for (final item in items) {
      list.add(
        RawMidiMsg(item.$1, [0x90 | (channel & 0x0F), item.$3, velocity]),
      );
      list.add(
        RawMidiMsg(item.$1 + item.$2, [0x80 | (channel & 0x0F), item.$3, 0]),
      );
    }
    return list;
  }

  static Uint8List buildSmf({
    required int format,
    required int ppqn,
    required List<(int tick, int bpm)> tempoMap,
    required List<(int tick, int num, int den)> timeSignatures,
    required List<(int tick, int fifths)> keySignatures,
    required List<List<RawMidiMsg>> tracks,
  }) {
    final metaEvents = <RawMidiMsg>[];
    final trackNameBytes = utf8.encode('Tunner Golden Corpus');
    metaEvents.add(
      RawMidiMsg(0, [
        0xFF,
        0x03,
        ...encodeVlq(trackNameBytes.length),
        ...trackNameBytes,
      ]),
    );

    for (final t in tempoMap) {
      final us = (60000000 / t.$2).round();
      metaEvents.add(
        RawMidiMsg(t.$1, [
          0xFF,
          0x51,
          0x03,
          (us >> 16) & 0xFF,
          (us >> 8) & 0xFF,
          us & 0xFF,
        ]),
      );
    }

    for (final ts in timeSignatures) {
      int denPow = 2;
      if (ts.$3 == 1) denPow = 0;
      if (ts.$3 == 2) denPow = 1;
      if (ts.$3 == 8) denPow = 3;
      if (ts.$3 == 16) denPow = 4;
      metaEvents.add(
        RawMidiMsg(ts.$1, [0xFF, 0x58, 0x04, ts.$2, denPow, 24, 8]),
      );
    }

    for (final ks in keySignatures) {
      final sf = ks.$2 < 0 ? (256 + ks.$2) & 0xFF : ks.$2 & 0xFF;
      metaEvents.add(RawMidiMsg(ks.$1, [0xFF, 0x59, 0x02, sf, 0x00]));
    }

    final encodedTracks = <Uint8List>[];
    if (format == 0) {
      final combined = <RawMidiMsg>[...metaEvents, ...tracks.first];
      encodedTracks.add(serializeTrack(combined));
    } else {
      encodedTracks.add(serializeTrack(metaEvents));
      for (int i = 1; i < tracks.length; i++) {
        encodedTracks.add(serializeTrack(tracks[i]));
      }
    }

    final out = BytesBuilder(copy: false);
    out.add([0x4D, 0x54, 0x68, 0x64]);
    out.add([0x00, 0x00, 0x00, 0x06]);
    out.add([(format >> 8) & 0xFF, format & 0xFF]);
    out.add([(encodedTracks.length >> 8) & 0xFF, encodedTracks.length & 0xFF]);
    out.add([(ppqn >> 8) & 0xFF, ppqn & 0xFF]);

    for (final trk in encodedTracks) {
      out.add([0x4D, 0x54, 0x72, 0x6B]);
      final len = trk.length;
      out.add([
        (len >> 24) & 0xFF,
        (len >> 16) & 0xFF,
        (len >> 8) & 0xFF,
        len & 0xFF,
      ]);
      out.add(trk);
    }
    return out.toBytes();
  }

  static Uint8List serializeTrack(List<RawMidiMsg> events) {
    final indexed = <(int idx, RawMidiMsg msg)>[
      for (int i = 0; i < events.length; i++) (i, events[i]),
    ];
    indexed.sort((a, b) {
      final tickCmp = a.$2.tick.compareTo(b.$2.tick);
      if (tickCmp != 0) return tickCmp;
      return a.$1.compareTo(b.$1);
    });

    final builder = BytesBuilder(copy: false);
    int prevTick = 0;
    for (final entry in indexed) {
      final msg = entry.$2;
      builder.add(encodeVlq(msg.tick - prevTick));
      builder.add(msg.bytes);
      prevTick = msg.tick;
    }
    builder.add([0x00, 0xFF, 0x2F, 0x00]);
    return builder.toBytes();
  }

  static List<int> encodeVlq(int value) {
    if (value <= 0) return [0];
    final rev = <int>[value & 0x7F];
    int rem = value >> 7;
    while (rem > 0) {
      rev.add((rem & 0x7F) | 0x80);
      rem >>= 7;
    }
    return rev.reversed.toList();
  }
}

class RawMidiMsg {
  final int tick;
  final List<int> bytes;

  const RawMidiMsg(this.tick, this.bytes);
}
