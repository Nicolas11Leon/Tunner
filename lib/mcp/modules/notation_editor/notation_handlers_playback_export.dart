import 'dart:convert';
import 'dart:math' as math;
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../features/harmony_chords/domain/groove_generator_engine.dart';
import '../../../features/harmony_chords/domain/harmonization_engine.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/sheet_music/domain/score_playback_coordinator.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/universal_importer/domain/canonical_pdf_exporter.dart';
import '../../../features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import '../../protocol/mcp_primitives.dart';
import 'notation_editor_context.dart';

class NotationEditorMcpHandlers3 {
  final NotationEditorMcpContext ctx;

  const NotationEditorMcpHandlers3(this.ctx);

  Future<McpToolResult> handlePreviewNote(Map<String, dynamic> args) async {
    final noteName = (args['noteName'] as String?)?.trim() ?? '';
    final durationSeconds =
        ((args['durationSeconds'] as num?)?.toDouble() ?? 0.35).clamp(
          0.05,
          5.0,
        );
    final velocity = ((args['velocity'] as num?)?.toDouble() ?? 0.8).clamp(
      0.05,
      1.0,
    );

    final midi = ScorePlaybackCoordinator.noteNameToMidi(noteName);
    if (midi < 0) {
      return McpToolResult.error('Unrecognized note name: "$noteName".');
    }

    final freq = CanonicalPitchNotationCodec.midiToFrequency(midi);
    ctx.facade.root.scorePlaybackCoordinator.previewNote(
      HierarchicalNote.note(startTick: 0, durationTicks: 4, noteName: noteName),
      durationSeconds: durationSeconds,
      velocity: velocity,
    );

    return McpToolResult.json({
      'noteName': noteName,
      'midiNumber': midi,
      'frequencyHz': double.parse(freq.toStringAsFixed(4)),
      'played': true,
    });
  }

  Future<McpToolResult> handlePlay(Map<String, dynamic> args) async {
    final scoreId = (args['scoreId'] as String?)?.trim();
    final startMeasure = (args['startMeasure'] as num?)?.toInt() ?? 0;
    final startSubTick = (args['startSubTick'] as num?)?.toInt() ?? 0;
    final bpm = (args['bpm'] as num?)?.toDouble();

    try {
      final status = ctx.facade.playActiveScore(
        scoreId: scoreId,
        startMeasure: startMeasure,
        startSubTick: startSubTick,
        bpm: bpm,
      );
      return McpToolResult.json(
        status,
        summary:
            'Playing "${status['activeScoreTitle']}" at ${status['bpm']} BPM (measure ${status['measureIndex']}).',
      );
    } on StateError catch (e) {
      return McpToolResult.error(e.message);
    }
  }

  Future<McpToolResult> handleStop(Map<String, dynamic> args) async {
    final pause = args['pause'] == true;
    final status = ctx.facade.stopPlayback(pause: pause);
    return McpToolResult.json(
      status,
      summary: pause ? 'Playback paused.' : 'Playback stopped.',
    );
  }

  Future<McpToolResult> handlePlaybackStatus(Map<String, dynamic> args) async {
    final status = ctx.facade.getPlaybackStatus();
    return McpToolResult.json(
      status,
      summary: status['isPlaying'] == true
          ? 'Playing "${status['activeScoreTitle']}" at ${status['bpm']} BPM.'
          : 'Playback stopped.',
    );
  }

