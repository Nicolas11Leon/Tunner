import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../protocol/mcp_primitives.dart';
import 'project_library_context.dart';

class ProjectLibraryMcpHandlers2 {
  final ProjectLibraryMcpContext ctx;

  const ProjectLibraryMcpHandlers2(this.ctx);

  Future<McpToolResult> handleMinusOneConfigure(
    Map<String, dynamic> args,
  ) async {
    final activeInstrumentId =
        (args['activeInstrumentId'] as String?)?.trim() ?? '';
    if (activeInstrumentId.isEmpty) {
      return McpToolResult.error(
        'Parameter "activeInstrumentId" must be a non-empty string.',
      );
    }

    final pkg = ctx.activeSongPackage;
    if (pkg == null) {
      return McpToolResult.error(
        'No active song package. Load a curated song or decompose a song first.',
      );
    }

    final muteUserTrack = args['muteUserTrack'] as bool? ?? true;
    final guideVolume = ((args['guideVolume'] as num?)?.toDouble() ?? 0.0)
        .clamp(0.0, 1.0);

    final userTrackId = ctx.minusOneOrchestrator.detectUserTrack(
      pkg,
      activeInstrumentId,
    );
    final accompaniment = ctx.minusOneOrchestrator.getAccompanimentStems(
      pkg,
      userTrackId,
    );

    ctx.activeMixerConsole = MixerConsoleEntity(
      metronomeTrack: ctx.activeMixerConsole.metronomeTrack,
      stems: pkg.tracks,
    );
    ctx.activeMixerConsole = ctx.minusOneOrchestrator.configureMinusOneMixer(
      ctx.activeMixerConsole,
      userTrackId,
      muteUserTrack: muteUserTrack,
      guideVolume: guideVolume,
    );

    final session = ctx.minusOneOrchestrator.createSession(
      package: pkg,
      userTrackId: userTrackId,
      isMinusOneActive: true,
      isMutedUserTrack: muteUserTrack,
      guideTrackVolume: guideVolume,
    );
    ctx.activeMinusOneSession = session;

    return McpToolResult.json({
      'userTrackId': userTrackId,
      'isSingleTrackWork': ctx.minusOneOrchestrator.isSingleTrackWork(pkg),
      'accompanimentTracks': accompaniment
          .map((t) => t.toMap())
          .toList(growable: false),
      'isMinusOneActive': session.isMinusOneActive,
      'session': ProjectLibraryMcpContext.serializeMinusOneSession(session),
    });
  }

  Future<McpToolResult> handleMinusOneRestore(Map<String, dynamic> args) async {
    final userTrackId = (args['userTrackId'] as String?)?.trim() ?? '';
    if (userTrackId.isEmpty) {
      return McpToolResult.error(
        'Parameter "userTrackId" must be a non-empty string.',
      );
    }
    final standardVolume =
        ((args['standardVolume'] as num?)?.toDouble() ?? 0.85).clamp(0.0, 1.0);

    ctx.activeMixerConsole = ctx.minusOneOrchestrator.restoreFullEnsembleMixer(
      ctx.activeMixerConsole,
      userTrackId,
      standardVolume: standardVolume,
    );
    if (ctx.activeMinusOneSession != null &&
        ctx.activeMinusOneSession!.userTrackId == userTrackId) {
      ctx.activeMinusOneSession = ctx.activeMinusOneSession!.copyWith(
        isMinusOneActive: false,
        isMutedUserTrack: false,
        guideTrackVolume: standardVolume,
      );
    }

    return McpToolResult.json({
      'userTrackId': userTrackId,
      'muted': false,
      'volume': standardVolume,
      'isMinusOneActive': ctx.activeMinusOneSession?.isMinusOneActive ?? false,
    });
  }
}
