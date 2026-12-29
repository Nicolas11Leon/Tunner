import 'dart:io';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/modular_rack/domain/module_connection.dart';
import '../../../features/project_format/domain/patchbay_routing_connection.dart';
import '../../../features/project_format/domain/tunner_project_package.dart';
import '../../../features/project_format/domain/tunner_tool_preset.dart';
import '../../../features/song_library/domain/song_decomposer_service.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'project_library_context.dart';

class ProjectLibraryMcpHandlers1 {
  final ProjectLibraryMcpContext ctx;

  const ProjectLibraryMcpHandlers1(this.ctx);

  McpToolDefinition buildProjectSaveTool() => McpToolDefinition(
    name: 'tunner_project_save',
    description:
        'Saves a binary .tunner project package safely inside the workspace directory, embedding the active score and modular rack configuration.',
    inputSchema: {
      'type': 'object',
      'required': ['relativePath'],
      'properties': {
        'relativePath': {'type': 'string'},
        'projectName': {'type': 'string'},
        'author': {'type': 'string'},
        'masterBpm': {'type': 'number', 'minimum': 20.0, 'maximum': 300.0},
        'referenceA4Hz': {'type': 'number', 'minimum': 350.0, 'maximum': 500.0},
        'musicalKey': {'type': 'string'},
        'notes': {'type': 'string'},
      },
    },
    handler: handleProjectSave,
  );

  McpToolDefinition buildProjectLoadTool() => McpToolDefinition(
    name: 'tunner_project_load',
    description:
        'Loads a binary .tunner project package from the workspace directory, updates active project state, and optionally loads its first embedded score.',
    inputSchema: {
      'type': 'object',
      'required': ['relativePath'],
      'properties': {
        'relativePath': {'type': 'string'},
        'loadFirstScore': {'type': 'boolean'},
      },
    },
    handler: handleProjectLoad,
  );

