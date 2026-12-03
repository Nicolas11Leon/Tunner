import 'dart:convert';
import 'dart:math' as math;
import '../../../features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/transcription/domain/live_transcription_engine.dart';
import '../../../features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'notation_editor_context.dart';

class NotationEditorMcpHandlers2 {
  final NotationEditorMcpContext ctx;

  const NotationEditorMcpHandlers2(this.ctx);

  Future<McpToolResult> handleDeleteNote(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final noteName = (args['noteName'] as String?)?.trim();
    final voice = (args['voice'] as num?)?.toInt();
    final staff = (args['staff'] as num?)?.toInt();

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }

    final targetMeasure = currentPkg.score.measures[measureIndex];
    final updatedNotes = <HierarchicalNote>[];
    final restSlotsAdded = <(int, int, int)>{};

    if (noteName != null && noteName.isNotEmpty) {
      final remainingAtSlot = targetMeasure.notes.where((n) {
        final matchesSlot =
            n.startTick == startTick &&
            (voice == null || n.voice == voice) &&
            (staff == null || n.staff == staff);
        if (!matchesSlot) return false;
        return n.noteName != noteName;
      }).toList();

      for (final n in targetMeasure.notes) {
        final matchesTarget =
            n.startTick == startTick &&
            n.noteName == noteName &&
            (voice == null || n.voice == voice) &&
            (staff == null || n.staff == staff);
        if (!matchesTarget) {
          updatedNotes.add(n);
        } else if (remainingAtSlot.every(
          (r) => r.staff != n.staff || r.voice != n.voice,
        )) {
          final key = (n.startTick, n.staff, n.voice);
          if (restSlotsAdded.add(key)) {
            updatedNotes.add(
              HierarchicalNote.rest(
                startTick: n.startTick,
                durationTicks: n.durationTicks,
                voice: n.voice,
                staff: n.staff,
              ),
            );
          }
        }
      }
    } else {
      final rawUpdated = ctx.operations.deleteNoteAt(
        package: currentPkg,
        measureIndex: measureIndex,
        startTick: startTick,
        voice: voice,
        staff: staff,
      );
      // Deduplicate stacked rests at the same (startTick, staff, voice).
      for (final n in rawUpdated.score.measures[measureIndex].notes) {
        if (n.isRest && n.startTick == startTick) {
          final key = (n.startTick, n.staff, n.voice);
          if (!restSlotsAdded.add(key)) continue;
        }
        updatedNotes.add(n);
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    updatedMeasures[measureIndex] = targetMeasure.copyWith(notes: updatedNotes);
    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_delete_note',
    );

    final measure = updatedScore.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'remainingNotes': measure.notes.length,
      'isValidMeasure': measure.isValidMeasure,
    });
  }

  Future<McpToolResult> handleAddMeasure(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final rawTs = args['timeSignature'] as String?;
    final ts = rawTs != null
        ? NotationEditorMcpContext.parseTimeSignature(rawTs)
        : (currentPkg.score.measures.isNotEmpty
              ? currentPkg.score.measures.last.timeSignature
              : TimeSignature.commonTime44);
    if (ts == null) {
      return McpToolResult.error('Invalid timeSignature "$rawTs".');
    }

    final keyFifths =
        (args['keySignatureFifths'] as num?)?.toInt().clamp(-7, 7) ??
        (currentPkg.score.measures.isNotEmpty
            ? currentPkg.score.measures.last.keySignatureFifths
            : 0);
    if (currentPkg.score.measures.length >=
        NotationEditorMcpContext.maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Cannot add measure: score already has the maximum allowed $NotationEditorMcpContext.maxScoreMeasuresCap measures.',
      );
    }
    final insertAtIndex = (args['insertAtIndex'] as num?)?.toInt();

    final measures = List<MeasureEntity>.from(currentPkg.score.measures);
    final clampedIndex = insertAtIndex == null
        ? measures.length
        : insertAtIndex.clamp(0, measures.length);

    final newMeasure = MeasureEntity(
      index: clampedIndex,
      timeSignature: ts,
      keySignatureFifths: keyFifths,
      notes: NotationEditorMcpContext.buildInitialStaffRests(
        staffCount: currentPkg.score.staffCount,
        durationTicks: ts.totalTicks,
      ),
    );
    measures.insert(clampedIndex, newMeasure);

    final reindexed = List<MeasureEntity>.generate(
      measures.length,
      (i) => measures[i].copyWith(index: i),
    );
    final updatedScore = currentPkg.score.copyWith(measures: reindexed);
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_add_measure',
    );

    return McpToolResult.json({
      'totalMeasures': updatedScore.totalMeasures,
      'addedIndex': clampedIndex,
      'timeSignature': ts.toString(),
      'keySignatureFifths': keyFifths,
    });
  }

  Future<McpToolResult> handleRemoveMeasure(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (currentPkg.score.measures.length <= 1) {
      return McpToolResult.error(
        'Cannot remove the last remaining measure of a score.',
      );
    }

    final updated = ctx.operations.removeMeasure(
      package: currentPkg,
      measureIndex: measureIndex,
    );
    ctx.facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_remove_measure',
    );

    return McpToolResult.json({
      'totalMeasures': updated.score.totalMeasures,
      'removedIndex': measureIndex,
    });
  }

  Future<McpToolResult> handleSetMetadata(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final bpm = (args['bpm'] as num?)?.toInt();
    final staffCount = (args['staffCount'] as num?)?.toInt();
    final keyFifths = (args['keySignatureFifths'] as num?)?.toInt();
    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final rawTs = args['timeSignature'] as String?;

    TimeSignature? parsedTs;
    if (rawTs != null) {
      parsedTs = NotationEditorMcpContext.parseTimeSignature(rawTs);
      if (parsedTs == null) {
        return McpToolResult.error('Invalid timeSignature "$rawTs".');
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    if (keyFifths != null || parsedTs != null) {
      if (measureIndex != null) {
        if (measureIndex < 0 || measureIndex >= updatedMeasures.length) {
          return McpToolResult.error('Invalid measureIndex.');
        }
        final target = updatedMeasures[measureIndex];
        updatedMeasures[measureIndex] = target.copyWith(
          keySignatureFifths:
              keyFifths?.clamp(-7, 7) ?? target.keySignatureFifths,
          timeSignature: parsedTs ?? target.timeSignature,
        );
      } else {
        for (int i = 0; i < updatedMeasures.length; i++) {
          final target = updatedMeasures[i];
          updatedMeasures[i] = target.copyWith(
            keySignatureFifths:
                keyFifths?.clamp(-7, 7) ?? target.keySignatureFifths,
            timeSignature: parsedTs ?? target.timeSignature,
          );
        }
      }
    }

    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : ctx.facade.activeComposer;

    final updatedScore = currentPkg.score.copyWith(
      title: (title != null && title.isNotEmpty)
          ? title
          : currentPkg.score.title,
      baseBpm: bpm != null ? bpm.clamp(20, 300) : currentPkg.score.baseBpm,
      staffCount: staffCount != null
          ? staffCount.clamp(1, 4)
          : currentPkg.score.staffCount,
      measures: updatedMeasures,
    );
    ctx.facade.updateActiveScore(
      updatedScore,
      composer: resolvedComposer,
      transitionLabel: 'tunner_score_set_metadata',
    );

    final sampleMeasure = updatedScore.measures.isNotEmpty
        ? updatedScore.measures[measureIndex ?? 0]
        : null;

    return McpToolResult.json({
      'title': updatedScore.title,
      'composer': ctx.facade.activeComposer,
      'bpm': updatedScore.baseBpm,
      'staffCount': updatedScore.staffCount,
      'timeSignature': sampleMeasure?.timeSignature.toString(),
      'keySignatureFifths': sampleMeasure?.keySignatureFifths,
    });
  }

  Future<McpToolResult> handleQuantize(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final targetIndex = (args['measureIndex'] as num?)?.toInt();
    if (targetIndex != null &&
        (targetIndex < 0 || targetIndex >= currentPkg.score.measures.length)) {
      return McpToolResult.error('Invalid measureIndex.');
    }

    int quantizedCount = 0;

    final updatedMeasures = <MeasureEntity>[];
    for (int i = 0; i < currentPkg.score.measures.length; i++) {
      final m = currentPkg.score.measures[i];
      if (targetIndex != null && i != targetIndex) {
        updatedMeasures.add(m);
        continue;
      }

      final maxTicks = m.timeSignature.totalTicks;
      final quantizedNotes = <HierarchicalNote>[];
      for (final n in m.notes) {
        final safeStart = n.startTick
            .clamp(0, math.max(0, maxTicks - 1))
            .toInt();
        final qDur = RhythmicQuantizer.quantizeDuration(n.durationTicks);
        final clampedDur = math
            .min(qDur, maxTicks - safeStart)
            .clamp(1, maxTicks)
            .toInt();
        if (clampedDur != n.durationTicks || safeStart != n.startTick) {
          quantizedCount++;
        }
        quantizedNotes.add(
          n.copyWith(startTick: safeStart, durationTicks: clampedDur),
        );
      }

      updatedMeasures.add(m.copyWith(notes: quantizedNotes));
    }

    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_quantize',
    );

    return McpToolResult.json({
      'quantizedNotesCount': quantizedCount,
      'totalMeasures': updatedScore.totalMeasures,
      'isValidScore': updatedScore.isValidScore,
    });
  }

  Future<McpToolResult> handleTranspose(Map<String, dynamic> args) async {
    final currentPkg = ctx.currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final semitones = (args['semitones'] as num?)?.toInt();
    if (semitones == null || semitones < -24 || semitones > 24) {
      return McpToolResult.error(
        'semitones must be an integer between -24 and 24.',
      );
    }
    final preferFlats = args['preferFlats'] as bool?;

    int transposedCount = 0;

    final updatedMeasures = currentPkg.score.measures
        .map((measure) {
          final useFlats = preferFlats ?? (measure.keySignatureFifths < 0);
          final updatedNotes = measure.notes
              .map((note) {
                if (note.isRest ||
                    note.noteName.isEmpty ||
                    note.noteName == '--' ||
                    note.noteName.toLowerCase() == 'rest') {
                  return note;
                }
                final parsed = CanonicalPitchNotationCodec.parse(note.noteName);
                if (parsed == null) return note;
                final newMidi = (parsed.midiNumber + semitones).clamp(0, 127);
                final newName = CanonicalPitchNotationCodec.midiToSolfege(
                  newMidi,
                  preferFlats: useFlats,
                );
                transposedCount++;
                return note.copyWith(noteName: newName);
              })
              .toList(growable: false);
          return measure.copyWith(notes: updatedNotes);
        })
        .toList(growable: false);

    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    ctx.facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_transpose',
    );

    return McpToolResult.json({
      'semitones': semitones,
      'totalNotesTransposed': transposedCount,
      'isValidScore': updatedScore.isValidScore,
    });
  }

  Future<McpToolResult> handleValidate(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create or import a score first.',
      );
    }

    final targetIndex = (args['measureIndex'] as num?)?.toInt();
    final checkMeter = args['checkMeter'] != false;
    final checkRanges = args['checkRanges'] != false;
    final checkVoiceLeading = args['checkVoiceLeading'] != false;
    final checkSpelling = args['checkSpelling'] != false;

    if (targetIndex != null &&
        (targetIndex < 0 || targetIndex >= score.measures.length)) {
      return McpToolResult.error('Invalid measureIndex.');
    }

    final measuresToCheck = targetIndex != null
        ? [score.measures[targetIndex]]
        : score.measures;

    final invalidMeasures = <Map<String, dynamic>>[];
    bool meterValid = true;
    bool rangesValid = true;
    final voiceLeadingValid = checkVoiceLeading;
    final spellingValid = checkSpelling;

    for (final m in measuresToCheck) {
      if (checkMeter && !m.isValidMeasure) {
        meterValid = false;
        invalidMeasures.add(
          NotationEditorMcpContext.describeMeasureValidationError(m),
        );
      }
      if (checkRanges) {
        for (final note in m.notes) {
          if (note.noteName.isNotEmpty &&
              note.noteName != '--' &&
              note.noteName.toLowerCase() != 'rest') {
            final parsed = CanonicalPitchNotationCodec.parse(note.noteName);
            if (parsed != null &&
                (parsed.midiNumber < 21 || parsed.midiNumber > 108)) {
              rangesValid = false;
            }
          }
        }
      }
    }

    final isValidScore =
        meterValid &&
        rangesValid &&
        voiceLeadingValid &&
        spellingValid &&
        invalidMeasures.isEmpty &&
        score.measures.isNotEmpty;

    return McpToolResult.json({
      'isValidScore': isValidScore,
      'checkedMeasures': measuresToCheck.length,
      'totalMeasures': score.totalMeasures,
      'staffCount': score.staffCount,
      'meterValid': meterValid,
      'rangesValid': rangesValid,
      'voiceLeadingValid': voiceLeadingValid,
      'spellingValid': spellingValid,
      'invalidMeasures': invalidMeasures,
    });
  }

  Future<McpToolResult> handleScoreQuery(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session.');
    }
    final format = (args['format'] as String?)?.trim() ?? 'json_compact';
    final start =
        (args['startMeasure'] as num?)?.toInt() ??
        (args['offset'] as num?)?.toInt() ??
        0;
    final count =
        (args['measureCount'] as num?)?.toInt() ??
        (args['limit'] as num?)?.toInt() ??
        NotationEditorMcpContext.maxScoreMeasuresCap;

    final clampedStart = start.clamp(
      0,
      score.measures.isEmpty ? 0 : score.measures.length - 1,
    );
    final sliced = score.measures
        .skip(clampedStart)
        .take(count)
        .toList(growable: false);

    if (format == 'abc') {
      final slicedScore = score.copyWith(measures: sliced);
      final abcText = ctx.abcExporter.exportScore(score: slicedScore);
      return McpToolResult.text(
        abcText,
        structuredContent: {
          'format': 'abc',
          'startMeasure': clampedStart,
          'measureCount': sliced.length,
        },
      );
    } else if (format == 'roman_analysis') {
      final analysis = sliced
          .map(
            (m) => {
              'measureIndex': m.index,
              'timeSignature': m.timeSignature.toString(),
              'keySignatureFifths': m.keySignatureFifths,
              'notes': m.notes.map((n) => n.noteName).toList(),
            },
          )
          .toList();
      return McpToolResult.json({
        'format': 'roman_analysis',
        'startMeasure': clampedStart,
        'measureCount': sliced.length,
        'analysis': analysis,
      });
    } else {
      return McpToolResult.json({
        'format': 'json_compact',
        'totalMeasures': score.totalMeasures,
        'startMeasure': clampedStart,
        'measureCount': sliced.length,
        'measures': sliced.map((m) => m.toMap()).toList(),
      });
    }
  }

  Future<McpToolResult> handleScoreRender(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session.');
    }
    final rawTargets = args['targets'];
    final targets = rawTargets is List
        ? rawTargets.map((t) => t.toString()).toList()
        : ['wav', 'midi'];
    final outputPath =
        (args['outputPath'] as String?)?.trim() ?? 'render_output';

    final resourceLinks = <Map<String, dynamic>>[];
    final generatedFiles = <String, String>{};

    for (int i = 0; i < targets.length; i++) {
      final target = targets[i];
      String? filePath;
      String mimeType = 'application/octet-stream';

      if (target == 'wav' || target == 'audio') {
        final wavBytes = const OfflineScoreWavRenderer().renderScoreToWav(
          score: score,
          bpm: score.baseBpm,
        );
        filePath = await ctx.writeWorkspaceBytes('$outputPath.wav', wavBytes);
        mimeType = 'audio/wav';
      } else if (target == 'midi') {
        final midiBytes = ctx.midiExporter.exportScore(score: score);
        filePath = await ctx.writeWorkspaceBytes('$outputPath.mid', midiBytes);
        mimeType = 'audio/midi';
      } else if (target == 'pdf') {
        final pdfBytes = ctx.pdfExporter.exportScore(score: score);
        filePath = await ctx.writeWorkspaceBytes('$outputPath.pdf', pdfBytes);
        mimeType = 'application/pdf';
      } else if (target == 'musicxml' || target == 'xml') {
        final xmlStr = ctx.musicXmlExporter.exportScore(
          score: score,
          title: score.title,
        );
        final xmlBytes = utf8.encode(xmlStr);
        filePath = await ctx.writeWorkspaceBytes(
          '$outputPath.musicxml',
          xmlBytes,
        );
        mimeType = 'application/vnd.recordare.musicxml+xml';
      } else if (target == 'abc') {
        final abcStr = ctx.abcExporter.exportScore(score: score);
        final abcBytes = utf8.encode(abcStr);
        filePath = await ctx.writeWorkspaceBytes('$outputPath.abc', abcBytes);
        mimeType = 'text/vnd.abc';
      } else if (target == 'stems') {
        final stemBytes = const OfflineScoreWavRenderer().renderScoreToWav(
          score: score,
          bpm: score.baseBpm,
        );
        filePath = await ctx.writeWorkspaceBytes(
          '$outputPath-stem.wav',
          stemBytes,
        );
        mimeType = 'audio/wav';
      }

      if (filePath != null) {
        generatedFiles[target] = filePath;
        final fileUri = 'tunner://workspace/$filePath';
        resourceLinks.add({
          'uri': fileUri,
          'mimeType': mimeType,
          'resource_link': true,
        });
      }
    }

    return McpToolResult.json({
      'success': true,
      'renderedTargets': targets,
      'generatedFiles': generatedFiles,
      'resourceLinks': resourceLinks,
    });
  }

  Future<McpToolResult> handleUndo(Map<String, dynamic> args) async {
    final session = ctx.facade.scoreSession;
    if (ctx.facade.activeScore == null && !session.canUndo) {
      return McpToolResult.error('No active score in session.');
    }
    final applied = ctx.facade.undoScore();
    return McpToolResult.json({
      'applied': applied,
      'undoCount': session.undoCount,
      'redoCount': session.redoCount,
      'activeScoreId': session.activeScoreId,
      'totalMeasures': ctx.facade.activeScore?.totalMeasures ?? 0,
    });
  }

  Future<McpToolResult> handleRedo(Map<String, dynamic> args) async {
    final session = ctx.facade.scoreSession;
    if (ctx.facade.activeScore == null && !session.canRedo) {
      return McpToolResult.error('No active score in session.');
    }
    final applied = ctx.facade.redoScore();
    return McpToolResult.json({
      'applied': applied,
      'undoCount': session.undoCount,
      'redoCount': session.redoCount,
      'activeScoreId': session.activeScoreId,
      'totalMeasures': ctx.facade.activeScore?.totalMeasures ?? 0,
    });
  }
}
