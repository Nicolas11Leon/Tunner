import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../features/sheet_music/domain/score_session.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'notation_editor_context.dart';

class NotationEditorMcpHandlers1 {
  final NotationEditorMcpContext ctx;

  const NotationEditorMcpHandlers1(this.ctx);

  Future<McpToolResult> handleChordsWrite(Map<String, dynamic> args) async {
    final activeEntry = ctx.facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final rawChords = args['chords'];
    if (rawChords is! List || rawChords.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "chords" must be a non-empty array.',
      );
    }

    final score = activeEntry.score;
    final entries = Map<int, ChordSymbol>.from(
      score.chordTrack?.entries ?? const <int, ChordSymbol>{},
    );
    final written = <Map<String, dynamic>>[];

    for (var i = 0; i < rawChords.length; i++) {
      final item = rawChords[i];
      if (item is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Strict validation failed: chords[$i] must be an object.',
        );
      }
      final measureIndex = (item['measureIndex'] as num?)?.toInt();
      if (measureIndex == null ||
          measureIndex < 0 ||
          measureIndex >= score.measures.length) {
        return McpToolResult.error(
          'Strict validation failed: chords[$i].measureIndex ($measureIndex) out of range [0, ${score.measures.length - 1}].',
        );
      }
      final rawSymbol = (item['symbol'] as String?)?.trim() ?? '';
      final ChordSymbol parsed;
      try {
        parsed = ChordSymbol.parse(rawSymbol);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid chord symbol "$rawSymbol" at chords[$i] ($e). No silent fallbacks allowed.',
        );
      }
      final measureNumber = measureIndex + 1;
      entries[measureNumber] = parsed;
      written.add({
        'measureIndex': measureIndex,
        'measureNumber': measureNumber,
        'symbol': parsed.rawSymbol,
        'root': parsed.root.spn,
        'quality': parsed.quality.name,
        'spelledNotes': parsed.spelledNotes
            .map((n) => n.spn)
            .toList(growable: false),
      });
    }

    final updatedScore = score.copyWith(
      chordTrack: ChordTrack(entries: entries),
    );
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_chords_write',
    );

    return McpToolResult.json({
      'writtenCount': written.length,
      'totalChordEntries': entries.length,
      'chords': written,
    });
  }

  Future<McpToolResult> handleScoreCreate(Map<String, dynamic> args) async {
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
        'Parameter "bpm" ($rawBpm) must be between 20 and 300 (strict validation: no clamping of 999 or out-of-range values).',
      );
    }
    final bpm = rawBpm;
    final ts = NotationEditorMcpContext.parseTimeSignature(
      args['timeSignature'] as String?,
    );
    if (ts == null) {
      return McpToolResult.error(
        'Invalid "timeSignature". Expected format like "4/4", "3/4", "2/4", "6/8".',
      );
    }
    final keyFifths = ((args['keySignatureFifths'] as num?)?.toInt() ?? 0)
        .clamp(-7, 7);
    final rawMeasureCount = (args['measureCount'] as num?)?.toInt() ?? 4;
    if (rawMeasureCount < 1 ||
        rawMeasureCount > NotationEditorMcpContext.maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Parameter "measureCount" ($rawMeasureCount) must be between 1 and $NotationEditorMcpContext.maxScoreMeasuresCap.',
      );
    }
    final measureCount = rawMeasureCount;
    final staffCount = ((args['staffCount'] as num?)?.toInt() ?? 1).clamp(1, 4);

    // Per-staff voice numbering starts independently at voice 1 for every staff.
    final measures = List<MeasureEntity>.generate(measureCount, (idx) {
      final notes = <HierarchicalNote>[];
      for (int s = 1; s <= staffCount; s++) {
        notes.add(
          HierarchicalNote.rest(
            startTick: 0,
            durationTicks: ts.totalTicks,
            voice: 1,
            staff: s,
          ),
        );
      }
      return MeasureEntity(
        index: idx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        notes: notes,
      );
    });

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: measures,
      staffCount: staffCount,
    );

    final newScoreId = (requestedScoreId != null && requestedScoreId.isNotEmpty)
        ? requestedScoreId
        : ctx.facade.scoreSession.allocateScoreId();
    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : ScoreSession.defaultComposer;
    ctx.facade.setActiveScore(
      score,
      scoreId: newScoreId,
      composer: resolvedComposer,
      transitionLabel: 'tunner_score_create',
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
      'isValid': score.isValidScore,
    });
  }

  Future<McpToolResult> handleGetMeasure(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create or import a score first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= score.measures.length) {
      return McpToolResult.error(
        'measureIndex out of range (0..${score.measures.length - 1}).',
      );
    }

    final m = score.measures[measureIndex];
    final occupiedTicks = NotationEditorMcpContext.countOccupiedTicks(m);
    return McpToolResult.json({
      'index': m.index,
      'timeSignature': m.timeSignature.toString(),
      'totalTicks': m.expectedTotalTicks,
      'ticksPerQuarter': m.ticksPerQuarter,
      'keySignatureFifths': m.keySignatureFifths,
      'isValidMeasure': m.isValidMeasure,
      'occupiedTicks': occupiedTicks,
      'notes': m.notes.map((n) => n.toMap()).toList(growable: false),
    });
  }

  Future<McpToolResult> handleInsertNote(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final durationTicks = (args['durationTicks'] as num?)?.toInt();
    final noteName = (args['noteName'] as String?)?.trim();
    final voice = ((args['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
    final staff = ((args['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
    final isTied = args['isTied'] as bool? ?? false;

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }
    if (durationTicks == null || durationTicks <= 0) {
      return McpToolResult.error('durationTicks must be > 0.');
    }
    if (noteName == null || noteName.isEmpty) {
      return McpToolResult.error(
        'noteName must be a non-empty string (use "--" for rest).',
      );
    }
    if (noteName != '--' && noteName.toLowerCase() != 'rest') {
      try {
        SpelledPitch.parse(noteName);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid pitch "$noteName" ($e). No silent fallbacks allowed.',
        );
      }
    }

    final targetMeasure = currentPkg.score.measures[measureIndex];
    final maxTicks = targetMeasure.timeSignature.totalTicks;
    if (startTick >= maxTicks || startTick + durationTicks > maxTicks) {
      return McpToolResult.error(
        'Strict validation failed: note [startTick: $startTick, duration: $durationTicks] overflows measure bounds [0, $maxTicks). No silent truncation/clipping allowed.',
      );
    }

    final updated = ctx.operations.insertOrUpdateNote(
      package: currentPkg,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
      voice: voice,
      staff: staff,
      isTied: isTied,
    );
    ctx.facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_insert_note',
    );

    final measure = updated.score.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'isValidMeasure': measure.isValidMeasure,
      'notesCount': measure.notes.length,
      'staffCount': updated.score.staffCount,
    });
  }

  Future<McpToolResult> handleInsertChord(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final durationTicks = (args['durationTicks'] as num?)?.toInt();
    final rawNames = args['noteNames'];
    final voice = ((args['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
    final staff = ((args['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
    final isTied = args['isTied'] as bool? ?? false;

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }
    if (durationTicks == null || durationTicks <= 0) {
      return McpToolResult.error('durationTicks must be > 0.');
    }
    if (rawNames is! List || rawNames.isEmpty) {
      return McpToolResult.error(
        'noteNames must be a non-empty array of note strings.',
      );
    }

    final noteNames = rawNames
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    final updated = ctx.operations.insertChordNotes(
      package: currentPkg,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteNames: noteNames,
      voice: voice,
      staff: staff,
      isTied: isTied,
    );
    ctx.facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_insert_chord',
    );

    final measure = updated.score.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'insertedCount': noteNames.length,
      'isValidMeasure': measure.isValidMeasure,
      'staffCount': updated.score.staffCount,
    });
  }

  Future<McpToolResult> handleComposeMeasures(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final rawMeasures = args['measures'];
    if (rawMeasures is! List || rawMeasures.isEmpty) {
      return McpToolResult.error(
        'Parameter "measures" must be a non-empty array.',
      );
    }
    if (rawMeasures.length > NotationEditorMcpContext.maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Parameter "measures" length (${rawMeasures.length}) exceeds maximum cap of $NotationEditorMcpContext.maxScoreMeasuresCap.',
      );
    }

    for (int i = 0; i < rawMeasures.length; i++) {
      final item = rawMeasures[i];
      if (item is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Each entry in "measures" must be an object.',
        );
      }
      final targetIdx = (item['index'] as num?)?.toInt() ?? i;
      if (targetIdx < 0) {
        return McpToolResult.error('Measure index must be >= 0.');
      }
      if (targetIdx >= NotationEditorMcpContext.maxScoreMeasuresCap) {
        throw McpException.invalidParams(
          'Measure index ($targetIdx) exceeds maximum cap of ${NotationEditorMcpContext.maxScoreMeasuresCap - 1} ($NotationEditorMcpContext.maxScoreMeasuresCap measures max).',
        );
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    int maxStaff = currentPkg.score.staffCount;

    for (int i = 0; i < rawMeasures.length; i++) {
      final item = rawMeasures[i] as Map<String, dynamic>;
      final targetIdx = (item['index'] as num?)?.toInt() ?? i;

      // Ensure list grows if composing beyond current measure count.
      while (updatedMeasures.length <= targetIdx) {
        final templateTs = updatedMeasures.isNotEmpty
            ? updatedMeasures.last.timeSignature
            : TimeSignature.commonTime44;
        final templateKey = updatedMeasures.isNotEmpty
            ? updatedMeasures.last.keySignatureFifths
            : 0;
        updatedMeasures.add(
          MeasureEntity(
            index: updatedMeasures.length,
            timeSignature: templateTs,
            keySignatureFifths: templateKey,
            notes: NotationEditorMcpContext.buildInitialStaffRests(
              staffCount: maxStaff,
              durationTicks: templateTs.totalTicks,
            ),
          ),
        );
      }

      final existing = updatedMeasures[targetIdx];
      final rawTs = item['timeSignature'] as String?;
      final ts = rawTs != null
          ? NotationEditorMcpContext.parseTimeSignature(rawTs)
          : existing.timeSignature;
      if (ts == null) {
        return McpToolResult.error(
          'Invalid timeSignature "$rawTs" at measure $targetIdx.',
        );
      }
      final keyFifths =
          (item['keySignatureFifths'] as num?)?.toInt().clamp(-7, 7) ??
          existing.keySignatureFifths;

      final rawEvents = item['events'];
      final builtNotes = <HierarchicalNote>[];
      if (rawEvents is List) {
        for (final ev in rawEvents) {
          if (ev is! Map<String, dynamic>) continue;
          final startTick = (ev['startTick'] as num?)?.toInt() ?? 0;
          final durationTicks = (ev['durationTicks'] as num?)?.toInt() ?? 4;
          final voice = ((ev['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
          final staff = ((ev['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
          final isTied = ev['isTied'] as bool? ?? false;
          final isRestFlag = ev['isRest'] as bool? ?? false;
          if (staff > maxStaff) maxStaff = staff;

          final rawNotesList = ev['notes'];
          final singleNoteName = (ev['noteName'] as String?)?.trim();

          if (isRestFlag) {
            builtNotes.add(
              HierarchicalNote.rest(
                startTick: startTick,
                durationTicks: durationTicks,
                voice: voice,
                staff: staff,
              ),
            );
          } else if (rawNotesList is List && rawNotesList.isNotEmpty) {
            final cleanNotes = rawNotesList
                .map((n) => n.toString().trim())
                .where((n) => n.isNotEmpty)
                .toList(growable: false);
            if (cleanNotes.isEmpty ||
                (cleanNotes.length == 1 && cleanNotes.first == '--')) {
              builtNotes.add(
                HierarchicalNote.rest(
                  startTick: startTick,
                  durationTicks: durationTicks,
                  voice: voice,
                  staff: staff,
                ),
              );
            } else {
              for (final name in cleanNotes) {
                if (name == '--') continue;
                builtNotes.add(
                  HierarchicalNote.note(
                    startTick: startTick,
                    durationTicks: durationTicks,
                    noteName: name,
                    isTied: isTied,
                    voice: voice,
                    staff: staff,
                  ),
                );
              }
            }
          } else if (singleNoteName != null &&
              singleNoteName.isNotEmpty &&
              singleNoteName != '--') {
            builtNotes.add(
              HierarchicalNote.note(
                startTick: startTick,
                durationTicks: durationTicks,
                noteName: singleNoteName,
                isTied: isTied,
                voice: voice,
                staff: staff,
              ),
            );
          } else {
            builtNotes.add(
              HierarchicalNote.rest(
                startTick: startTick,
                durationTicks: durationTicks,
                voice: voice,
                staff: staff,
              ),
            );
          }
        }
      }

      builtNotes.sort((a, b) {
        final tickCmp = a.startTick.compareTo(b.startTick);
        if (tickCmp != 0) return tickCmp;
        final staffCmp = a.staff.compareTo(b.staff);
        if (staffCmp != 0) return staffCmp;
        final voiceCmp = a.voice.compareTo(b.voice);
        if (voiceCmp != 0) return voiceCmp;
        return a.noteName.compareTo(b.noteName);
      });

      updatedMeasures[targetIdx] = MeasureEntity(
        index: targetIdx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        notes: builtNotes.isNotEmpty
            ? builtNotes
            : NotationEditorMcpContext.buildInitialStaffRests(
                staffCount: maxStaff,
                durationTicks: ts.totalTicks,
              ),
      );
    }

    final updatedScore = currentPkg.score.copyWith(
      measures: updatedMeasures,
      staffCount: maxStaff,
    );
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_compose_measures',
    );

    int totalNotes = 0;
    final validationErrors = <Map<String, dynamic>>[];
    for (final m in updatedScore.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
      if (!m.isValidMeasure) {
        validationErrors.add(
          NotationEditorMcpContext.describeMeasureValidationError(m),
        );
      }
    }

    return McpToolResult.json({
      'totalMeasures': updatedScore.totalMeasures,
      'totalNotes': totalNotes,
      'staffCount': updatedScore.staffCount,
      'isValidScore': updatedScore.isValidScore,
      'validationErrors': validationErrors,
    });
  }
}
