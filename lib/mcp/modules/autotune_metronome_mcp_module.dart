import '../../features/vocal_autotune/domain/vocal_score_converter.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'autotune_metronome/autotune_metronome_context.dart';
import 'autotune_metronome/autotune_metronome_resources_prompts.dart';
import 'autotune_metronome/autotune_metronome_handlers.dart';
import 'autotune_metronome/autotune_metronome_tools.dart';

/// MCP feature module exposing offline vocal pitch quantization, autonomous
/// TD-PSOLA WAV autotune processing, voice-to-score transcription, scale
/// snapping, offline metronome click-track WAV generation, and tap-tempo
/// batch analysis.
class AutotuneMetronomeMcpModule implements IMcpFeatureModule {
  final AutotuneMetronomeMcpContext _ctx;

  AutotuneMetronomeMcpModule(
    TunnerHeadlessFacade facade, {
    VocalScoreConverter? vocalScoreConverter,
  }) : _ctx = AutotuneMetronomeMcpContext(
         facade,
         vocalScoreConverter: vocalScoreConverter,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'autotune_metronome';

  @override
  void register(McpRegistry registry) {
    final rp = AutotuneMetronomeMcpResourcesPrompts(_ctx);
    final handlers = AutotuneMetronomeMcpHandlers(_ctx);
    final tools = AutotuneMetronomeMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
