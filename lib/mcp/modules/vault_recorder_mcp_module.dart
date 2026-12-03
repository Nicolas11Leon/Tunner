import '../../features/media_vault/data/universal_media_io_service.dart';
import '../../features/media_vault/domain/i_media_io_port.dart';
import '../../features/practice_recorder/domain/multitrack_session_entity.dart';
import '../../features/practice_recorder/domain/practice_recording_entity.dart';
import '../../features/practice_recorder/domain/spectral_comparator_service.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'vault_recorder/vault_recorder_context.dart';
import 'vault_recorder/vault_recorder_resources_prompts.dart';
import 'vault_recorder/vault_recorder_handlers.dart';
import 'vault_recorder/vault_recorder_tools.dart';

/// MCP feature module exposing the Multimedia Vault (`MediaVaultHeadlessController`),
/// multi-track timeline arrangement and disk catalog persistence, and offline
/// Practice Recorder WAV take analysis (`OfflinePracticeTakeAnalyzer`) with
/// spectral comparison (`SpectralComparatorService`).
class VaultRecorderMcpModule implements IMcpFeatureModule {
  final VaultRecorderMcpContext _ctx;

  VaultRecorderMcpModule(
    TunnerHeadlessFacade facade, {
    IMediaIoService mediaIoService = const UniversalMediaIoService(),
    SpectralComparatorService spectralComparator =
        const SpectralComparatorService(),
    MultiTrackSessionEntity? initialSession,
  }) : _ctx = VaultRecorderMcpContext(
         facade,
         mediaIoService: mediaIoService,
         initialSession: initialSession,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'vault_recorder';

  MultiTrackSessionEntity get session => _ctx.session;

  List<PracticeRecordingEntity> get recordingsHistory =>
      List.unmodifiable(_ctx.recordingsHistory);

  @override
  void register(McpRegistry registry) {
    final handlers = VaultRecorderMcpHandlers(_ctx);
    final rp = VaultRecorderMcpResourcesPrompts(_ctx, handlers);
    final tools = VaultRecorderMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