  Future<McpToolResult> handleExportMusicXml(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final xml = ctx.musicXmlExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : ctx.facade.activeComposer,
    );
    final bytes = utf8.encode(xml);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await ctx.writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'xml': xml,
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'staffCount': score.staffCount,
    });
  }

  Future<McpToolResult> handleExportMidi(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final outputPath = (args['outputPath'] as String?)?.trim();
    final programNumber = ((args['programNumber'] as num?)?.toInt() ?? 0).clamp(
      0,
      127,
    );
    final bpm = ((args['bpm'] as num?)?.toInt() ?? score.baseBpm).clamp(
      20,
      300,
    );
    final format = (args['format'] as num?)?.toInt();

    Map<int, int>? staffPrograms;
    final rawStaffPrograms = args['staffProgramNumbers'];
    if (rawStaffPrograms is Map) {
      staffPrograms = <int, int>{};
      for (final entry in rawStaffPrograms.entries) {
        final staffKey = int.tryParse(entry.key.toString());
        final progVal = (entry.value as num?)?.toInt();
        if (staffKey != null && progVal != null) {
          staffPrograms[staffKey] = progVal.clamp(0, 127);
        }
      }
    }

    final activeTracks = ctx.facade.scoreSession.activeEntry
        ?.toSongPackage()
        .tracks;
    final percussionStaves = <int>{};
    if (activeTracks != null) {
      for (int i = 0; i < activeTracks.length; i++) {
        final t = activeTracks[i];
        if (t.isPercussion || t.midiChannel == 10) {
          percussionStaves.add(i + 1);
        }
      }
    }

    final bytes = ctx.midiExporter.exportScore(
      score: score,
      bpm: bpm,
      trackName: score.title,
      programNumber: programNumber,
      format: format,
      staffProgramNumbers: staffPrograms,
      percussionStaves: percussionStaves.isEmpty ? null : percussionStaves,
    );

    final actualFormat = bytes.length >= 10
        ? ((bytes[8] << 8) | bytes[9])
        : (format ?? 0);
    final trackCount = bytes.length >= 12 ? ((bytes[10] << 8) | bytes[11]) : 1;

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await ctx.writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'base64': base64Encode(bytes),
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'format': actualFormat,
      'trackCount': trackCount,
    });
  }

  Future<McpToolResult> handleExportAbc(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final abc = ctx.abcExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : ctx.facade.activeComposer,
    );
    final bytes = utf8.encode(abc);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await ctx.writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'abc': abc,
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
    });
  }

  Future<McpToolResult> handleExportPdf(Map<String, dynamic> args) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final bytes = ctx.pdfExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : ctx.facade.activeComposer,
    );

    final totalMeasures = score.measures.isNotEmpty ? score.measures.length : 1;
    final totalSystems =
        (totalMeasures + CanonicalPdfExporter.measuresPerSystem - 1) ~/
        CanonicalPdfExporter.measuresPerSystem;
    final pagesEstimate = math.max(1, (totalSystems + 5) ~/ 6);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await ctx.writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'base64': base64Encode(bytes),
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'pagesEstimate': pagesEstimate,
    });
  }

  Future<McpToolResult> handleHarmonize(Map<String, dynamic> args) async {
    final activeEntry = ctx.facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active score in ScoreSession. Create or load a score before calling tunner_harmonize.',
      );
    }

    final rawStyle = (args['style'] as String?)?.trim() ?? '';
    final style = HarmonizationStyle.tryParse(rawStyle);
    if (style == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid harmonization style "$rawStyle". Allowed: chorale, block, alberti, waltz, arpeggio, bass.',
      );
    }

    final sourceStaff = (args['sourceStaff'] as num?)?.toInt() ?? 1;
    if (sourceStaff < 1 || sourceStaff > 16) {
      return McpToolResult.error(
        'Strict validation failed: "sourceStaff" must be between 1 and 16.',
      );
    }

    final isMinorMode = args['isMinorMode'] as bool? ?? false;
    final rawChords = args['chords'] as List<dynamic>?;
    final explicitChords = rawChords?.map((c) => c.toString().trim()).toList();
    if (explicitChords != null) {
      for (final c in explicitChords) {
        try {
          ChordSymbol.parse(c);
        } on FormatException catch (e) {
          return McpToolResult.error(
            'Strict validation failed: invalid chord "$c" (${e.message}).',
          );
        }
      }
    }

    const engine = HarmonizationEngine();
    final result = engine.harmonize(
      sourceMeasures: activeEntry.score.measures,
      style: style,
      sourceStaff: sourceStaff,
      explicitChords: explicitChords,
      isMinorMode: isMinorMode,
    );

    final newStaffCount = math.max(
      activeEntry.score.staffCount,
      result.addedStaffCount,
    );
    final updatedScore = activeEntry.score.copyWith(
      staffCount: newStaffCount,
      measures: result.measures,
    );

    final basePkg = activeEntry.toSongPackage();
    final updatedTracks = List<AudioTrack>.from(basePkg.tracks);
    while (updatedTracks.length < newStaffCount) {
      final idx = updatedTracks.length;
      final partTitle = idx < result.partNames.length
          ? result.partNames[idx]
          : 'Part ${idx + 1}';
      updatedTracks.add(
        AudioTrack(
          id: 'harm_part_${idx + 1}',
          title: partTitle,
          instrumentIcon: style == HarmonizationStyle.chorale
              ? 'voice'
              : (style == HarmonizationStyle.bass ? 'bass' : 'piano'),
          volume: 0.80,
          scoreStaff: idx + 1,
        ),
      );
    }

    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: updatedTracks,
    );
    ctx.facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_harmonize',
    );

    return McpToolResult.json({
      'style': style.name,
      'staffCount': updatedScore.staffCount,
      'measureCount': updatedScore.measures.length,
      'chordProgression': result.chordProgression,
      'partNames': result.partNames,
      ...result.diagnostics.toJson(),
    });
  }

  Future<McpToolResult> handleGrooveGenerate(Map<String, dynamic> args) async {
    final activeEntry = ctx.facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active score in ScoreSession. Create or load a score before calling tunner_groove_generate.',
      );
    }

    final rawStyle = (args['style'] as String?)?.trim() ?? '';
    final style = GrooveStyle.tryParse(rawStyle);
    if (style == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid groove style "$rawStyle". Allowed: root_fifth, walking, rock_8, bossa, waltz.',
      );
    }

    final includeBass = args['includeBass'] as bool? ?? true;
    final includeDrums = args['includeDrums'] as bool? ?? true;
    if (!includeBass && !includeDrums) {
      return McpToolResult.error(
        'Strict validation failed: at least one of includeBass or includeDrums must be true.',
      );
    }

    final rawChords = args['chords'] as List<dynamic>?;
    final chords = rawChords?.map((c) => c.toString().trim()).toList();
    if (chords != null) {
      for (final c in chords) {
        try {
          ChordSymbol.parse(c);
        } on FormatException catch (e) {
          return McpToolResult.error(
            'Strict validation failed: invalid chord "$c" (${e.message}).',
          );
        }
      }
    }

    final basePkg = activeEntry.toSongPackage();
    final updatedTracks = List<AudioTrack>.from(basePkg.tracks);
    final score = activeEntry.score;

    // Primer pentagrama libre: una pista puede ocupar más de uno (piano).
    final freeStaff = math.max(score.staffCount, updatedTracks.length) + 1;
    final int bassStaff = includeBass ? freeStaff : -1;
    if (includeBass) {
      updatedTracks.add(
        AudioTrack(
          id: 'groove_bass_${style.wireName}',
          title: 'Groove Bass (${style.wireName})',
          instrumentIcon: 'bass',
          volume: 0.85,
          scoreStaff: bassStaff,
        ),
      );
    }

    final int drumStaff = includeDrums
        ? (includeBass ? bassStaff + 1 : freeStaff)
        : -1;
    if (includeDrums) {
      updatedTracks.add(
        AudioTrack(
          id: 'groove_drums_${style.wireName}',
          title: 'Groove Drums (${style.wireName})',
          instrumentIcon: 'drums',
          volume: 0.85,
          midiChannel: 10,
          isPercussion: true,
          scoreStaff: drumStaff,
        ),
      );
    }

    const engine = GrooveGeneratorEngine();
    final result = engine.generate(
      style: style,
      templateMeasures: score.measures,
      chords: chords,
      bassStaff: includeBass ? bassStaff : 2,
      drumStaff: includeDrums ? drumStaff : 3,
    );

    final updatedMeasures = <MeasureEntity>[];
    for (int i = 0; i < score.measures.length; i++) {
      final m = score.measures[i];
      final combined = <HierarchicalNote>[
        ...m.notes,
        if (includeBass) ...result.bassMeasures[i].notes,
        if (includeDrums) ...result.drumMeasures[i].notes,
      ];
      updatedMeasures.add(m.copyWith(notes: combined));
    }

    final newStaffCount = [
      score.staffCount,
      bassStaff,
      drumStaff,
    ].reduce(math.max);
    final updatedScore = score.copyWith(
      staffCount: newStaffCount,
      measures: updatedMeasures,
    );
    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: updatedTracks,
    );

    ctx.facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_groove_generate',
    );

    return McpToolResult.json({
      'style': style.wireName,
      'staffCount': updatedScore.staffCount,
      'measureCount': updatedScore.measures.length,
      'chordProgression': result.chordProgression,
      if (includeBass) 'bassStaff': bassStaff,
      if (includeDrums) 'drumStaff': drumStaff,
      'drumMidiChannel': result.drumMidiChannel,
      'bassMidiProgram': result.bassMidiProgram,
    });
  }
}