  Future<McpToolResult> handleProjectSave(Map<String, dynamic> args) async {
    final rawRelativePath = (args['relativePath'] as String?)?.trim() ?? '';
    if (rawRelativePath.isEmpty) {
      return McpToolResult.error(
        'Parameter "relativePath" must be a non-empty string.',
      );
    }
    final relativePath = ctx.facade.pathGuard.resolveRelativePath(
      rawRelativePath,
    );

    final existing = ctx.facade.activeProject;
    final nowMicros = DateTime.now().microsecondsSinceEpoch;

    final projectName =
        (args['projectName'] as String?)?.trim().isNotEmpty == true
        ? (args['projectName'] as String).trim()
        : (existing?.projectName ??
              ctx.facade.activeScore?.title ??
              'Tunner Session Project');
    final author = (args['author'] as String?)?.trim().isNotEmpty == true
        ? (args['author'] as String).trim()
        : (existing?.author ?? 'Tunner Artist');
    final masterBpm =
        ((args['masterBpm'] as num?)?.toDouble() ??
                existing?.masterBpm ??
                ctx.facade.activeScore?.baseBpm.toDouble() ??
                120.0)
            .clamp(20.0, 300.0);
    final referenceA4Hz =
        ((args['referenceA4Hz'] as num?)?.toDouble() ??
                existing?.referenceA4Hz ??
                440.0)
            .clamp(350.0, 500.0);
    final musicalKey =
        (args['musicalKey'] as String?)?.trim().isNotEmpty == true
        ? (args['musicalKey'] as String).trim()
        : (existing?.musicalKey ?? 'C Major');
    final notes = (args['notes'] as String?) ?? existing?.notes ?? '';

    final rackModules = ctx.facade.modularRackController.activeModules;
    final tools = rackModules.isNotEmpty
        ? rackModules
              .map((m) => TunnerToolPreset.fromModule(m))
              .toList(growable: false)
        : (existing?.tools ?? const <TunnerToolPreset>[]);

    final rackConns = ctx.facade.modularRackController.activeConnections;
    final patchConnections = rackConns.isNotEmpty
        ? rackConns
              .map(
                (c) => PatchbayRoutingConnection(
                  connectionId: c.connectionId,
                  sourceModuleId: c.sourcePort.ownerModuleId,
                  sourcePortId: c.sourcePort.id,
                  destinationModuleId: c.destinationPort?.ownerModuleId,
                  destinationPortId: c.destinationPort?.id,
                  signalType: c.signalType,
                  isBroadcast: c.scope == ConnectionScope.broadcast,
                ),
              )
              .toList(growable: false)
        : (existing?.patchConnections ?? const <PatchbayRoutingConnection>[]);

    final songPackages = <SongPackage>[];
    final activeScore = ctx.facade.activeScore;
    if (activeScore != null) {
      if (ctx.activeSongPackage != null &&
          ctx.activeSongPackage!.score.title == activeScore.title) {
        songPackages.add(ctx.activeSongPackage!.copyWith(score: activeScore));
      } else {
        final activeEntry = ctx.facade.scoreSession.activeEntry;
        songPackages.add(
          SongPackage(
            id: activeEntry?.scoreId ?? 'score_$nowMicros',
            title: activeScore.title,
            composer: activeEntry?.composer ?? author,
            genre: MusicGenre.classical,
            difficulty: SongDifficulty.intermediate,
            defaultBpm: activeScore.baseBpm,
            score: activeScore,
            tracks: const [
              AudioTrack(
                id: 'main_score',
                title: 'Main Score',
                instrumentIcon: 'piano',
                volume: 0.9,
              ),
            ],
          ),
        );
      }
    } else if (existing != null) {
      songPackages.addAll(existing.songPackages);
    }

    final project = TunnerProjectPackage(
      formatVersion: existing?.formatVersion ?? 1,
      projectId: existing?.projectId ?? 'proj_$nowMicros',
      projectName: projectName,
      author: author,
      masterBpm: masterBpm,
      referenceA4Hz: referenceA4Hz,
      musicalKey: musicalKey,
      notes: notes,
      tools: tools,
      patchConnections: patchConnections,
      songPackages: songPackages,
      createdAtMicros: existing?.createdAtMicros ?? nowMicros,
      updatedAtMicros: nowMicros,
    );

    try {
      await ctx.storage.saveProject(relativePath, project);
    } on FileSystemException catch (e) {
      if (e.message.contains('Path Traversal') ||
          e.message.contains('Acceso denegado')) {
        throw McpException.securityViolation(e.message);
      }
      return McpToolResult.error('Failed to save project: ${e.message}');
    }

    ctx.facade.setActiveProject(project);
    final savedFile = ctx.facade.pathGuard.resolveFile(relativePath);
    final sizeBytes = await savedFile.exists() ? await savedFile.length() : 0;

    return McpToolResult.json({
      'savedPath': savedFile.path,
      'relativePath': relativePath,
      'sizeBytes': sizeBytes,
      'formatVersion': project.formatVersion,
      'projectId': project.projectId,
      'projectName': project.projectName,
      'embeddedScoresCount': project.songPackages.length,
    });
  }

  Future<McpToolResult> handleProjectLoad(Map<String, dynamic> args) async {
    final rawRelativePath = (args['relativePath'] as String?)?.trim() ?? '';
    if (rawRelativePath.isEmpty) {
      return McpToolResult.error(
        'Parameter "relativePath" must be a non-empty string.',
      );
    }
    final relativePath = ctx.facade.pathGuard.resolveRelativePath(
      rawRelativePath,
    );
    final loadFirstScore = args['loadFirstScore'] as bool? ?? true;

    TunnerProjectPackage project;
    try {
      project = await ctx.storage.loadProject(relativePath);
    } on FileSystemException catch (e) {
      if (e.message.contains('Path Traversal') ||
          e.message.contains('Acceso denegado')) {
        throw McpException.securityViolation(e.message);
      }
      throw McpException.fileNotFound(e.message);
    } on FormatException catch (e) {
      return McpToolResult.error('Invalid .tunner project file: ${e.message}');
    }

    ctx.facade.setActiveProject(project);
    if (loadFirstScore && project.songPackages.isNotEmpty) {
      final firstPkg = project.songPackages.first;
      ctx.activeSongPackage = firstPkg;
      ctx.facade.setActiveScore(
        firstPkg.score,
        scoreId: firstPkg.id,
        composer: firstPkg.composer,
        songPackage: firstPkg,
        transitionLabel: 'tunner_project_load',
      );
    }

    return McpToolResult.json({
      'projectId': project.projectId,
      'projectName': project.projectName,
      'author': project.author,
      'formatVersion': project.formatVersion,
      'masterBpm': project.masterBpm,
      'referenceA4Hz': project.referenceA4Hz,
      'musicalKey': project.musicalKey,
      'toolsCount': project.tools.length,
      'patchConnectionsCount': project.patchConnections.length,
      'songPackagesCount': project.songPackages.length,
      'loadedScoreTitle': loadFirstScore && project.songPackages.isNotEmpty
          ? project.songPackages.first.score.title
          : null,
    });
  }

