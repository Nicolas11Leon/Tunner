part of 'canonical_musicxml_exporter.dart';

class _MusicXmlSerializer {
  const _MusicXmlSerializer();
  String _serializeDocument({
    required String title,
    required String composer,
    String lyricist = '',
    String copyright = '',
    required List<XmlPartSpec> parts,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
      '<!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" "http://www.musicxml.org/dtds/partwise.dtd">',
    );
    buffer.writeln('<score-partwise version="4.0">');

    // 1. <work>
    buffer.writeln('  <work>');
    buffer.writeln('    <work-title>${_escapeXml(title)}</work-title>');
    buffer.writeln('  </work>');

    // 2. <identification> (creator* -> rights* -> encoding?)
    buffer.writeln('  <identification>');
    buffer.writeln(
      '    <creator type="composer">${_escapeXml(composer)}</creator>',
    );
    if (lyricist.isNotEmpty) {
      buffer.writeln(
        '    <creator type="lyricist">${_escapeXml(lyricist)}</creator>',
      );
    }
    if (copyright.isNotEmpty) {
      buffer.writeln('    <rights>${_escapeXml(copyright)}</rights>');
    }
    buffer.writeln('    <encoding>');
    buffer.writeln(
      '      <software>Tunner Open Source Music Engine</software>',
    );
    buffer.writeln('    </encoding>');
    buffer.writeln('  </identification>');

    // 3. <part-list>
    buffer.writeln('  <part-list>');
    for (final part in parts) {
      buffer.writeln('    <score-part id="${_escapeXml(part.id)}">');
      buffer.writeln(
        '      <part-name>${_escapeXml(part.partName)}</part-name>',
      );
      buffer.writeln(
        '      <score-instrument id="${_escapeXml(part.instrumentId)}">',
      );
      buffer.writeln(
        '        <instrument-name>${_escapeXml(part.instrumentName)}</instrument-name>',
      );
      buffer.writeln('      </score-instrument>');
      if (part.midiChannel != null ||
          part.midiBank != null ||
          part.midiProgram != null) {
        buffer.writeln(
          '      <midi-instrument id="${_escapeXml(part.instrumentId)}">',
        );
        if (part.midiChannel != null) {
          buffer.writeln(
            '        <midi-channel>${part.midiChannel}</midi-channel>',
          );
        }
        if (part.midiBank != null) {
          buffer.writeln('        <midi-bank>${part.midiBank}</midi-bank>');
        }
        if (part.midiProgram != null) {
          buffer.writeln(
            '        <midi-program>${part.midiProgram}</midi-program>',
          );
        }
        buffer.writeln('      </midi-instrument>');
      }
      buffer.writeln('    </score-part>');
    }
    buffer.writeln('  </part-list>');

    // 4. <part>+
    for (final part in parts) {
      _serializePart(buffer, part);
    }

    buffer.writeln('</score-partwise>');
    return buffer.toString();
  }

