import '../../../core/design_system/domain/studio_workspace_tab_spec.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'workspace_fs_context.dart';
import 'workspace_fs_handlers.dart';

class WorkspaceFsMcpResourcesPrompts {
  final WorkspaceFsMcpContext ctx;
  final WorkspaceFsMcpHandlers handlers;

  const WorkspaceFsMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://workspace/tree',
        name: 'Workspace File Tree',
        description:
            'Complete hierarchical directory and file tree inside the sandboxed Tunner workspace.',
        mimeType: 'application/json',
        reader: () async {
          final rootFolder = await ctx.fsRepo.loadRootWorkspace();
          return McpResourceContent.json(
            uri: 'tunner://workspace/tree',
            data: {
              'rootPath': ctx.facade.workspaceDirectory.path,
              'totalFilesCount': rootFolder.totalFilesCount,
              'root': handlers.nodeToJson(rootFolder),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ui/themes',
        name: 'Studio Theme Skins Catalog',
        description:
            'Catalog of available .tntheme studio skins and currently active skin identifier.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://ui/themes',
            data: {
              'activeSkinId': ctx.activeSkinId,
              'count': ctx.availableSkins.length,
              'skins': ctx.availableSkins
                  .map((s) => s.toJson())
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ui/docking/layout',
        name: 'Studio Docking Layout',
        description:
            'Current multi-panel DAW docking zone assignment, split ratios, and available presets.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://ui/docking/layout',
            data: handlers.dockLayoutToJson(ctx.dockLayout),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ui/navigation/tabs',
        name: 'Studio Navigation Tabs',
        description:
            'Canonical Tunner Studio workspace tabs and active tab identifier.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://ui/navigation/tabs',
            data: {
              'activeTabId': ctx.activeTabId.id,
              'tabs': StudioWorkspaceTabSpec.canonicalTabs
                  .map(
                    (t) => {
                      'id': t.id,
                      'index': t.index,
                      'label': t.desktopLabel,
                      'shortcut': t.desktopShortcut,
                      'windowShortcut': t.windowShortcut,
                      'breadcrumb': t.breadcrumb,
                    },
                  )
                  .toList(growable: false),
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_project_archive_audit',
        description:
            'Guides the agent to scan the workspace tree for .tunner project archives, verify SHA-256 integrity, and summarize manifest contents.',
        arguments: const [
          McpPromptArgument(
            name: 'packagePath',
            description:
                'Optional relative path of a specific .tunner archive to audit.',
            required: false,
          ),
        ],
        builder: (args) async {
          final packagePath = args['packagePath']?.trim();
          final targetText = packagePath != null && packagePath.isNotEmpty
              ? 'target archive "$packagePath"'
              : 'all .tunner archives found in tunner://workspace/tree';
          return McpPromptResult(
            description: 'Cryptographic integrity audit for .tunner packages.',
            messages: [
              McpPromptMessage.user(
                'Inspect tunner://workspace/tree and run tunner_package_decode(verifyHashes: true) on $targetText. '
                'Report SHA-256 integrity status, manifest metadata (title, author, BPM, sampleRate), and which components (score, routing matrix, synth preset, DJ session, audio stems) are present.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_workspace_layout_personalizer',
        description:
            'Guides the agent to inspect themes, docking layout, and navigation tabs to configure the workspace for a requested musical workflow.',
        arguments: const [
          McpPromptArgument(
            name: 'taskType',
            description:
                'Musical task (e.g., vocal_rehearsal, dj_mix, dsl_composition, mastering).',
            required: false,
          ),
        ],
        builder: (args) async {
          final taskType = args['taskType']?.trim().isNotEmpty == true
              ? args['taskType']!.trim()
              : 'studio_production';
          return McpPromptResult(
            description: 'Workspace visual layout personalizer for $taskType.',
            messages: [
              McpPromptMessage.user(
                'Read tunner://ui/themes, tunner://ui/docking/layout, and tunner://ui/navigation/tabs. '
                'Configure the studio UI for "$taskType" by calling tunner_ui_set_theme, tunner_ui_set_dock_layout, and tunner_ui_navigate_tab.',
              ),
            ],
          );
        },
      ),
    );
  }
}