  Future<McpToolResult> handleToolPresetSave(Map<String, dynamic> args) async {
    final rawRelativePath = (args['relativePath'] as String?)?.trim() ?? '';
    final moduleTypeCode = (args['moduleTypeCode'] as String?)?.trim() ?? '';
    final customTitle = (args['customTitle'] as String?)?.trim() ?? '';
    if (rawRelativePath.isEmpty ||
        moduleTypeCode.isEmpty ||
        customTitle.isEmpty) {
      return McpToolResult.error(
        'Parameters "relativePath", "moduleTypeCode", and "customTitle" are required.',
      );
    }
    final relativePath = ctx.facade.pathGuard.resolveRelativePath(
      rawRelativePath,
    );

    final defaultViewMode =
        (args['defaultViewMode'] as String?)?.trim().isNotEmpty == true
        ? (args['defaultViewMode'] as String).trim()
        : 'expanded';
    final isPoweredOn = args['isPoweredOn'] as bool? ?? true;
    final rawParams = args['toolParameters'];
    final toolParameters = rawParams is Map<String, dynamic>
        ? rawParams
        : const <String, dynamic>{};

    final preset = TunnerToolPreset(
      moduleTypeCode: moduleTypeCode,
      customTitle: customTitle,
      defaultViewMode: defaultViewMode,
      isPoweredOn: isPoweredOn,
      toolParameters: toolParameters,
      savedAtMicros: DateTime.now().microsecondsSinceEpoch,
    );

    try {
      await ctx.storage.saveToolPreset(relativePath, preset);
    } on FileSystemException catch (e) {
      if (e.message.contains('Path Traversal') ||
          e.message.contains('Acceso denegado')) {
        throw McpException.securityViolation(e.message);
      }
      return McpToolResult.error('Failed to save tool preset: ${e.message}');
    }

    final savedFile = ctx.facade.pathGuard.resolveFile(relativePath);
    final sizeBytes = await savedFile.exists() ? await savedFile.length() : 0;

    return McpToolResult.json({
      'savedPath': savedFile.path,
      'relativePath': relativePath,
      'sizeBytes': sizeBytes,
      'moduleTypeCode': preset.moduleTypeCode,
      'customTitle': preset.customTitle,
    });
  }

  Future<McpToolResult> handleToolPresetLoad(Map<String, dynamic> args) async {
    final rawRelativePath = (args['relativePath'] as String?)?.trim() ?? '';
    if (rawRelativePath.isEmpty) {
      return McpToolResult.error(
        'Parameter "relativePath" must be a non-empty string.',
      );
    }
    final relativePath = ctx.facade.pathGuard.resolveRelativePath(
      rawRelativePath,
    );

    TunnerToolPreset preset;
    try {
      preset = await ctx.storage.loadToolPreset(relativePath);
    } on FileSystemException catch (e) {
      if (e.message.contains('Path Traversal') ||
          e.message.contains('Acceso denegado')) {
        throw McpException.securityViolation(e.message);
      }
      throw McpException.fileNotFound(e.message);
    } on FormatException catch (e) {
      return McpToolResult.error('Invalid .tnt tool preset file: ${e.message}');
    }

    return McpToolResult.json(preset.toJson());
  }

