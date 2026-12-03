import '../../../features/navigation/domain/app_tool_item.dart';
import '../../../features/workspaces/domain/workspace_type.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'persistence_shell_context.dart';

class PersistenceShellMcpResourcesPrompts {
  final PersistenceShellMcpContext ctx;

  const PersistenceShellMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://settings/current',
        name: 'Current User Settings',
        description:
            'Persisted global user settings snapshot (AppUserSettingsEntity) loaded atomically from disk.',
        mimeType: 'application/json',
        reader: () async {
          final settings = await ctx.persistence.loadSettings();
          return McpResourceContent.json(
            uri: 'tunner://settings/current',
            data: settings.toMap(),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://workspace/active',
        name: 'Active Studio Workspace',
        description:
            'Active WorkspaceType (learning, composition, production), tool visibility configuration, and score summary.',
        mimeType: 'application/json',
        reader: () async {
          final settings = await ctx.persistence.loadSettings();
          final workspace = settings.activeWorkspace;
          final config =
              settings.workspaceConfiguration ??
              WorkspaceConfigurationEntity.defaultFor(workspace);
          return McpResourceContent.json(
            uri: 'tunner://workspace/active',
            data: {
              'activeWorkspace': workspace.serializedKey,
              'displayName': workspace.displayName,
              'tagline': workspace.tagline,
              'configuration': config.toMap(),
              'workspaceScoresCount': settings.workspaceScores.length,
              'activeScoreId': settings.activeScoreId,
              'hasActiveSessionScore': ctx.facade.activeScore != null,
              'activeSessionScoreTitle': ctx.facade.activeScore?.title,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://catalog/tools',
        name: 'Global Tunner Tool Catalog',
        description:
            'Complete navigable catalog of Tunner tools (AppToolCatalog) organized across functional categories.',
        mimeType: 'application/json',
        reader: () async {
          final categories = AppToolCategory.values
              .map(
                (c) => {
                  'name': c.name,
                  'displayName': c.displayName,
                  'iconKey': c.iconKey,
                },
              )
              .toList(growable: false);
          final tools = AppToolCatalog.tools
              .map(PersistenceShellMcpContext.toolItemToJson)
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://catalog/tools',
            data: {
              'count': tools.length,
              'categories': categories,
              'tools': tools,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://help/tools',
        name: 'Pedagogical and Acoustic Reference Guide',
        description:
            'Pure Dart technical and pedagogical reference guide with acoustic formulas and standard workflow shortcuts.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://help/tools',
            data: {
              'count': PersistenceShellMcpContext.canonicalHelpItems.length,
              'items': PersistenceShellMcpContext.canonicalHelpItems,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://themes/palettes',
        name: 'Custom Theme Palettes and Active Skin',
        description:
            'Active theme identifiers and custom Pure Dart ARGB32 palettes persisted in AppUserSettingsEntity.',
        mimeType: 'application/json',
        reader: () async {
          final settings = await ctx.persistence.loadSettings();
          return McpResourceContent.json(
            uri: 'tunner://themes/palettes',
            data: {
              'selectedThemeId': settings.selectedThemeId,
              'activeStudioThemeId': settings.activeStudioThemeId,
              'customPalettesCount': settings.customPalettes.length,
              'customPalettes': settings.customPalettes
                  .map(PersistenceShellMcpContext.paletteSummaryJson)
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://runtime/capabilities',
        name: 'Headless Runtime Capabilities and Diagnostics',
        description:
            'Diagnostics for HeadlessCompositionRoot: native DSP FFI status, persistence path, IPC GUI attachment, and mounted services.',
        mimeType: 'application/json',
        reader: () async {
          final settings = await ctx.persistence.loadSettings();
          final root = ctx.facade.root;
          return McpResourceContent.json(
            uri: 'tunner://runtime/capabilities',
            data: {
              'mode': 'headless',
              'status': ctx.facade.isDisposed ? 'disposed' : 'ready',
              'uptimeMs': ctx.facade.uptimeMs,
              'startedAtUtc': ctx.facade.startedAtUtc.toIso8601String(),
              'workspacePath': ctx.facade.workspaceDirectory.path,
              'persistenceService': root.persistenceService.runtimeType
                  .toString(),
              'ffiNativeLoaded': root.nativeDspBridge.isNativeAvailable,
              'dspBridgeEngine': root.nativeDspBridge.engineName,
              'ipcGuiConnected': ctx.facade.onIpcEvent != null,
              'learnerProfile': settings.learnerProfile.toJson(),
              'loadedServices': const [
                'PosixFileGateway',
                'AtomicJsonFilePersistenceService',
                'NativeDspFfiBridge',
                'StudioMasterDspChain',
                'StudioAudioDeviceMatrixService',
                'StudioMasterClockService',
                'LocalDiskStudioFileSystemRepository',
                'PolyphonicVoicePool',
                'ScorePlaybackCoordinator',
                'StudioOsAudioKernel',
                'TunnerOsKernel',
                'UniversalScoreImporterService',
                'ScoreEditorController',
                'LocalProjectStorageRepository',
                'SongDecomposerService',
                'DjConsoleHeadlessController',
                'ModularRackHeadlessController',
                'MediaVaultHeadlessController',
              ],
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_configure_studio_session',
        description:
            'Configures the studio environment (concert pitch A4, temperament, instrument, workspace, and tool panels) for a specific musical goal.',
        arguments: const [
          McpPromptArgument(
            name: 'goal',
            description:
                'Session goal (e.g. baroque rehearsal at 415 Hz, beginner vocal practice, acoustic lab).',
            required: false,
          ),
          McpPromptArgument(
            name: 'workspace',
            description:
                'Target workspace (learning, composition, production).',
            required: false,
          ),
          McpPromptArgument(
            name: 'referencePitchA4',
            description:
                'Target concert pitch A4 in Hz (e.g. 415.0, 440.0, 442.0).',
            required: false,
          ),
        ],
        builder: (args) async {
          final goal = args['goal'] ?? 'general conservatory practice';
          final workspace = args['workspace'] ?? 'learning';
          final a4 = args['referencePitchA4'] ?? '440.0';
          return McpPromptResult(
            description: 'Studio session configuration workflow.',
            messages: [
              McpPromptMessage.user(
                'Configure Tunner Studio for "$goal" (workspace: $workspace, A4: $a4 Hz). '
                'Step 1: Read tunner://settings/current and tunner://workspace/active. '
                'Step 2: Call tunner_update_user_settings with the required concert pitch, temperament, instrument, and cents precision. '
                'Step 3: Call tunner_switch_workspace to activate "$workspace" with appropriate panel visibility overrides.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_discover_workflow_tools',
        description:
            'Maps a complex musical task to the exact sequence of Tunner modules, tools, and acoustic formulas required.',
        arguments: const [
          McpPromptArgument(
            name: 'taskDescription',
            description:
                'Description of the musical or audio engineering task.',
            required: false,
          ),
        ],
        builder: (args) async {
          final task =
              args['taskDescription'] ??
              'transcribe a vocal take, edit the score, and export stems';
          return McpPromptResult(
            description: 'Workflow tool discovery and chaining guide.',
            messages: [
              McpPromptMessage.user(
                'Plan an end-to-end Tunner workflow for: "$task". '
                'Step 1: Read tunner://catalog/tools and tunner://help/tools. '
                'Step 2: Call tunner_search_tools with relevant keywords from the task. '
                'Step 3: Produce a step-by-step execution plan listing the corresponding MCP tools and acoustic parameters.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_backup_and_migrate_settings',
        description:
            'Audits, backs up, updates, or safely resets user settings, presets, and custom theme palettes.',
        arguments: const [
          McpPromptArgument(
            name: 'operation',
            description: 'Desired operation (audit, backup, migrate, reset).',
            required: false,
          ),
        ],
        builder: (args) async {
          final operation = args['operation'] ?? 'audit';
          return McpPromptResult(
            description: 'User settings backup and migration workflow.',
            messages: [
              McpPromptMessage.user(
                'Perform a "$operation" workflow on the persisted Tunner user settings. '
                'Step 1: Call tunner_get_user_settings to inspect the current atomic JSON configuration. '
                'Step 2: Read tunner://themes/palettes to verify custom palettes. '
                'Step 3: Apply changes safely with tunner_update_user_settings, tunner_manage_custom_theme, or tunner_reset_user_settings (only with explicit confirmation).',
              ),
            ],
          );
        },
      ),
    );
  }
}
