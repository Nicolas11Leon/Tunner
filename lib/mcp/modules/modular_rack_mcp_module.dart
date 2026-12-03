import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'modular_rack/modular_rack_context.dart';
import 'modular_rack/modular_rack_resources_prompts.dart';
import 'modular_rack/modular_rack_handlers.dart';
import 'modular_rack/modular_rack_tools.dart';

/// MCP feature module exposing the Modular Studio Rack and deterministic
/// `SignalBus` with DAG cycle prevention, synergy policy validation, per-cable
/// gain/mute mutation, presets, signal injection, and JSON topology persistence.
class ModularRackMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const ModularRackMcpModule(this.facade);

  @override
  String get moduleName => 'modular_rack';

  @override
  void register(McpRegistry registry) {
    final ctx = ModularRackMcpContext(facade);
    final rp = ModularRackMcpResourcesPrompts(ctx);
    final handlers = ModularRackMcpHandlers(ctx);
    final tools = ModularRackMcpTools(ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
