import 'dart:io';
import '../../../features/media_vault/domain/media_asset_entity.dart';
import '../../../features/practice_recorder/domain/multitrack_session_entity.dart';
import '../../../features/practice_recorder/domain/practice_recording_entity.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'vault_recorder_context.dart';

class VaultRecorderMcpHandlers {
  final VaultRecorderMcpContext ctx;

  const VaultRecorderMcpHandlers(this.ctx);

  Future<McpToolResult> handleVaultImportFile(Map<String, dynamic> args) async {
    final rawPath = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'file_path',
    );
    final resolvedPath = ctx.facade.pathGuard.resolvePath(rawPath);
    final file = File(resolvedPath);
    if (!file.existsSync()) {
      throw McpException.fileNotFound('Media file not found: $rawPath');
    }

    final fileName = VaultRecorderMcpContext.extractFileName(resolvedPath);
    final bytes = file.readAsBytesSync();
    final result = await ctx.mediaIoService.importBytes(
      fileName: fileName,
      bytes: bytes,
    );

    if (!result.success) {
      return McpToolResult.error(result.message);
    }

    if (result.importedAssets.isNotEmpty) {
      ctx.facade.mediaVaultController.registerAssets(result.importedAssets);
    }
    if (result.restoredTimeline != null) {
      ctx.facade.mediaVaultController.loadFromJson({
        'assets': ctx.facade.mediaVaultController.assets
            .map((a) => a.toMetadataJson(includeRawBytes: true))
            .toList(growable: false),
        'timeline': result.restoredTimeline!.toJson(),
      });
    }

