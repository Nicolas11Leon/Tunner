import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/sheet_music/domain/score_session.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../protocol/mcp_primitives.dart';
import 'notation_editor_context.dart';

class NotationEditorMcpHandlers4 {
  final NotationEditorMcpContext ctx;

  const NotationEditorMcpHandlers4(this.ctx);

  Future<McpToolResult> handleProjectNew(Map<String, dynamic> args) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    if (title.isEmpty) {
      return McpToolResult.error(
        'Parameter "title" must be a non-empty string.',
      );
    }

    final requestedScoreId = (args['scoreId'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final rawBpm = (args['bpm'] as num?)?.toInt() ?? 120;
    if (rawBpm < 20 || rawBpm > 300) {
      return McpToolResult.error(
        'Strict validation failed: "bpm" ($rawBpm) must be between 20 and 300.',
      );
    }

    final rawTimeSig = (args['timeSignature'] as String?)?.trim();
    final TimeSignature ts;
    if (rawTimeSig == null || rawTimeSig.isEmpty) {
      ts = TimeSignature.commonTime44;
    } else {
      try {
        ts = TimeSignature.parse(rawTimeSig);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid "timeSignature" "$rawTimeSig" ($e).',
        );
      }
    }

    final keyFifths = (args['keySignatureFifths'] as num?)?.toInt() ?? 0;
    if (keyFifths < -7 || keyFifths > 7) {
      return McpToolResult.error(
        'Strict validation failed: "keySignatureFifths" ($keyFifths) must be in [-7, 7].',
      );
    }

    final measureCount = (args['measureCount'] as num?)?.toInt() ?? 4;
    if (measureCount < 1 ||
        measureCount > NotationEditorMcpContext.maxScoreMeasuresCap) {
      return McpToolResult.error(
        'Strict validation failed: "measureCount" ($measureCount) must be between 1 and $NotationEditorMcpContext.maxScoreMeasuresCap.',
      );
    }

    final staffCount = (args['staffCount'] as num?)?.toInt() ?? 1;
    if (staffCount < 1 || staffCount > 16) {
      return McpToolResult.error(
        'Strict validation failed: "staffCount" ($staffCount) must be between 1 and 16.',
      );
    }

    final rawGenre = (args['genre'] as String?)?.trim();
    MusicGenre genre = MusicGenre.contemporary;
    if (rawGenre != null && rawGenre.isNotEmpty) {
      final matched = MusicGenre.values.where((g) => g.name == rawGenre);
      if (matched.isEmpty) {
        return McpToolResult.error(
          'Strict validation failed: unknown "genre" "$rawGenre".',
        );
      }
      genre = matched.first;
    }

    final rawDifficulty = (args['difficulty'] as String?)?.trim();
    SongDifficulty difficulty = SongDifficulty.intermediate;
    if (rawDifficulty != null && rawDifficulty.isNotEmpty) {
      final matched = SongDifficulty.values.where(
        (d) => d.name == rawDifficulty,
      );
      if (matched.isEmpty) {
        return McpToolResult.error(
          'Strict validation failed: unknown "difficulty" "$rawDifficulty".',
        );
      }
      difficulty = matched.first;
    }

    final measures = List<MeasureEntity>.generate(measureCount, (idx) {
      return MeasureEntity(
        index: idx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        ticksPerQuarter: ppq,
        notes: NotationEditorMcpContext.buildInitialStaffRests(
          staffCount: staffCount,
          durationTicks: ts.totalTicks960,
        ),
      );
    });

    final score = HierarchicalScore(
      title: title,
      baseBpm: rawBpm,
      measures: measures,
      staffCount: staffCount,
      schemaVersion: HierarchicalScore.currentSchemaVersion,
      ticksPerQuarter: ppq,
    );

    final newScoreId = (requestedScoreId != null && requestedScoreId.isNotEmpty)
        ? requestedScoreId
        : ctx.facade.scoreSession.allocateScoreId();
    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : ScoreSession.defaultComposer;

    final package = SongPackage(
      id: newScoreId,
      title: title,
      composer: resolvedComposer,
      genre: genre,
      difficulty: difficulty,
      defaultBpm: rawBpm,
      score: score,
      tracks: const <AudioTrack>[],
    );

    ctx.facade.setActiveScore(
      score,
      scoreId: newScoreId,
      composer: resolvedComposer,
      songPackage: package,
      transitionLabel: 'tunner_project_new',
    );

    return McpToolResult.json({
      'scoreId': ctx.facade.activeScoreId,
      'title': score.title,
      'composer': ctx.facade.activeComposer,
      'bpm': score.baseBpm,
      'timeSignature': ts.toString(),
      'keySignatureFifths': keyFifths,
      'staffCount': score.staffCount,
      'totalMeasures': score.totalMeasures,
      'ticksPerQuarter': score.ticksPerQuarter,
      'genre': genre.name,
      'difficulty': difficulty.name,
      'isValid': score.isValidScore,
    });
  }

