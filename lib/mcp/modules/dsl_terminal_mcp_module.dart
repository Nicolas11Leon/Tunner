import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'dsl_terminal/dsl_terminal_context.dart';
import 'dsl_terminal/dsl_terminal_resources_prompts.dart';
import 'dsl_terminal/dsl_terminal_handlers.dart';
import 'dsl_terminal/dsl_terminal_tools.dart';

/// MCP feature module exposing Tunner DSL lexing, parsing, sandboxed AST
/// interpretation, the Studio OS Audio Kernel event bus, and the Tunner OS
/// command dispatcher (`TunnerOsKernel`).
class DslTerminalMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const DslTerminalMcpModule(this.facade);

  @override
  String get moduleName => 'dsl_terminal';

  @override
  void register(McpRegistry registry) {
    final ctx = DslTerminalMcpContext(facade);
    final handlers = DslTerminalMcpHandlers(ctx);
    final rp = DslTerminalMcpResourcesPrompts(ctx, handlers);
    final tools = DslTerminalMcpTools(ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
