import '../../app/studio_workspace_seed_provider.dart';
import '../../core/file_system/domain/i_workspace_seed_provider.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'persistence_shell/persistence_shell_context.dart';
import 'persistence_shell/persistence_shell_resources_prompts.dart';
import 'persistence_shell/persistence_shell_handlers.dart';
import 'persistence_shell/persistence_shell_tools.dart';

/// MCP feature module exposing atomic user settings persistence
/// (`AtomicJsonFilePersistenceService` / `AppUserSettingsEntity`), workspace
/// switching and configuration (`WorkspaceType`, `WorkspaceConfigurationEntity`),
/// global tool discovery (`AppToolCatalog`), custom theme palette management
/// (`ThemePaletteData`), workspace asset seeding (`StudioWorkspaceSeedProvider`),
/// and headless runtime capability introspection.
class PersistenceShellMcpModule implements IMcpFeatureModule {
  final PersistenceShellMcpContext _ctx;

  PersistenceShellMcpModule(
    TunnerHeadlessFacade facade, {
    IWorkspaceSeedProvider seedProvider = const StudioWorkspaceSeedProvider(),
  }) : _ctx = PersistenceShellMcpContext(facade, seedProvider: seedProvider);

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'persistence_shell';

  @override
  void register(McpRegistry registry) {
    final rp = PersistenceShellMcpResourcesPrompts(_ctx);
    final handlers = PersistenceShellMcpHandlers(_ctx);
    final tools = PersistenceShellMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
