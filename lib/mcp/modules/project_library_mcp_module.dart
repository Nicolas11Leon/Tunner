import '../../features/project_format/data/local_project_storage_repository.dart';
import '../../features/song_library/domain/minus_one_orchestrator.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'project_library/project_library_context.dart';
import 'project_library/project_library_resources_prompts.dart';
import 'project_library/project_library_handlers_1.dart';
import 'project_library/project_library_handlers_2.dart';
import 'project_library/project_library_tools.dart';

/// MCP feature module exposing sandboxed `.tunner` project and `.tnt` tool
/// preset persistence, curated offline song library, stem decomposition,
/// instrument tessitura adaptation, and Minus-One ensemble session control.
///
/// Pure Dart: zero `package:flutter/` or `dart:ui` dependencies.
class ProjectLibraryMcpModule implements IMcpFeatureModule {
  final ProjectLibraryMcpContext _ctx;

  ProjectLibraryMcpModule({
    required TunnerHeadlessFacade facade,
    LocalProjectStorageRepository? storageRepository,
    MinusOneOrchestrator minusOneOrchestrator = const MinusOneOrchestrator(),
  }) : _ctx = ProjectLibraryMcpContext(
         facade: facade,
         storageRepository: storageRepository,
         minusOneOrchestrator: minusOneOrchestrator,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'project_library';

  @override
  void register(McpRegistry registry) {
    final rp = ProjectLibraryMcpResourcesPrompts(_ctx);
    final handlers1 = ProjectLibraryMcpHandlers1(_ctx);
    final handlers2 = ProjectLibraryMcpHandlers2(_ctx);
    final tools = ProjectLibraryMcpTools(_ctx, handlers1, handlers2);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }

  /// Registers only project save/load tools for `--toolset=composition`.
  void registerCompositionToolset(McpRegistry registry) {
    final handlers1 = ProjectLibraryMcpHandlers1(_ctx);
    registry.registerTool(handlers1.buildProjectSaveTool());
    registry.registerTool(handlers1.buildProjectLoadTool());
  }
}