    return McpToolResult.json({
      'success': true,
      'message': result.message,
      'restoredTimeline': result.restoredTimeline != null,
      'importedAssets': result.importedAssets
          .map((a) => a.toMetadataJson(includeRawBytes: false))
          .toList(growable: false),
    });
  }

  Future<McpToolResult> handleVaultSearchAssets(
    Map<String, dynamic> args,
  ) async {
    final query = VaultRecorderMcpContext.optionalString(args, 'query') ?? '';
    final kindRaw = VaultRecorderMcpContext.optionalString(args, 'kind');
    final kindFilter = kindRaw != null
        ? VaultRecorderMcpContext.parseAssetKind(kindRaw)
        : null;

    final matches = ctx.facade.mediaVaultController.searchAssets(
      query: query,
      kindFilter: kindFilter,
    );

    return McpToolResult.json({
      'count': matches.length,
      'matches': matches
          .map((a) => a.toMetadataJson(includeRawBytes: false))
          .toList(growable: false),
    });
  }

  Future<McpToolResult> handleVaultRemoveAsset(
    Map<String, dynamic> args,
  ) async {
    final assetId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'asset_id',
    );
    final removed = ctx.facade.mediaVaultController.removeAsset(assetId);
    if (!removed) {
      throw McpException.invalidParams('Vault asset not found: "$assetId".');
    }
    return McpToolResult.json({
      'removedAssetId': assetId,
      'remainingCount': ctx.facade.mediaVaultController.assets.length,
    });
  }

  Future<McpToolResult> handleVaultPlaceClip(Map<String, dynamic> args) async {
    final assetId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'asset_id',
    );
    final trackId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'track_id',
    );
    final startMs = VaultRecorderMcpContext.requireInt(args, 'start_ms');
    final quantize = VaultRecorderMcpContext.optionalBool(args, 'quantize');
    final customClipId = VaultRecorderMcpContext.optionalString(
      args,
      'custom_clip_id',
    );

    final ctrl = ctx.facade.mediaVaultController;
    final previousSnap = ctrl.project.snapToBeatgrid;
    if (quantize != null) {
      ctrl.setSnapToBeatgrid(quantize);
    }

    final clipId = ctrl.placeAssetOnTrack(
      assetId: assetId,
      trackId: trackId,
      rawStartMs: startMs,
      customClipId: customClipId,
    );

    if (quantize != null) {
      ctrl.setSnapToBeatgrid(previousSnap);
    }

    if (clipId == null) {
      throw McpException.invalidParams(
        'Cannot place clip: asset "$assetId" or track "$trackId" not found.',
      );
    }

    final track = ctrl.project.tracks.firstWhere((t) => t.trackId == trackId);
    final clip = track.clips.firstWhere((c) => c.clipId == clipId);

    return McpToolResult.json({
      'clipId': clip.clipId,
      'trackId': trackId,
      'assetId': clip.assetId,
      'resolvedStartMs': clip.startMs,
      'durationMs': clip.durationMs,
      'totalDurationMs': ctrl.project.totalDurationMs,
    });
  }

  Future<McpToolResult> handleVaultMoveClip(Map<String, dynamic> args) async {
    final trackId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'track_id',
    );
    final clipId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'clip_id',
    );
    final newStartMs = VaultRecorderMcpContext.requireInt(args, 'new_start_ms');

    final ctrl = ctx.facade.mediaVaultController;
    final trackExists = ctrl.project.tracks.any((t) => t.trackId == trackId);
    if (!trackExists) {
      throw McpException.invalidParams('Timeline track not found: "$trackId".');
    }

    ctrl.moveClip(trackId: trackId, clipId: clipId, rawStartMs: newStartMs);

    final track = ctrl.project.tracks.firstWhere((t) => t.trackId == trackId);
    final clip = track.clips.where((c) => c.clipId == clipId).firstOrNull;
    if (clip == null) {
      throw McpException.invalidParams(
        'Clip "$clipId" not found on track "$trackId".',
      );
    }

    return McpToolResult.json({
      'clipId': clip.clipId,
      'trackId': trackId,
      'resolvedStartMs': clip.startMs,
      'totalDurationMs': ctrl.project.totalDurationMs,
    });
  }

  Future<McpToolResult> handleVaultRemoveClip(Map<String, dynamic> args) async {
    final trackId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'track_id',
    );
    final clipId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'clip_id',
    );

    final ctrl = ctx.facade.mediaVaultController;
    ctrl.removeClip(trackId: trackId, clipId: clipId);

    return McpToolResult.json({
      'removedClipId': clipId,
      'trackId': trackId,
      'totalDurationMs': ctrl.project.totalDurationMs,
    });
  }

  Future<McpToolResult> handleVaultSetTrackState(
    Map<String, dynamic> args,
  ) async {
    final trackId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'track_id',
    );
    final isMuted = VaultRecorderMcpContext.optionalBool(args, 'is_muted');
    final isSolo = VaultRecorderMcpContext.optionalBool(args, 'is_solo');
    final toggleMute =
        VaultRecorderMcpContext.optionalBool(args, 'toggle_mute') ?? false;
    final toggleSolo =
        VaultRecorderMcpContext.optionalBool(args, 'toggle_solo') ?? false;

    final ctrl = ctx.facade.mediaVaultController;
    if (!ctrl.project.tracks.any((t) => t.trackId == trackId)) {
      throw McpException.invalidParams('Timeline track not found: "$trackId".');
    }

    if (toggleMute) ctrl.toggleTrackMute(trackId);
    if (toggleSolo) ctrl.toggleTrackSolo(trackId);
    if (isMuted != null || isSolo != null) {
      ctrl.setTrackState(trackId, isMuted: isMuted, isSolo: isSolo);
    }

    final track = ctrl.project.tracks.firstWhere((t) => t.trackId == trackId);
    return McpToolResult.json({
      'trackId': track.trackId,
      'isMuted': track.isMuted,
      'isSolo': track.isSolo,
      'isAudible': ctrl.isTrackAudible(trackId),
    });
  }

  Future<McpToolResult> handleVaultExportTimeline(
    Map<String, dynamic> args,
  ) async {
    final formatRaw = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'format',
    );
    final format = VaultRecorderMcpContext.parseExportFormat(formatRaw);
    final rawOutputPath = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'output_path',
    );
    final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);

    final ctrl = ctx.facade.mediaVaultController;
    final assetsMap = <String, MediaAssetEntity>{
      for (final asset in ctrl.assets) asset.id: asset,
    };

    final result = await ctx.mediaIoService.exportTimeline(
      project: ctrl.project,
      assetsById: assetsMap,
      format: format,
    );

    if (!result.success) {
      return McpToolResult.error(result.message);
    }

    final outFile = File(outputPath);
    if (!outFile.parent.existsSync()) {
      outFile.parent.createSync(recursive: true);
    }
    outFile.writeAsBytesSync(result.bytes, flush: true);

    return McpToolResult.json({
      'success': true,
      'format': format.name,
      'outputPath': outputPath,
      'fileName': result.fileName,
      'bytesWritten': result.bytes.length,
      'message': result.message,
    });
  }

  Future<McpToolResult> handleVaultPersistCatalog(
    Map<String, dynamic> args,
  ) async {
    final rawOutputPath = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'output_path',
    );
    final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);
    final includeRawBytes =
        VaultRecorderMcpContext.optionalBool(args, 'include_raw_bytes') ??
        false;

    final file = File(outputPath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    file.writeAsStringSync(
      ctx.facade.mediaVaultController.toJsonString(
        includeRawBytes: includeRawBytes,
      ),
      flush: true,
    );

    return McpToolResult.json({
      'outputPath': outputPath,
      'bytesWritten': file.lengthSync(),
      'assetsCount': ctx.facade.mediaVaultController.assets.length,
      'tracksCount': ctx.facade.mediaVaultController.project.tracks.length,
    });
  }

  Future<McpToolResult> handleVaultLoadCatalog(
    Map<String, dynamic> args,
  ) async {
    final rawFilePath = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'file_path',
    );
    final resolvedPath = ctx.facade.pathGuard.resolvePath(rawFilePath);

    final file = File(resolvedPath);
    if (!file.existsSync()) {
      throw McpException.fileNotFound('Catalog file not found: $rawFilePath');
    }

    try {
      final restored = ctx.facade.mediaVaultController.loadFromJsonString(
        file.readAsStringSync(),
      );
      if (!restored) {
        throw McpException.invalidParams(
          'Failed to parse Media Vault catalog JSON: $rawFilePath',
        );
      }
      return McpToolResult.json({
        'restored': true,
        'filePath': resolvedPath,
        'assetsCount': ctx.facade.mediaVaultController.assets.length,
        'tracksCount': ctx.facade.mediaVaultController.project.tracks.length,
        'totalDurationMs':
            ctx.facade.mediaVaultController.project.totalDurationMs,
      });
    } on FormatException catch (e) {
      throw McpException.invalidParams('Invalid catalog JSON: ${e.message}');
    }
  }

  Future<McpToolResult> handleRecorderAnalyzeWavTake(
    Map<String, dynamic> args,
  ) async {
    final rawPath = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'file_path',
    );
    final takeName = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'take_name',
    );
    final customTakeId = VaultRecorderMcpContext.optionalString(
      args,
      'take_id',
    );
    final addToSession =
        VaultRecorderMcpContext.optionalBool(args, 'add_to_session') ?? true;
    final bpm =
        VaultRecorderMcpContext.optionalInt(args, 'bpm') ?? ctx.session.bpm;

    final resolvedPath = ctx.facade.pathGuard.resolvePath(rawPath);
    if (!File(resolvedPath).existsSync()) {
      throw McpException.fileNotFound('WAV take file not found: $rawPath');
    }

    ctx.takeSequenceCounter++;
    final takeId = customTakeId ?? 'take_${ctx.takeSequenceCounter}';

    try {
      final report = ctx.facade.offlinePracticeTakeAnalyzer
          .analyzeWavBytesDetailed(
            File(resolvedPath).readAsBytesSync(),
            takeId: takeId,
            takeName: takeName,
            filePath: resolvedPath,
          );

      if (addToSession) {
        final updatedTakes = [
          ...ctx.session.takes.where((t) => t.id != report.take.id),
          report.take,
        ];
        ctx.session = ctx.session.copyWith(
          bpm: bpm,
          takes: updatedTakes,
          selectedTakeAId: ctx.session.selectedTakeAId ?? report.take.id,
          selectedTakeBId: updatedTakes.length >= 2
              ? report.take.id
              : ctx.session.selectedTakeBId,
        );
        ctx.recordingsHistory.add(
          PracticeRecordingEntity(
            id: report.take.id,
            filePath: resolvedPath,
            recordedAt: report.take.timestamp,
            duration: report.take.duration,
            songTitle: report.take.name,
            bpm: bpm,
            waveformPeaks: report.take.waveformPeaks,
          ),
        );
      }

      return McpToolResult.json({
        ...report.toJson(),
        'addedToSession': addToSession,
      });
    } on FormatException catch (e) {
      throw McpException.acousticError('Invalid WAV take format: ${e.message}');
    }
  }

  Future<McpToolResult> handleRecorderCompareTakes(
    Map<String, dynamic> args,
  ) async {
    final takeAId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'take_a_id',
    );
    final takeBId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'take_b_id',
    );
    final timeStepMs =
        (VaultRecorderMcpContext.optionalInt(args, 'time_step_ms') ?? 50).clamp(
          10,
          500,
        );
    final includePoints =
        VaultRecorderMcpContext.optionalBool(args, 'include_points') ?? false;

    final takeA = ctx.session.takes.where((t) => t.id == takeAId).firstOrNull;
    if (takeA == null) {
      throw McpException.invalidParams(
        'Take A not found in active session: "$takeAId".',
      );
    }
    final takeB = ctx.session.takes.where((t) => t.id == takeBId).firstOrNull;
    if (takeB == null) {
      throw McpException.invalidParams(
        'Take B not found in active session: "$takeBId".',
      );
    }

    final result = ctx.spectralComparator.compareTakes(
      takeA,
      takeB,
      timeStepMs: timeStepMs,
    );

    return McpToolResult.json(result.toMap(includePoints: includePoints));
  }

  Future<McpToolResult> handleRecorderManageSessionTake(
    Map<String, dynamic> args,
  ) async {
    final takeId = VaultRecorderMcpContext.requireNonEmptyString(
      args,
      'take_id',
    );
    final gain = VaultRecorderMcpContext.optionalDouble(args, 'gain');
    final isMuted = VaultRecorderMcpContext.optionalBool(args, 'is_muted');
    final isSolo = VaultRecorderMcpContext.optionalBool(args, 'is_solo');
    final selectA =
        VaultRecorderMcpContext.optionalBool(args, 'select_as_take_a') ?? false;
    final selectB =
        VaultRecorderMcpContext.optionalBool(args, 'select_as_take_b') ?? false;

    final index = ctx.session.takes.indexWhere((t) => t.id == takeId);
    if (index == -1) {
      throw McpException.invalidParams(
        'Take not found in active session: "$takeId".',
      );
    }

    final existing = ctx.session.takes[index];
    final updatedTake = existing.copyWith(
      gain: gain?.clamp(0.0, 2.0),
      isMuted: isMuted,
      isSolo: isSolo,
    );

    final updatedTakes = List<PracticeTakeEntity>.from(ctx.session.takes);
    updatedTakes[index] = updatedTake;

    ctx.session = ctx.session.copyWith(
      takes: updatedTakes,
      selectedTakeAId: selectA ? takeId : ctx.session.selectedTakeAId,
      selectedTakeBId: selectB ? takeId : ctx.session.selectedTakeBId,
    );

    return McpToolResult.json({
      'takeId': updatedTake.id,
      'name': updatedTake.name,
      'gain': updatedTake.gain,
      'isMuted': updatedTake.isMuted,
      'isSolo': updatedTake.isSolo,
      'selectedTakeAId': ctx.session.selectedTakeAId,
      'selectedTakeBId': ctx.session.selectedTakeBId,
    });
  }

  Map<String, dynamic> sessionSummaryToJson(MultiTrackSessionEntity session) {
    return {
      'id': session.id,
      'title': session.title,
      'createdAt': session.createdAt.toIso8601String(),
      'bpm': session.bpm,
      'selectedTakeAId': session.selectedTakeAId,
      'selectedTakeBId': session.selectedTakeBId,
      'takesCount': session.takes.length,
      'takes': session.takes
          .map(
            (t) => {
              'id': t.id,
              'name': t.name,
              'filePath': t.filePath,
              'durationMs': t.duration.inMilliseconds,
              'averagePitchDeviationCents': t.averagePitchDeviationCents,
              'averageSpectralCentroidHz': t.averageSpectralCentroidHz,
              'pitchSamplesCount': t.pitchTrack.length,
              'spectralSamplesCount': t.spectralTrack.length,
              'gain': t.gain,
              'isMuted': t.isMuted,
              'isSolo': t.isSolo,
            },
          )
          .toList(growable: false),
    };
  }
}
