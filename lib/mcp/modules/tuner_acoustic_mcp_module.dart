import '../../features/tuner/domain/temperament_engine.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'tuner_acoustic/tuner_acoustic_context.dart';
import 'tuner_acoustic/tuner_acoustic_resources_prompts.dart';
import 'tuner_acoustic/tuner_acoustic_handlers.dart';
import 'tuner_acoustic/tuner_acoustic_tools.dart';

/// MCP feature module exposing offline pitch contour detection (MPM),
/// historical temperament calculations, chromatic note-frequency math,
/// harmonic series spectral analysis, ambient noise-floor calibration, and
/// acoustic echo suppression simulation.
class TunerAcousticMcpModule implements IMcpFeatureModule {
  static const double minValidFrequencyHz =
      TunerAcousticMcpContext.minValidFrequencyHz;
  static const double maxValidFrequencyHz =
      TunerAcousticMcpContext.maxValidFrequencyHz;
  static const double minValidA4RefHz = TunerAcousticMcpContext.minValidA4RefHz;
  static const double maxValidA4RefHz = TunerAcousticMcpContext.maxValidA4RefHz;

  final TunerAcousticMcpContext _ctx;

  TunerAcousticMcpModule(
    TunnerHeadlessFacade facade, {
    TemperamentEngine? temperamentEngine,
  }) : _ctx = TunerAcousticMcpContext(
         facade,
         temperamentEngine: temperamentEngine,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'tuner_acoustic';

  @override
  void register(McpRegistry registry) {
    final rp = TunerAcousticMcpResourcesPrompts(_ctx);
    final handlers = TunerAcousticMcpHandlers(_ctx);
    final tools = TunerAcousticMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