  void _serializePart(StringBuffer buffer, XmlPartSpec part) {
    buffer.writeln('  <part id="${_escapeXml(part.id)}">');

    int? prevBeats;
    int? prevBeatType;
    String? prevBeatsText;
    int? prevKeyFifths;
    XmlClefSpec? prevClef;

    for (int mIdx = 0; mIdx < part.measures.length; mIdx++) {
      final measure = part.measures[mIdx];
      buffer.writeln('    <measure number="${measure.measureNumber}">');

      final isFirst = mIdx == 0;
      final timeChanged =
          prevBeats != measure.beats ||
          prevBeatType != measure.beatType ||
          prevBeatsText != measure.beatsText;
      final keyChanged = prevKeyFifths != measure.keyFifths;

      final clef = part.measureClefs[measure.measureNumber];
      final clefChanged =
          clef != null &&
          prevClef != null &&
          (clef.sign != prevClef.sign || clef.line != prevClef.line);
      if (isFirst || timeChanged || keyChanged || clefChanged) {
        _serializeAttributes(
          buffer: buffer,
          part: part,
          measure: measure,
          isFirst: isFirst,
          emitKey: isFirst || keyChanged,
          emitTime: isFirst || timeChanged,
          changedClef: clefChanged ? clef : null,
        );
      }
      prevBeats = measure.beats;
      prevBeatType = measure.beatType;
      prevBeatsText = measure.beatsText;
      prevKeyFifths = measure.keyFifths;
      prevClef = clef ?? prevClef;

      // Emision de <direction> de tempo inicial/cambio al inicio del compas
      for (final tempoDir in measure.tempoDirections) {
        _serializeTempoDirection(buffer, tempoDir.bpm);
      }

      // Emision de <harmony> por compas
      for (final harmony in measure.harmonies) {
        _serializeHarmony(buffer, harmony);
      }

      // Agrupar notas por flujo independiente (staff, voice)
      final streams = <(int, int), List<XmlNoteEvent>>{};
      for (final note in measure.notes) {
        streams.putIfAbsent((note.staff, note.voice), () => []).add(note);
      }

      final sortedKeys = streams.keys.toList()
        ..sort((a, b) {
          final staffCmp = a.$1.compareTo(b.$1);
          if (staffCmp != 0) return staffCmp;
          return a.$2.compareTo(b.$2);
        });

      final includeStaff =
          part.clefs.length > 1 || measure.notes.any((n) => n.staff != 1);

      int cursorTick = 0;
      for (int sIdx = 0; sIdx < sortedKeys.length; sIdx++) {
        final key = sortedKeys[sIdx];
        final streamNotes = List<XmlNoteEvent>.from(streams[key]!)
          ..sort((a, b) {
            final tickCmp = a.startTick.compareTo(b.startTick);
            if (tickCmp != 0) return tickCmp;
            final graceCmp = (a.isGrace ? 0 : 1).compareTo(b.isGrace ? 0 : 1);
            if (graceCmp != 0) return graceCmp;
            return (a.isRest ? 1 : 0).compareTo(b.isRest ? 1 : 0);
          });

        MusicXml40NotationEngine.assignTupletBrackets(streamNotes);

        if (sIdx > 0 && cursorTick > 0) {
          buffer.writeln('      <backup>');
          buffer.writeln('        <duration>$cursorTick</duration>');
          buffer.writeln('      </backup>');
          cursorTick = 0;
        }

        int? activeChordStartTick;
        String? lastEmittedDynamic;

        for (final note in streamNotes) {
          final isChord =
              !note.isRest &&
              !note.isGrace &&
              activeChordStartTick == note.startTick;

          if (!isChord && note.startTick > cursorTick) {
            final gap = note.startTick - cursorTick;
            if (gap > 0) {
              buffer.writeln('      <forward>');
              buffer.writeln('        <duration>$gap</duration>');
              buffer.writeln('      </forward>');
              cursorTick = note.startTick;
            }
          }

          if (note.dynamicMarking != null &&
              note.dynamicMarking!.isNotEmpty &&
              note.dynamicMarking != lastEmittedDynamic) {
            _serializeDynamicsDirection(buffer, note.dynamicMarking!);
            lastEmittedDynamic = note.dynamicMarking;
          }

          if (note.isRest && activeChordStartTick == note.startTick) {
            continue;
          }

          _serializeNoteXml(
            buffer: buffer,
            note: note,
            isChord: isChord,
            includeStaffElement: includeStaff || note.staff != 1,
          );

          if (!note.isGrace) {
            if (note.isRest) {
              cursorTick = note.startTick + note.durationTicks;
              activeChordStartTick = null;
            } else if (!isChord) {
              activeChordStartTick = note.startTick;
              cursorTick = note.startTick + note.durationTicks;
            }
          }
        }
      }

      buffer.writeln('    </measure>');
    }

    buffer.writeln('  </part>');
  }

