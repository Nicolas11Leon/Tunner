import '../../core/packaging/infrastructure/tunner_package_codec_service.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'workspace_fs/workspace_fs_context.dart';
import 'workspace_fs/workspace_fs_resources_prompts.dart';
import 'workspace_fs/workspace_fs_handlers.dart';
import 'workspace_fs/workspace_fs_tools_1.dart';
import 'workspace_fs/workspace_fs_tools_2.dart';

/// MCP feature module exposing sandboxed Workspace File System operations,
/// `.tunner` cryptographic project package encoding/decoding, and live UI
/// IPC synchronization for themes, docking layouts, and studio navigation tabs.
class WorkspaceFsMcpModule implements IMcpFeatureModule {
  final WorkspaceFsMcpContext _ctx;

  WorkspaceFsMcpModule(
    TunnerHeadlessFacade facade, {
    TunnerPackageCodecService packageCodec = const TunnerPackageCodecService(),
  }) : _ctx = WorkspaceFsMcpContext(facade, packageCodec: packageCodec);

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'workspace_fs';

  @override
  void register(McpRegistry registry) {
    final handlers = WorkspaceFsMcpHandlers(_ctx);
    final rp = WorkspaceFsMcpResourcesPrompts(_ctx, handlers);
    final tools1 = WorkspaceFsMcpTools1(_ctx, handlers);
    final tools2 = WorkspaceFsMcpTools2(_ctx, handlers);
    rp.registerResources(registry);
    tools1.registerToolsPart1(registry);
    tools2.registerToolsPart2(registry);
    rp.registerPrompts(registry);
  }
}
