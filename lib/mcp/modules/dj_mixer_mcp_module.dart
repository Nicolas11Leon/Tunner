import '../../features/mixer/domain/mixer_track_entity.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'dj_mixer/dj_mixer_context.dart';
import 'dj_mixer/dj_mixer_resources_prompts.dart';
import 'dj_mixer/dj_mixer_handlers.dart';
import 'dj_mixer/dj_mixer_tools.dart';

/// MCP feature module exposing the Virtual DJ Console (Decks A/B, BPM/Camelot
/// harmonic engine, crossfader, EQ, FX, 4-Stems, loops, offline Automix WAV
/// rendering) and the Multi-Track Stereo Stem Mixer (`MixerAudioRenderer`).
class DjMixerMcpModule implements IMcpFeatureModule {
  final DjMixerMcpContext _ctx;

  DjMixerMcpModule(
    TunnerHeadlessFacade facade, {
    MixerConsoleEntity? initialMixerConsole,
  }) : _ctx = DjMixerMcpContext(
         facade,
         initialMixerConsole: initialMixerConsole,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'dj_mixer';

  /// Current immutable snapshot of the headless stem mixer console.
  MixerConsoleEntity get mixerConsole => _ctx.mixerConsole;

  @override
  void register(McpRegistry registry) {
    final handlers = DjMixerMcpHandlers(_ctx);
    final rp = DjMixerMcpResourcesPrompts(_ctx, handlers);
    final tools = DjMixerMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