  Future<McpToolResult> handleLibraryLoadSong(Map<String, dynamic> args) async {
    final songId = (args['songId'] as String?)?.trim() ?? '';
    if (songId.isEmpty) {
      return McpToolResult.error(
        'Parameter "songId" must be a non-empty string.',
      );
    }

    final songs = SongDecomposerService.getCuratedLibrary();
    SongPackage? found;
    for (final s in songs) {
      if (s.id == songId) {
        found = s;
        break;
      }
    }
    if (found == null) {
      return McpToolResult.error(
        'Curated song "$songId" not found. Available IDs: ${songs.map((s) => s.id).join(', ')}.',
      );
    }

    ctx.activeSongPackage = found;
    ctx.activeMixerConsole = MixerConsoleEntity(
      metronomeTrack: ctx.activeMixerConsole.metronomeTrack,
      stems: found.tracks,
    );
    ctx.facade.setActiveScore(
      found.score,
      scoreId: found.id,
      composer: found.composer,
      songPackage: found,
      transitionLabel: 'tunner_library_load_song',
    );

    return McpToolResult.json({
      'id': found.id,
      'title': found.title,
      'composer': found.composer,
      'defaultBpm': found.defaultBpm,
      'totalMeasures': found.totalMeasures,
      'tracks': found.tracks.map((t) => t.toMap()).toList(growable: false),
    });
  }

  Future<McpToolResult> handleSongDecompose(Map<String, dynamic> args) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    final melodyNotation = (args['melodyNotation'] as String?)?.trim() ?? '';
    if (title.isEmpty || melodyNotation.isEmpty) {
      return McpToolResult.error(
        'Parameters "title" and "melodyNotation" must be non-empty strings.',
      );
    }

    final composer = (args['composer'] as String?)?.trim() ?? 'Tunner Artist';
    final bpm = ((args['bpm'] as num?)?.toInt() ?? 100).clamp(20, 300);
    final ts = ProjectLibraryMcpContext.parseTimeSignature(
      args['timeSignature'] as String?,
    );
    if (ts == null) {
      return McpToolResult.error('Invalid "timeSignature".');
    }

    final includeLead = args['includeLead'] as bool? ?? true;
    final includePiano = args['includePiano'] as bool? ?? true;
    final includeBass = args['includeBass'] as bool? ?? true;
    final includeRhythm = args['includeRhythm'] as bool? ?? true;
    final isMinorMode = args['isMinorMode'] as bool?;
    final mergeStems = args['mergeStems'] as bool? ?? true;

    final measures = SongDecomposerService.parseMelodyText(melodyNotation, ts);
    var package = SongDecomposerService.decomposeCustomScore(
      title: title,
      composer: composer,
      bpm: bpm,
      timeSignature: ts,
      measures: measures,
      includeLead: includeLead,
      includePiano: includePiano,
      includeBass: includeBass,
      includeRhythm: includeRhythm,
      isMinorMode: isMinorMode,
    );

    if (mergeStems && package.stemScores.isNotEmpty) {
      final mergedScore = SongDecomposerService.mergeStemsIntoScore(package);
      // Mismo orden en que mergeStemsIntoScore numera los pentagramas.
      final staffIds = <String>{
        for (final track in package.tracks)
          if (package.stemScores.containsKey(track.id)) track.id,
        ...package.stemScores.keys,
      }.toList();
      package = package.copyWith(
        score: mergedScore,
        tracks: [
          for (final track in package.tracks)
            staffIds.contains(track.id)
                ? track.copyWith(scoreStaff: staffIds.indexOf(track.id) + 1)
                : track,
        ],
      );
    }

    ctx.activeSongPackage = package;
    ctx.activeMixerConsole = MixerConsoleEntity(
      metronomeTrack: ctx.activeMixerConsole.metronomeTrack,
      stems: package.tracks,
    );
    ctx.facade.setActiveScore(
      package.score,
      scoreId: package.id,
      composer: package.composer,
      songPackage: package,
      transitionLabel: 'tunner_song_decompose',
    );

