import 'dart:convert';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import '../../../core/music_domain/instrument_clef.dart';
import '../../../core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/canonical_pitch_notation_codec.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/parsed_score_result_entity.dart';

/// Decodificador especializado en especificaciones MusicXML (.musicxml / .xml).
/// Procesa árboles DOM XML en Dart puro sin dependencias nativas.
class MusicXmlScoreParser implements IScoreParserService {
  const MusicXmlScoreParser();

  @override
  bool canParse(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.musicxml') || lower.endsWith('.xml')) {
      return true;
    }
    if (bytes.length >= 5) {
      final header = String.fromCharCodes(bytes.take(200));
      return header.contains('<?xml') || header.contains('<score-partwise');
    }
    return false;
  }

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final xmlContent = utf8.decode(bytes, allowMalformed: true);
    final document = XmlDocument.parse(xmlContent);
    final result = _parseDocument(document, fileName);
    final parts = document.rootElement.findElements('part').toList();
    final definitions = <String, XmlElement>{
      for (final p in document.findAllElements('score-part'))
        if (p.getAttribute('id') != null) p.getAttribute('id')!: p,
    };
    final instruments = <InstrumentPartEntity>[];
    for (final part in parts) {
      final id = part.getAttribute('id') ?? 'P${instruments.length + 1}';
      final isolated = XmlDocument.parse(xmlContent);
      for (final other in isolated.rootElement.findElements('part').toList()) {
        if (other.getAttribute('id') != part.getAttribute('id')) other.remove();
      }
      final score = _parseDocument(isolated, fileName).package.score;
      final definition = definitions[id];
      final midi = definition?.getElement('midi-instrument');
      final instrument = definition?.getElement('score-instrument');
      final clef = score.measures.isEmpty
          ? ClefType.treble
          : score.measures.first.clef;
      final transpose = part.findAllElements('transpose').firstOrNull;
      final diatonic = int.tryParse(
        transpose?.getElement('diatonic')?.innerText.trim() ?? '',
      );
      final semitones =
          (int.tryParse(transpose?.getElement('chromatic')?.innerText ?? '') ??
              0) +
          12 *
              (int.tryParse(
                    transpose?.getElement('octave-change')?.innerText ?? '',
                  ) ??
                  0);
      instruments.add(
        InstrumentPartEntity(
          partId: id,
          instrumentId:
              definition?.getElement('score-instrument')?.getAttribute('id') ??
              id,
          instrumentName:
              instrument?.getElement('instrument-name')?.innerText ??
              definition?.getElement('part-name')?.innerText ??
              id,
          partName: definition?.getElement('part-name')?.innerText,
          midiChannel: int.tryParse(
            midi?.getElement('midi-channel')?.innerText ?? '',
          ),
          midiBank: int.tryParse(
            midi?.getElement('midi-bank')?.innerText ?? '',
          ),
          midiProgram: int.tryParse(
            midi?.getElement('midi-program')?.innerText ?? '',
          ),
          clef: switch (clef) {
            ClefType.bass => InstrumentClef.bass,
            ClefType.alto => InstrumentClef.alto,
            ClefType.tenor => InstrumentClef.tenor,
            _ =>
              score.staffCount > 1
                  ? InstrumentClef.grandStaff
                  : InstrumentClef.treble,
          },
          transpositionSemitones: semitones,
          transpositionDiatonic: diatonic,
          role: EnsembleVoiceRole.fullPolyphonic,
          score: score,
        ),
      );
    }
    final package = result.package.copyWith(instrumentParts: instruments);
    return result.copyWith(
      package: package.copyWith(
        sourceMusicXml: xmlContent,
        sourceModelSnapshot: package.notationSnapshot,
      ),
    );
  }

  ParsedScoreResult _parseDocument(XmlDocument document, String fileName) {
    String title = _extractTitle(document, fileName);
    String composer = _extractComposer(document);
    int bpm = _extractTempo(document);

    int totalNotesCount = 0;
    final warnings = <String>[];

    final parts = document.findAllElements('part').toList();
    final partMeasureLists = parts.isNotEmpty
        ? parts.map((p) => p.findElements('measure').toList()).toList()
        : [document.findAllElements('measure').toList()];

    if (partMeasureLists.every((list) => list.isEmpty)) {
      throw const FormatException(
        'El archivo MusicXML no contiene ningún elemento <measure>.',
      );
    }

    final measureNotesByIndex = <int, List<HierarchicalNote>>{};
    final measureTimeSigByIndex = <int, TimeSignature>{};
    final clefsByIndex = <int, ClefType>{};
    final measureKeyFifthsByIndex = <int, int>{};
    final measureTicksPerQuarterByIndex = <int, int>{};

    int staffOffset = 0;
    int maxMeasureCount = 0;

    for (int pIdx = 0; pIdx < partMeasureLists.length; pIdx++) {
      final xmlMeasures = partMeasureLists[pIdx];
      if (xmlMeasures.length > maxMeasureCount) {
        maxMeasureCount = xmlMeasures.length;
      }

      int divisions = 4;
      TimeSignature currentTimeSignature = TimeSignature.commonTime44;
      int currentKeyFifths = 0;
      ClefType currentClef = ClefType.treble;
      int maxLocalStaffInPart = 1;
      int diatonicTranspose = 0;
      int chromaticTranspose = 0;
      int octaveTranspose = 0;
      if (pIdx < parts.length) {
        final partTranspose =
            parts[pIdx].getElement('attributes')?.getElement('transpose') ??
            parts[pIdx].getElement('transpose');
        if (partTranspose != null) {
          diatonicTranspose =
              int.tryParse(
                partTranspose.getElement('diatonic')?.innerText.trim() ?? '',
              ) ??
              diatonicTranspose;
          chromaticTranspose =
              int.tryParse(
                partTranspose.getElement('chromatic')?.innerText.trim() ?? '',
              ) ??
              chromaticTranspose;
          octaveTranspose =
              int.tryParse(
                partTranspose.getElement('octave-change')?.innerText.trim() ??
                    '',
              ) ??
              octaveTranspose;
        }
      }

      for (
        int measureIndex = 0;
        measureIndex < xmlMeasures.length;
        measureIndex++
      ) {
        final measureNode = xmlMeasures[measureIndex];
        final partMeasureNotes = <HierarchicalNote>[];
        final measureHasTuplet = measureNode
            .findAllElements('time-modification')
            .isNotEmpty;
        bool measureNeedsPpq =
            measureHasTuplet ||
            divisions > 16 ||
            legacyTicksPerQuarter % divisions != 0 ||
            currentTimeSignature.denominator > 16;
        if (!measureNeedsPpq) {
          for (final attr in measureNode.findElements('attributes')) {
            final parsedDiv = int.tryParse(
              attr.getElement('divisions')?.innerText.trim() ?? '',
            );
            if (parsedDiv != null &&
                parsedDiv > 0 &&
                (parsedDiv > 16 || legacyTicksPerQuarter % parsedDiv != 0)) {
              measureNeedsPpq = true;
              break;
            }
            final timeNode = attr.getElement('time');
            if (timeNode != null &&
                _parseTimeSignature(timeNode).denominator > 16) {
              measureNeedsPpq = true;
              break;
            }
          }
        }
        final measureTpq = measureNeedsPpq ? ppq : legacyTicksPerQuarter;
        int currentTick = 0;
        int maxTickReached = 0;
        int lastBaseNoteStartTick = 0;
        bool hasBaseNote = false;

        for (final child in measureNode.childElements) {
          final tag = child.name.local;

          if (tag == 'attributes') {
            final divNode = child.getElement('divisions');
            if (divNode != null) {
              final parsedDiv = int.tryParse(divNode.innerText.trim());
              if (parsedDiv != null && parsedDiv > 0) {
                divisions = parsedDiv;
              }
            }

            final clefNode = child.getElement('clef');
            if (clefNode != null) {
              final sign = clefNode.getElement('sign')?.innerText;
              final line = clefNode.getElement('line')?.innerText;
              currentClef = switch (sign) {
                'F' => ClefType.bass,
                'C' => line == '4' ? ClefType.tenor : ClefType.alto,
                'percussion' => ClefType.percussion,
                _ => ClefType.treble,
              };
            }
            final keyNode = child.getElement('key');
            if (keyNode != null) {
              final fifthsNode = keyNode.getElement('fifths');
              final parsedFifths = int.tryParse(
                fifthsNode?.innerText.trim() ?? '',
              );
              if (parsedFifths != null) {
                currentKeyFifths = parsedFifths.clamp(-7, 7);
              }
            }

            final timeNode = child.getElement('time');
            if (timeNode != null) {
              currentTimeSignature = _parseTimeSignature(timeNode);
            }

            final transposeNode = child.getElement('transpose');
            if (transposeNode != null) {
              diatonicTranspose =
                  int.tryParse(
                    transposeNode.getElement('diatonic')?.innerText.trim() ??
                        '',
                  ) ??
                  diatonicTranspose;
              chromaticTranspose =
                  int.tryParse(
                    transposeNode.getElement('chromatic')?.innerText.trim() ??
                        '',
                  ) ??
                  chromaticTranspose;
              octaveTranspose =
                  int.tryParse(
                    transposeNode
                            .getElement('octave-change')
                            ?.innerText
                            .trim() ??
                        '',
                  ) ??
                  octaveTranspose;
            }

            final stavesNode = child.getElement('staves');
            if (stavesNode != null) {
              final parsedStaves = int.tryParse(stavesNode.innerText.trim());
              if (parsedStaves != null && parsedStaves > maxLocalStaffInPart) {
                maxLocalStaffInPart = parsedStaves;
              }
            }
            continue;
          }

          // Soporte opcional para transpose fuera de attributes
          if (tag == 'transpose') {
            diatonicTranspose =
                int.tryParse(
                  child.getElement('diatonic')?.innerText.trim() ?? '',
                ) ??
                diatonicTranspose;
            chromaticTranspose =
                int.tryParse(
                  child.getElement('chromatic')?.innerText.trim() ?? '',
                ) ??
                chromaticTranspose;
            octaveTranspose =
                int.tryParse(
                  child.getElement('octave-change')?.innerText.trim() ?? '',
                ) ??
                octaveTranspose;
            continue;
          }

          if (tag == 'backup') {
            final durXml =
                int.tryParse(
                  child.getElement('duration')?.innerText.trim() ?? '',
                ) ??
                0;
            final ticks = ((durXml * measureTpq) / divisions).round();
            currentTick = (currentTick - ticks).clamp(0, 999999);
            hasBaseNote = false;
            continue;
          }

          if (tag == 'forward') {
            final durXml =
                int.tryParse(
                  child.getElement('duration')?.innerText.trim() ?? '',
                ) ??
                0;
            final ticks = ((durXml * measureTpq) / divisions).round();
            currentTick += ticks;
            if (currentTick > maxTickReached) {
              maxTickReached = currentTick;
            }
            hasBaseNote = false;
            continue;
          }

          if (tag == 'note') {
            if (child.findElements('grace').isNotEmpty) continue;
            final isRest = child.findElements('rest').isNotEmpty;
            final isChord = child.findElements('chord').isNotEmpty;
            final durXml =
                int.tryParse(
                  child.getElement('duration')?.innerText.trim() ?? '',
                ) ??
                divisions;

            int baseTicks = ((durXml * measureTpq) / divisions).round();
            if (baseTicks <= 0) baseTicks = 1;

            int noteStartTick = currentTick;
            if (isChord && hasBaseNote) {
              noteStartTick = lastBaseNoteStartTick;
            } else {
              lastBaseNoteStartTick = currentTick;
              hasBaseNote = true;
            }

            int voice = 1;
            final voiceNode = child.getElement('voice');
            if (voiceNode != null) {
              voice = int.tryParse(voiceNode.innerText.trim()) ?? 1;
            }

            int staff = 1;
            final staffNode = child.getElement('staff');
            if (staffNode != null) {
              staff = int.tryParse(staffNode.innerText.trim()) ?? 1;
            }
            if (staff > maxLocalStaffInPart) {
              maxLocalStaffInPart = staff;
            }
            staff = (staff + staffOffset).clamp(1, 16);

            final isTied =
                child
                    .findElements('tie')
                    .any(
                      (t) =>
                          t.getAttribute('type')?.trim().toLowerCase() ==
                          'start',
                    ) ||
                child
                    .findElements('tied')
                    .any(
                      (t) =>
                          t.getAttribute('type')?.trim().toLowerCase() ==
                          'start',
                    );

            String noteName = '';
            if (isRest) {
              noteName = '';
            } else {
              final pitchNode = child.getElement('pitch');
              final concertFifths =
                  CanonicalPitchNotationCodec.transposeKeyFifths(
                    currentKeyFifths,
                    chromaticTranspose,
                  );
              noteName = _parseSpelledPitch(
                pitchNode,
                chromaticTranspose,
                octaveTranspose,
                preferFlats: concertFifths < 0,
              );
              totalNotesCount++;
            }

            partMeasureNotes.add(
              HierarchicalNote(
                startTick: noteStartTick,
                durationTicks: baseTicks,
                noteName: noteName,
                isRest: isRest,
                isTied: isTied,
                tieStop:
                    child
                        .findElements('tie')
                        .any((t) => t.getAttribute('type') == 'stop') ||
                    child
                        .findAllElements('tied')
                        .any((t) => t.getAttribute('type') == 'stop'),
                articulation: child
                    .findAllElements('articulations')
                    .firstOrNull
                    ?.childElements
                    .firstOrNull
                    ?.name
                    .local,
                dynamicMarking: child
                    .findAllElements('dynamics')
                    .firstOrNull
                    ?.childElements
                    .firstOrNull
                    ?.name
                    .local,
                lyric: child.getElement('lyric')?.getElement('text')?.innerText,
                voice: voice.clamp(1, 32),
                staff: staff,
              ),
            );

            if (!isChord) {
              currentTick += baseTicks;
              if (currentTick > maxTickReached) {
                maxTickReached = currentTick;
              }
            }
          }
        }

        if (pIdx == 0) clefsByIndex[measureIndex] = currentClef;
        measureTimeSigByIndex[measureIndex] = currentTimeSignature;
        measureKeyFifthsByIndex[measureIndex] =
            CanonicalPitchNotationCodec.transposeKeyFifths(
              currentKeyFifths,
              chromaticTranspose,
            );
        measureTicksPerQuarterByIndex[measureIndex] = measureTpq;

        final existingNotes = measureNotesByIndex.putIfAbsent(
          measureIndex,
          () => [],
        );
        existingNotes.addAll(partMeasureNotes);
      }

      staffOffset += maxLocalStaffInPart;
    }

    final totalMeasuresCount = maxMeasureCount > 0 ? maxMeasureCount : 1;
    final measures = <MeasureEntity>[];

    for (int m = 0; m < totalMeasuresCount; m++) {
      final timeSig = measureTimeSigByIndex[m] ?? TimeSignature.commonTime44;
      final tpq = measureTicksPerQuarterByIndex[m] ?? legacyTicksPerQuarter;
      final notes = measureNotesByIndex[m] ?? [];
      final maxSubTicks = timeSig.totalTicksForPpq(tpq);

      // Relleno de silencios si el compás está incompleto
      int currentMeasureMaxTick = 0;
      for (final n in notes) {
        final end = n.startTick + n.durationTicks;
        if (end > currentMeasureMaxTick) {
          currentMeasureMaxTick = end;
        }
      }

      if (maxSubTicks > 0 && currentMeasureMaxTick < maxSubTicks) {
        final missingTicks = maxSubTicks - currentMeasureMaxTick;
        notes.add(
          HierarchicalNote.rest(
            startTick: currentMeasureMaxTick,
            durationTicks: missingTicks,
          ),
        );
      }

      measures.add(
        MeasureEntity(
          index: m,
          timeSignature: timeSig,
          notes: notes,
          keySignatureFifths: measureKeyFifthsByIndex[m] ?? 0,
          clef: clefsByIndex[m] ?? ClefType.treble,
          ticksPerQuarter: tpq,
        ),
      );
    }

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: measures,
      staffCount: staffOffset < 1 ? 1 : staffOffset,
    );

    final songPackage = SongPackage(
      id: 'import_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      composer: composer,
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: bpm,
      score: score,
      tracks: const [
        AudioTrack(
          id: 'melody',
          title: 'Melodía Principal',
          instrumentIcon: 'music_note',
          volume: 0.9,
        ),
      ],
    );

    return ParsedScoreResult(
      package: songPackage,
      format: 'MusicXML',
      totalMeasures: measures.length,
      totalNotes: totalNotesCount,
      warnings: warnings,
    );
  }

  String _extractTitle(XmlDocument doc, String fallbackFileName) {
    final workTitle = doc
        .findAllElements('work-title')
        .firstOrNull
        ?.innerText
        .trim();
    if (workTitle != null && workTitle.isNotEmpty) return workTitle;

    final movementTitle = doc
        .findAllElements('movement-title')
        .firstOrNull
        ?.innerText
        .trim();
    if (movementTitle != null && movementTitle.isNotEmpty) return movementTitle;

    final clean = fallbackFileName.replaceAll(RegExp(r'\.[^.]+$'), '');
    return clean.isEmpty ? 'Partitura Importada' : clean;
  }

  String _extractComposer(XmlDocument doc) {
    for (final creator in doc.findAllElements('creator')) {
      if (creator.getAttribute('type') == 'composer') {
        final text = creator.innerText.trim();
        if (text.isNotEmpty) return text;
      }
    }
    final creator = doc
        .findAllElements('creator')
        .firstOrNull
        ?.innerText
        .trim();
    if (creator != null && creator.isNotEmpty) return creator;
    return 'Compositor Tradicional';
  }

  int _extractTempo(XmlDocument doc) {
    final soundNode = doc.findAllElements('sound').firstOrNull;
    final tempoAttr = soundNode?.getAttribute('tempo');
    if (tempoAttr != null) {
      final parsed = double.tryParse(tempoAttr);
      if (parsed != null && parsed > 20 && parsed < 300) {
        return parsed.round();
      }
    }

    final perMinute = doc
        .findAllElements('per-minute')
        .firstOrNull
        ?.innerText
        .trim();
    if (perMinute != null) {
      final parsed = int.tryParse(perMinute);
      if (parsed != null && parsed > 20 && parsed < 300) {
        return parsed;
      }
    }

    return 100;
  }

  TimeSignature _parseTimeSignature(XmlElement timeNode) {
    final symbol = timeNode.getAttribute('symbol')?.trim().toLowerCase();
    final beatsNode = timeNode.getElement('beats');
    final beatTypeNode = timeNode.getElement('beat-type');

    if (beatsNode == null && beatTypeNode == null) {
      if (symbol == 'cut') return const TimeSignature(2, 2);
      if (symbol == 'common') return TimeSignature.commonTime44;
    }

    final rawBeats = beatsNode?.innerText.trim() ?? '4';
    final int beats;
    if (rawBeats.contains('+')) {
      final sum = rawBeats
          .split('+')
          .map((p) => int.tryParse(p.trim()) ?? 0)
          .fold<int>(0, (acc, v) => acc + v);
      beats = sum > 0 ? sum : 4;
    } else {
      final parsed = int.tryParse(rawBeats) ?? 4;
      beats = parsed > 0 ? parsed : 4;
    }

    final rawBeatType =
        int.tryParse(beatTypeNode?.innerText.trim() ?? '4') ?? 4;
    final beatType = rawBeatType > 0 ? rawBeatType : 4;

    if (rawBeats.contains('+')) {
      final groups = rawBeats
          .split('+')
          .map((v) => int.tryParse(v.trim()) ?? 0)
          .toList();
      if (groups.every((v) => v > 0)) {
        return TimeSignature.withAdditiveGroups(beats, beatType, groups);
      }
    }
    if (beats == 4 && beatType == 4) return TimeSignature.commonTime44;
    if (beats == 3 && beatType == 4) return TimeSignature.waltzTime34;
    if (beats == 2 && beatType == 4) return TimeSignature.marchTime24;
    if (beats == 6 && beatType == 8) return TimeSignature.compoundTime68;
    if (beats == 9 && beatType == 8) return TimeSignature.compoundTime98;
    if (beats == 12 && beatType == 8) return TimeSignature.compoundTime128;
    if (beats == 5 && beatType == 4) return TimeSignature.complexTime54;
    return TimeSignature(beats, beatType);
  }

  String _parseSpelledPitch(
    XmlElement? pitchNode,
    int chromaticTranspose,
    int octaveTranspose, {
    bool? preferFlats,
  }) {
    if (pitchNode == null) return 'Do4';

    final stepStr =
        pitchNode.getElement('step')?.innerText.trim().toUpperCase() ?? 'C';
    final alterRaw =
        double.tryParse(
          pitchNode.getElement('alter')?.innerText.trim() ?? '0',
        ) ??
        0.0;
    final alter = alterRaw.round().clamp(
      SpelledPitch.minAlter,
      SpelledPitch.maxAlter,
    );
    final octave =
        (int.tryParse(
                  pitchNode.getElement('octave')?.innerText.trim() ?? '4',
                ) ??
                4)
            .clamp(SpelledPitch.minOctave, SpelledPitch.maxOctave);

    final pitchStep = PitchStep.values.firstWhere(
      (s) => s.letter == stepStr,
      orElse: () => PitchStep.c,
    );

    final rawSpelled = SpelledPitch(pitchStep, alter, octave);
    final totalSemitones = chromaticTranspose + (octaveTranspose * 12);
    if (totalSemitones == 0) {
      return rawSpelled.solfege;
    }
    return rawSpelled
        .transposeBySemitones(
          totalSemitones,
          preferFlats: preferFlats ?? (chromaticTranspose < 0),
        )
        .solfege;
  }
}