  Future<McpToolResult> handlePartAdd(Map<String, dynamic> args) async {
    final activeEntry = ctx.facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final name = (args['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "name" must be a non-empty string.',
      );
    }

    final basePkg = activeEntry.toSongPackage();
    final existingTracks = List<AudioTrack>.from(basePkg.tracks);
    final rawPartId = (args['partId'] as String?)?.trim();
    final partId = (rawPartId != null && rawPartId.isNotEmpty)
        ? rawPartId
        : 'part_${existingTracks.length + 1}';

    if (existingTracks.any((t) => t.id == partId)) {
      return McpToolResult.error(
        'Strict validation failed: partId "$partId" already exists in active project.',
      );
    }

    final instrument =
        (args['instrument'] as String?)?.trim().isNotEmpty == true
        ? (args['instrument'] as String).trim()
        : 'piano';

    final rawClef = (args['clef'] as String?)?.trim().toLowerCase() ?? 'treble';
    ClefType? resolvedClef;
    for (final c in ClefType.values) {
      if (c.name == rawClef) {
        resolvedClef = c;
        break;
      }
    }
    if (resolvedClef == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid "clef" "$rawClef".',
      );
    }

    final volume = (args['volume'] as num?)?.toDouble() ?? 0.85;
    if (volume < 0.0 || volume > 1.0) {
      return McpToolResult.error(
        'Strict validation failed: "volume" ($volume) must be in [0.0, 1.0].',
      );
    }

    final assignedStaff = existingTracks.length + 1;
    if (assignedStaff > 16) {
      return McpToolResult.error(
        'Strict validation failed: maximum of 16 parts/staves exceeded.',
      );
    }

    final score = activeEntry.score;
    final newStaffCount = assignedStaff > score.staffCount
        ? assignedStaff
        : score.staffCount;
    final updatedMeasures = score.measures
        .map((m) {
          final hasStaffNotes = m.notes.any((n) => n.staff == assignedStaff);
          final notes = hasStaffNotes
              ? m.notes
              : <HierarchicalNote>[
                  ...m.notes,
                  HierarchicalNote.rest(
                    startTick: 0,
                    durationTicks: m.expectedTotalTicks,
                    voice: 1,
                    staff: assignedStaff,
                  ),
                ];
          return m.copyWith(
            notes: notes,
            clef: assignedStaff == 1 ? resolvedClef : m.clef,
          );
        })
        .toList(growable: false);