  void _serializeAttributes({
    required StringBuffer buffer,
    required XmlPartSpec part,
    required XmlMeasureSpec measure,
    required bool isFirst,
    required bool emitKey,
    required bool emitTime,
    XmlClefSpec? changedClef,
  }) {
    // Orden estricto XSD 4.0:
    // editorial? -> divisions? -> key* -> time* -> staves? -> instruments? -> clef* -> transpose*
    buffer.writeln('      <attributes>');
    if (isFirst) {
      buffer.writeln('        <divisions>${part.divisions}</divisions>');
    }
    if (emitKey) {
      buffer.writeln('        <key>');
      buffer.writeln('          <fifths>${measure.keyFifths}</fifths>');
      if (measure.keyMode != null) {
        buffer.writeln('          <mode>${measure.keyMode}</mode>');
      }
      buffer.writeln('        </key>');
    }
    if (emitTime) {
      buffer.writeln('        <time>');
      buffer.writeln('          <beats>${measure.beatsText}</beats>');
      buffer.writeln('          <beat-type>${measure.beatType}</beat-type>');
      buffer.writeln('        </time>');
    }
    if (isFirst) {
      if (part.clefs.length > 1) {
        buffer.writeln('        <staves>${part.clefs.length}</staves>');
      }
      for (int cIdx = 0; cIdx < part.clefs.length; cIdx++) {
        final clef = part.clefs[cIdx];
        final numberAttr = part.clefs.length > 1 ? ' number="${cIdx + 1}"' : '';
        buffer.writeln('        <clef$numberAttr>');
        buffer.writeln('          <sign>${clef.sign}</sign>');
        if (clef.line != null) {
          buffer.writeln('          <line>${clef.line}</line>');
        }
        buffer.writeln('        </clef>');
      }
      if (part.transposeChromatic != null) {
        buffer.writeln('        <transpose>');
        if (part.transposeDiatonic != null) {
          buffer.writeln(
            '          <diatonic>${part.transposeDiatonic}</diatonic>',
          );
        }
        buffer.writeln(
          '          <chromatic>${part.transposeChromatic}</chromatic>',
        );
        buffer.writeln('        </transpose>');
      }
    }
    if (changedClef != null) {
      buffer.writeln('        <clef>');
      buffer.writeln('          <sign>${changedClef.sign}</sign>');
      if (changedClef.line != null) {
        buffer.writeln('          <line>${changedClef.line}</line>');
      }
      buffer.writeln('        </clef>');
    }
    buffer.writeln('      </attributes>');
  }

  void _serializeTempoDirection(StringBuffer buffer, double bpm) {
    final cleanBpm = bpm == bpm.roundToDouble()
        ? bpm.round().toString()
        : bpm.toStringAsFixed(2);
    buffer.writeln('      <direction placement="above">');
    buffer.writeln('        <direction-type>');
    buffer.writeln('          <metronome>');
    buffer.writeln('            <beat-unit>quarter</beat-unit>');
    buffer.writeln('            <per-minute>$cleanBpm</per-minute>');
    buffer.writeln('          </metronome>');
    buffer.writeln('        </direction-type>');
    buffer.writeln('        <sound tempo="$cleanBpm"/>');
    buffer.writeln('      </direction>');
  }

  void _serializeDynamicsDirection(StringBuffer buffer, String dynamicMarking) {
    final normalized = dynamicMarking.trim().toLowerCase();
    buffer.writeln('      <direction placement="below">');
    buffer.writeln('        <direction-type>');
    buffer.writeln('          <dynamics>');
    if (MusicXml40NotationEngine.validMusicXmlDynamics.contains(normalized)) {
      buffer.writeln('            <$normalized/>');
    } else {
      buffer.writeln(
        '            <other-dynamics>${_escapeXml(dynamicMarking)}</other-dynamics>',
      );
    }
    buffer.writeln('          </dynamics>');
    buffer.writeln('        </direction-type>');
    buffer.writeln('      </direction>');
  }

  void _serializeHarmony(StringBuffer buffer, XmlHarmony harmony) {
    // Orden estricto XSD 4.0: root -> kind -> inversion? -> bass? -> degree* -> offset? -> staff?
    buffer.writeln('      <harmony>');
    buffer.writeln('        <root>');
    buffer.writeln('          <root-step>${harmony.rootStep}</root-step>');
    if (harmony.rootAlter != 0) {
      buffer.writeln('          <root-alter>${harmony.rootAlter}</root-alter>');
    }
    buffer.writeln('        </root>');
    final textAttr = harmony.kindText != null && harmony.kindText!.isNotEmpty
        ? ' text="${_escapeXml(harmony.kindText!)}"'
        : '';
    buffer.writeln('        <kind$textAttr>${harmony.kindValue}</kind>');
    if (harmony.bassStep != null) {
      buffer.writeln('        <bass>');
      buffer.writeln('          <bass-step>${harmony.bassStep}</bass-step>');
      if (harmony.bassAlter != 0) {
        buffer.writeln(
          '          <bass-alter>${harmony.bassAlter}</bass-alter>',
        );
      }
      buffer.writeln('        </bass>');
    }
    buffer.writeln('      </harmony>');
  }

