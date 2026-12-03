import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'persistence_shell_context.dart';
import 'persistence_shell_handlers.dart';

class PersistenceShellMcpTools {
  final PersistenceShellMcpContext ctx;
  final PersistenceShellMcpHandlers handlers;

  const PersistenceShellMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_get_user_settings',
        description:
            'Reads the persisted AppUserSettingsEntity snapshot atomically, optionally filtered by logical sections (audio, workspace, pedagogy, themes, history).',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'sections': {
              'type': 'array',
              'items': {
                'type': 'string',
                'enum': ['audio', 'workspace', 'pedagogy', 'themes', 'history'],
              },
              'description':
                  'Optional list of sections to return. Omit to return the complete settings map.',
            },
          },
        },
        handler: handlers.handleGetUserSettings,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_update_user_settings',
        description:
            'Atomically updates one or more user preferences (referencePitch, bpm, selectedInstrumentId, selectedTemperamentId, temperamentRootKey, isSmartWaitEnabled, displayMode, dspEngineName, targetRenderFps, centsPrecision, themes, activeScoreId) and notifies the live GUI via IPC if connected.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'referencePitch': {
              'type': 'number',
              'minimum': 415.0,
              'maximum': 466.0,
            },
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'selectedInstrumentId': {'type': 'string'},
            'selectedTemperamentId': {'type': 'string'},
            'temperamentRootKey': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 11,
            },
            'isSmartWaitEnabled': {'type': 'boolean'},
            'displayMode': {
              'type': 'string',
              'enum': ['essential', 'conservatoryPro'],
            },
            'dspEngineName': {'type': 'string'},
            'targetRenderFps': {
              'type': 'integer',
              'minimum': 30,
              'maximum': 144,
            },
            'centsPrecision': {
              'type': 'number',
              'minimum': 0.1,
              'maximum': 1.0,
            },
            'selectedThemeId': {'type': 'string'},
            'activeStudioThemeId': {'type': 'string'},
            'activeScoreId': {'type': 'string'},
          },
        },
        handler: handlers.handleUpdateUserSettings,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_reset_user_settings',
        description:
            'Resets persisted user settings back to AppUserSettingsEntity.defaultSettings by clearing the atomic JSON settings file (requires confirm=true).',
        inputSchema: const {
          'type': 'object',
          'required': ['confirm'],
          'properties': {
            'confirm': {
              'type': 'boolean',
              'description':
                  'Must be explicitly true to confirm resetting all user settings.',
            },
          },
        },
        handler: handlers.handleResetUserSettings,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_switch_workspace',
        description:
            'Switches the active studio workspace (learning, composition, production), applies optional tool visibility overrides, persists atomically, and emits a workspace.switched IPC event.',
        inputSchema: const {
          'type': 'object',
          'required': ['workspace'],
          'properties': {
            'workspace': {
              'type': 'string',
              'enum': ['learning', 'composition', 'production'],
            },
            'configurationOverrides': {
              'type': 'object',
              'properties': {
                'showMetronome': {'type': 'boolean'},
                'showStrobeTuner': {'type': 'boolean'},
                'showSheetMusicCanvas': {'type': 'boolean'},
                'showAcousticSpectrogram': {'type': 'boolean'},
                'showChordAnalyzer': {'type': 'boolean'},
              },
            },
          },
        },
        handler: handlers.handleSwitchWorkspace,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_search_tools',
        description:
            'Searches the global Tunner tool catalog (AppToolCatalog) using diacritic-insensitive free-text search and optional category filtering.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'default': '',
              'description': 'Free-text search query.',
            },
            'category': {
              'type': 'string',
              'description':
                  'Optional AppToolCategory name (tuner, metronome, learning, recording, library, acousticLab, settings).',
            },
          },
        },
        handler: handlers.handleSearchTools,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_manage_custom_theme',
        description:
            'Lists, creates/updates (upsert), deletes, or selects custom Pure Dart ThemePaletteData entries persisted in AppUserSettingsEntity.',
        inputSchema: const {
          'type': 'object',
          'required': ['action'],
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['list', 'upsert', 'delete', 'select'],
            },
            'themeId': {'type': 'string'},
            'studioThemeId': {'type': 'string'},
            'paletteData': {
              'type': 'object',
              'description':
                  'ThemePaletteData JSON object required when action="upsert".',
            },
          },
        },
        handler: handlers.handleManageCustomTheme,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_seed_workspace_assets',
        description:
            'Generates canonical seed WAV audio files via StudioWorkspaceSeedProvider and writes them into a sandboxed directory inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'targetDirectory': {
              'type': 'string',
              'default': '.',
              'description':
                  'Relative or workspace-contained target directory for seed files.',
            },
            'overwrite': {
              'type': 'boolean',
              'default': false,
              'description': 'When true, overwrites existing seed files.',
            },
          },
        },
        handler: handlers.handleSeedWorkspaceAssets,
      ),
    );
  }
}
