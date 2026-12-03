import '../../features/instrument/domain/instrument_catalog_bridge.dart';
import '../../features/instrument/domain/instrument_transposition_service.dart';
import '../../features/instrument/domain/smart_instrument_detector.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'instruments/instruments_context.dart';
import 'instruments/instruments_handlers_1.dart';
import 'instruments/instruments_handlers_2.dart';
import 'instruments/instruments_resources_prompts.dart';
import 'instruments/instruments_tools.dart';

/// MCP feature module exposing the unified catalog of 40+ instruments,
/// Hornbostel-Sachs taxonomy, pure concert-pitch tuning derivation,
/// musical transposition (including enharmonic octave boundaries such as
/// `Cb4`, `E#4`, `B#3`, and `Fb4`), microtonal customization, procedural WAV
/// synthesis, acoustic range validation, and spectral instrument detection.
class InstrumentsMcpModule implements IMcpFeatureModule {
  final InstrumentsMcpContext _ctx;

  InstrumentsMcpModule(
    TunnerHeadlessFacade facade, {
    InstrumentCatalogBridge catalogBridge = const InstrumentCatalogBridge(),
    InstrumentTranspositionService transpositionService =
        const InstrumentTranspositionService(),
    SmartInstrumentDetector? smartDetector,
  }) : _ctx = InstrumentsMcpContext(
         facade,
         catalogBridge: catalogBridge,
         smartDetector: smartDetector,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'instruments';

  @override
  void register(McpRegistry registry) {
    final rp = InstrumentsMcpResourcesPrompts(_ctx);
    final handlers1 = InstrumentsMcpHandlers1(_ctx);
    final handlers2 = InstrumentsMcpHandlers2(_ctx);
    final tools = InstrumentsMcpTools(_ctx, handlers1, handlers2);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