    return McpToolResult.json({
      'id': package.id,
      'title': package.title,
      'composer': package.composer,
      'bpm': package.defaultBpm,
      'totalMeasures': package.totalMeasures,
      'staffCount': package.score.staffCount,
      'mergedStems': mergeStems && package.stemScores.isNotEmpty,
      'tracks': package.tracks.map((t) => t.toMap()).toList(growable: false),
      'stemIds': package.stemScores.keys.toList(growable: false),
    });
  }

  Future<McpToolResult> handleSongAdaptInstrument(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = (args['instrumentId'] as String?)?.trim() ?? '';
    if (instrumentId.isEmpty) {
      return McpToolResult.error(
        'Parameter "instrumentId" must be a non-empty string.',
      );
    }

    final instrument = ProjectLibraryMcpContext.findInstrumentById(
      instrumentId,
    );
    if (instrument == null) {
      return McpToolResult.error(
        'Unknown instrumentId "$instrumentId". Examples: flute, violin, cello, guitar, grand_piano, bb_clarinet.',
      );
    }

    final songId = (args['songId'] as String?)?.trim();
    SongPackage? sourcePackage;
    if (songId != null && songId.isNotEmpty) {
      for (final s in SongDecomposerService.getCuratedLibrary()) {
        if (s.id == songId) {
          sourcePackage = s;
          break;
        }
      }
      if (sourcePackage == null) {
        return McpToolResult.error('Curated song "$songId" not found.');
      }
    } else if (ctx.activeSongPackage != null) {
      sourcePackage = ctx.facade.activeScore != null
          ? ctx.activeSongPackage!.copyWith(score: ctx.facade.activeScore!)
          : ctx.activeSongPackage!;
    } else if (ctx.facade.activeScore != null) {
      final activeScore = ctx.facade.activeScore!;
      sourcePackage = SongPackage(
        id: 'active_score',
        title: activeScore.title,
        composer: 'Tunner Artist',
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.intermediate,
        defaultBpm: activeScore.baseBpm,
        score: activeScore,
        tracks: const [
          AudioTrack(
            id: 'lead_stem',
            title: 'Lead',
            instrumentIcon: 'music_note',
            volume: 0.9,
          ),
        ],
      );
    } else {
      return McpToolResult.error(
        'No active score/song in session and no "songId" provided.',
      );
    }

    final adapted = SongDecomposerService.adaptSongPackageToInstrument(
      sourcePackage,
      instrument,
    );

    int shiftedNotesCount = 0;
    final minMeasures =
        sourcePackage.score.measures.length < adapted.score.measures.length
        ? sourcePackage.score.measures.length
        : adapted.score.measures.length;
    for (int m = 0; m < minMeasures; m++) {
      final origNotes = sourcePackage.score.measures[m].notes;
      final newNotes = adapted.score.measures[m].notes;
      final count = origNotes.length < newNotes.length
          ? origNotes.length
          : newNotes.length;
      for (int i = 0; i < count; i++) {
        if (!origNotes[i].isRest &&
            origNotes[i].noteName != newNotes[i].noteName) {
          shiftedNotesCount++;
        }
      }
    }

    ctx.activeSongPackage = adapted;
    ctx.activeMixerConsole = MixerConsoleEntity(
      metronomeTrack: ctx.activeMixerConsole.metronomeTrack,
      stems: adapted.tracks,
    );
    final adaptedScoreId = (songId != null && songId.isNotEmpty)
        ? '${adapted.id}_${instrument.id}'
        : (ctx.facade.activeScoreId ?? adapted.id);
    ctx.facade.setActiveScore(
      adapted.score,
      scoreId: adaptedScoreId,
      composer: adapted.composer,
      songPackage: adapted,
      transitionLabel: 'tunner_song_adapt_instrument',
    );

    return McpToolResult.json({
      'id': adapted.id,
      'title': adapted.title,
      'adaptedInstrument': {
        'id': instrument.id,
        'name': instrument.name,
        'clef': instrument.clef.name,
        'transpositionSemitones': instrument.transpositionSemitones,
      },
      'totalMeasures': adapted.totalMeasures,
      'shiftedNotesCount': shiftedNotesCount,
      'preservedStemIds': adapted.stemScores.keys.toList(growable: false),
    });
  }
}