    final updatedScore = score.copyWith(
      staffCount: newStaffCount,
      measures: updatedMeasures,
    );
    existingTracks.add(
      AudioTrack(
        id: partId,
        title: name,
        instrumentIcon: instrument,
        volume: volume,
        // Un pentagrama con notas ya las reparte otra pista: no se le quitan.
        scoreStaff:
            score.measures.any(
              (m) => m.notes.any((n) => n.staff == assignedStaff && !n.isRest),
            )
            ? null
            : assignedStaff,
      ),
    );
    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: existingTracks,
    );

    ctx.facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_part_add',
    );

    return McpToolResult.json({
      'partId': partId,
      'name': name,
      'instrument': instrument,
      'clef': resolvedClef.name,
      'volume': volume,
      'staff': assignedStaff,
      'staffCount': updatedScore.staffCount,
      'partCount': existingTracks.length,
    });
  }

  Future<McpToolResult> handleNotesWrite(Map<String, dynamic> args) async {
    final activeEntry = ctx.facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final score = activeEntry.score;
    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= score.measures.length) {
      return McpToolResult.error(
        'Strict validation failed: measureIndex ($measureIndex) out of range [0, ${score.measures.length - 1}].',
      );
    }

    final package = activeEntry.toSongPackage();
    final partId = (args['partId'] as String?)?.trim();
    final int targetStaff;
    if (partId != null && partId.isNotEmpty) {
      final trackIdx = package.tracks.indexWhere((t) => t.id == partId);
      if (trackIdx == -1) {
        return McpToolResult.error(
          'Strict validation failed: unknown partId "$partId". Register it with tunner_part_add first.',
        );
      }
      targetStaff = trackIdx + 1;
    } else {
      final rawStaff = (args['staff'] as num?)?.toInt() ?? 1;
      if (rawStaff < 1 || rawStaff > score.staffCount) {
        return McpToolResult.error(
          'Strict validation failed: staff ($rawStaff) out of range [1, ${score.staffCount}].',
        );
      }
      targetStaff = rawStaff;
    }

    final voice = (args['voice'] as num?)?.toInt() ?? 1;
    if (voice < 1 || voice > 16) {
      return McpToolResult.error(
        'Strict validation failed: voice ($voice) must be in [1, 16].',
      );
    }

    final fillRests = args['fillRests'] as bool? ?? true;
    final rawNotes = args['notes'];
    if (rawNotes is! List || rawNotes.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "notes" must be a non-empty array.',
      );
    }

    final targetMeasure = score.measures[measureIndex];
    final maxTicks = targetMeasure.expectedTotalTicks;
    final measureTpq = targetMeasure.ticksPerQuarter;
    final generatedNotes = <HierarchicalNote>[];
    int cursor = 0;

    for (var i = 0; i < rawNotes.length; i++) {
      final rawItem = rawNotes[i];
      if (rawItem is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] must be an object.',
        );
      }

      final durationStr = (rawItem['duration'] as String?)?.trim() ?? '';
      final durationBase = parseNoteDurationBase(durationStr);
      if (durationBase == null) {
        return McpToolResult.error(
          'Strict validation failed: invalid duration "$durationStr" at notes[$i].',
        );
      }

      final dots = (rawItem['dots'] as num?)?.toInt() ?? 0;
      if (dots < 0 || dots > MusicalDuration.maxDots) {
        return McpToolResult.error(
          'Strict validation failed: dots ($dots) must be in [0, 2] at notes[$i].',
        );
      }

      TupletRatio? tuplet;
      if (rawItem['tuplet'] != null) {
        tuplet = parseTupletRatio(rawItem['tuplet']);
        if (tuplet == null) {
          return McpToolResult.error(
            'Strict validation failed: invalid tuplet at notes[$i]. Expected {actualNotes > 0, normalNotes > 0}.',
          );
        }
      }

      final musicalDuration = MusicalDuration(
        base: durationBase,
        dots: dots,
        tuplet: tuplet,
      );
      if (!musicalDuration.isExactTicks) {
        return McpToolResult.error(
          'Strict validation failed: duration "$durationStr" with dots=$dots and tuplet=$tuplet is not an exact integer tick count at PPQ=$ppq.',
        );
      }

      final int noteDurationTicks;
      if (measureTpq == ppq) {
        noteDurationTicks = musicalDuration.ticks;
      } else {
        if ((musicalDuration.ticks * measureTpq) % ppq != 0) {
          return McpToolResult.error(
            'Strict validation failed: duration "$durationStr" at notes[$i] cannot be represented exactly in measure ticksPerQuarter=$measureTpq.',
          );
        }
        noteDurationTicks = (musicalDuration.ticks * measureTpq) ~/ ppq;
      }

      if (cursor + noteDurationTicks > maxTicks) {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] (start=$cursor, duration=$noteDurationTicks) overflows measure $measureIndex bounds [0, $maxTicks). No silent clipping allowed.',
        );
      }

      final dynamicMarking = (rawItem['dynamic'] as String?)?.trim();
      int? velocity;
      if (dynamicMarking != null && dynamicMarking.isNotEmpty) {
        velocity = resolveDynamicVelocity(dynamicMarking);
        if (velocity == null) {
          return McpToolResult.error(
            'Strict validation failed: invalid dynamic "$dynamicMarking" at notes[$i].',
          );
        }
      }

      final articulation = (rawItem['articulation'] as String?)?.trim();
      if (articulation != null &&
          articulation.isNotEmpty &&
          !supportedArticulations.contains(articulation)) {
        return McpToolResult.error(
          'Strict validation failed: invalid articulation "$articulation" at notes[$i].',
        );
      }

      final lyric = rawItem['lyric'] as String?;
      final tieStart = rawItem['tieStart'] as bool? ?? false;
      final tieStop = rawItem['tieStop'] as bool? ?? false;

      final rawPitches = rawItem['pitches'];
      final rawPitch = (rawItem['pitch'] as String?)?.trim();
      if (rawPitches is List && rawPitches.isNotEmpty) {
        for (final p in rawPitches) {
          final pitchStr = (p as String?)?.trim() ?? '';
          if (pitchStr.isEmpty) {
            return McpToolResult.error(
              'Strict validation failed: empty pitch in pitches at notes[$i].',
            );
          }
          try {
            SpelledPitch.parse(pitchStr);
          } catch (e) {
            return McpToolResult.error(
              'Strict validation failed: invalid pitch "$pitchStr" at notes[$i] ($e). No silent fallbacks allowed.',
            );
          }
          generatedNotes.add(
            HierarchicalNote.note(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              noteName: pitchStr,
              tieStart: tieStart,
              tieStop: tieStop,
              voice: voice,
              staff: targetStaff,
              velocity: velocity,
              dynamicMarking: dynamicMarking,
              articulation: articulation,
              lyric: lyric,
            ),
          );
        }
      } else if (rawPitch != null && rawPitch.isNotEmpty) {
        final isRest = rawPitch == '--' || rawPitch.toLowerCase() == 'rest';
        if (isRest) {
          generatedNotes.add(
            HierarchicalNote.rest(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              voice: voice,
              staff: targetStaff,
            ),
          );
        } else {
          try {
            SpelledPitch.parse(rawPitch);
          } catch (e) {
            return McpToolResult.error(
              'Strict validation failed: invalid pitch "$rawPitch" at notes[$i] ($e). No silent fallbacks allowed.',
            );
          }
          generatedNotes.add(
            HierarchicalNote.note(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              noteName: rawPitch,
              tieStart: tieStart,
              tieStop: tieStop,
              voice: voice,
              staff: targetStaff,
              velocity: velocity,
              dynamicMarking: dynamicMarking,
              articulation: articulation,
              lyric: lyric,
            ),
          );
        }
      } else {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] must provide either "pitch" or non-empty "pitches".',
        );
      }

      cursor += noteDurationTicks;
    }

    if (fillRests && cursor < maxTicks) {
      generatedNotes.add(
        HierarchicalNote.rest(
          startTick: cursor,
          durationTicks: maxTicks - cursor,
          voice: voice,
          staff: targetStaff,
        ),
      );
    }

    final preservedNotes = targetMeasure.notes
        .where((n) => !(n.staff == targetStaff && n.voice == voice))
        .toList();
    final combinedNotes =
        <HierarchicalNote>[...preservedNotes, ...generatedNotes]..sort((a, b) {
          final tickComp = a.startTick.compareTo(b.startTick);
          if (tickComp != 0) return tickComp;
          final staffComp = a.staff.compareTo(b.staff);
          if (staffComp != 0) return staffComp;
          return a.voice.compareTo(b.voice);
        });

    final updatedMeasures = List<MeasureEntity>.from(score.measures);
    updatedMeasures[measureIndex] = targetMeasure.copyWith(
      notes: combinedNotes,
    );
    final updatedScore = score.copyWith(measures: updatedMeasures);

    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_notes_write',
    );

    final updatedMeasure = updatedScore.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'partId': partId,
      'staff': targetStaff,
      'voice': voice,
      'writtenEvents': rawNotes.length,
      'occupiedTicks': cursor,
      'expectedTotalTicks': maxTicks,
      'remainingTicks': maxTicks - cursor,
      'isValidMeasure': updatedMeasure.isValidMeasure,
    });
  }
}