  void _serializeNoteXml({
    required StringBuffer buffer,
    required XmlNoteEvent note,
    required bool isChord,
    required bool includeStaffElement,
  }) {
    // Orden estricto XSD 4.0 de hijos en <note>:
    // grace? -> chord? -> (pitch | unpitched | rest) -> duration (non-grace) ->
    // tie* -> instrument* -> editorial-voice (voice?) -> type? -> dot* ->
    // accidental? -> time-modification? -> stem? -> notehead? -> staff? ->
    // beam* -> notations* -> lyric*
    buffer.writeln('      <note>');

    if (note.isGrace) {
      buffer.writeln('        <grace/>');
    }
    if (isChord) {
      buffer.writeln('        <chord/>');
    }

    if (note.isRest) {
      buffer.writeln('        <rest/>');
    } else if (note.isUnpitched) {
      buffer.writeln('        <unpitched>');
      buffer.writeln('          <display-step>${note.step}</display-step>');
      buffer.writeln(
        '          <display-octave>${note.octave}</display-octave>',
      );
      buffer.writeln('        </unpitched>');
    } else {
      buffer.writeln('        <pitch>');
      buffer.writeln('          <step>${note.step}</step>');
      if (note.alter != 0) {
        buffer.writeln('          <alter>${note.alter}</alter>');
      }
      buffer.writeln('          <octave>${note.octave}</octave>');
      buffer.writeln('        </pitch>');
    }

    if (!note.isGrace) {
      buffer.writeln('        <duration>${note.durationTicks}</duration>');
    }

    if (!note.isRest) {
      if (note.tieStop) {
        buffer.writeln('        <tie type="stop"/>');
      }
      if (note.tieStart) {
        buffer.writeln('        <tie type="start"/>');
      }
    }

    buffer.writeln('        <voice>${note.voice}</voice>');
    buffer.writeln('        <type>${note.type}</type>');

    for (int d = 0; d < note.dots; d++) {
      buffer.writeln('        <dot/>');
    }

    if (note.isPitched && note.accidental != null) {
      buffer.writeln('        <accidental>${note.accidental}</accidental>');
    }

    if (note.actualNotes != null && note.normalNotes != null) {
      buffer.writeln('        <time-modification>');
      buffer.writeln(
        '          <actual-notes>${note.actualNotes}</actual-notes>',
      );
      buffer.writeln(
        '          <normal-notes>${note.normalNotes}</normal-notes>',
      );
      buffer.writeln('        </time-modification>');
    }

    if (includeStaffElement) {
      buffer.writeln('        <staff>${note.staff}</staff>');
    }

    final validArticulations = note.articulations
        .map((a) => a.trim().toLowerCase())
        .where(MusicXml40NotationEngine.validMusicXmlArticulations.contains)
        .toList();

    final hasTied = !note.isRest && (note.tieStop || note.tieStart);
    final hasTuplet = note.tupletStart || note.tupletStop;
    final hasSlur = !note.isRest && (note.slurStart || note.slurStop);
    final hasNotations =
        hasTied || hasSlur || hasTuplet || validArticulations.isNotEmpty;

    if (hasNotations) {
      buffer.writeln('        <notations>');
      if (hasTied) {
        if (note.tieStop) {
          buffer.writeln('          <tied type="stop"/>');
        }
        if (note.tieStart) {
          buffer.writeln('          <tied type="start"/>');
        }
      }
      if (hasSlur) {
        if (note.slurStart) {
          buffer.writeln('          <slur type="start"/>');
        }
        if (note.slurStop) {
          buffer.writeln('          <slur type="stop"/>');
        }
      }
      if (note.tupletStart) {
        buffer.writeln('          <tuplet type="start"/>');
      }
      if (note.tupletStop) {
        buffer.writeln('          <tuplet type="stop"/>');
      }
      if (validArticulations.isNotEmpty) {
        buffer.writeln('          <articulations>');
        for (final art in validArticulations) {
          buffer.writeln('            <$art/>');
        }
        buffer.writeln('          </articulations>');
      }
      buffer.writeln('        </notations>');
    }

    if (note.lyric != null && note.lyric!.isNotEmpty) {
      buffer.writeln('        <lyric number="1">');
      buffer.writeln('          <syllabic>single</syllabic>');
      buffer.writeln('          <text>${_escapeXml(note.lyric!)}</text>');
      buffer.writeln('        </lyric>');
    }

    buffer.writeln('      </note>');
  }

  static String _escapeXml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
