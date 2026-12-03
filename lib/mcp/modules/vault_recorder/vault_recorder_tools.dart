import '../../../features/media_vault/domain/media_asset_entity.dart';
import '../../../features/media_vault/domain/media_synergy_target.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'vault_recorder_context.dart';
import 'vault_recorder_handlers.dart';

class VaultRecorderMcpTools {
  final VaultRecorderMcpContext ctx;
  final VaultRecorderMcpHandlers handlers;

  const VaultRecorderMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_import_file',
        description:
            'Imports a local WAV, MIDI, MusicXML, ABC, or .tunner.json file from the workspace into the Media Vault catalog.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'file_path': {'type': 'string'},
          },
          'required': ['file_path'],
        },
        handler: handlers.handleVaultImportFile,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_search_assets',
        description:
            'Searches Media Vault assets by optional text query and MediaAssetKind filter.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'query': const {'type': 'string'},
            'kind': {
              'type': 'string',
              'enum': MediaAssetKind.values.map((e) => e.name).toList(),
            },
          },
        },
        handler: handlers.handleVaultSearchAssets,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_remove_asset',
        description:
            'Removes an asset from the Media Vault catalog and strips clips referencing it from the timeline.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'asset_id': {'type': 'string'},
          },
          'required': ['asset_id'],
        },
        handler: handlers.handleVaultRemoveAsset,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_place_clip',
        description:
            'Places a catalog asset onto a timeline track at start_ms with optional beatgrid quantization.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'asset_id': {'type': 'string'},
            'track_id': {'type': 'string'},
            'start_ms': {'type': 'integer', 'minimum': 0},
            'quantize': {'type': 'boolean'},
            'custom_clip_id': {'type': 'string'},
          },
          'required': ['asset_id', 'track_id', 'start_ms'],
        },
        handler: handlers.handleVaultPlaceClip,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_move_clip',
        description:
            'Moves an existing clip on a timeline track to a new start position in milliseconds.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'track_id': {'type': 'string'},
            'clip_id': {'type': 'string'},
            'new_start_ms': {'type': 'integer', 'minimum': 0},
          },
          'required': ['track_id', 'clip_id', 'new_start_ms'],
        },
        handler: handlers.handleVaultMoveClip,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_remove_clip',
        description: 'Removes a clip from a timeline track.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'track_id': {'type': 'string'},
            'clip_id': {'type': 'string'},
          },
          'required': ['track_id', 'clip_id'],
        },
        handler: handlers.handleVaultRemoveClip,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_set_track_state',
        description:
            'Updates mute and solo state for a timeline track and returns its audibility.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'track_id': {'type': 'string'},
            'is_muted': {'type': 'boolean'},
            'is_solo': {'type': 'boolean'},
            'toggle_mute': {'type': 'boolean'},
            'toggle_solo': {'type': 'boolean'},
          },
          'required': ['track_id'],
        },
        handler: handlers.handleVaultSetTrackState,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_export_timeline',
        description:
            'Exports the current timeline arrangement in wavMixdown, cueSheet, tunnerBundleJson, midi, musicXml, or abcNotation format to a sandboxed file path.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'format': {
              'type': 'string',
              'enum': MediaExportFormat.values.map((e) => e.name).toList(),
            },
            'output_path': const {'type': 'string'},
          },
          'required': const ['format', 'output_path'],
        },
        handler: handlers.handleVaultExportTimeline,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_persist_catalog',
        description:
            'Persists the Media Vault catalog and timeline arrangement snapshot to a JSON file inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'output_path': {'type': 'string'},
            'include_raw_bytes': {'type': 'boolean'},
          },
          'required': ['output_path'],
        },
        handler: handlers.handleVaultPersistCatalog,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vault_load_catalog',
        description:
            'Restores the Media Vault catalog and timeline arrangement from a previously persisted JSON file inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'file_path': {'type': 'string'},
          },
          'required': ['file_path'],
        },
        handler: handlers.handleVaultLoadCatalog,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_recorder_analyze_wav_take',
        description:
            'Analyzes a local WAV file offline (without microphone) using NSDF pitch contour tracking and FFT spectral centroid estimation, producing a PracticeTakeEntity.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'file_path': {'type': 'string'},
            'take_name': {'type': 'string'},
            'take_id': {'type': 'string'},
            'add_to_session': {'type': 'boolean'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
          },
          'required': ['file_path', 'take_name'],
        },
        handler: handlers.handleRecorderAnalyzeWavTake,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_recorder_compare_takes',
        description:
            'Compares two analyzed practice takes in the active session using SpectralComparatorService to compute pitch stability delta, in-tune percentages, spectral centroid delta, and pedagogical diagnosis.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'take_a_id': {'type': 'string'},
            'take_b_id': {'type': 'string'},
            'time_step_ms': {'type': 'integer', 'minimum': 10, 'maximum': 500},
            'include_points': {'type': 'boolean'},
          },
          'required': ['take_a_id', 'take_b_id'],
        },
        handler: handlers.handleRecorderCompareTakes,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_recorder_manage_session_take',
        description:
            'Updates gain, mute, solo, or A/B comparison selection for a take inside the active multi-track practice session.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'take_id': {'type': 'string'},
            'gain': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
            'is_muted': {'type': 'boolean'},
            'is_solo': {'type': 'boolean'},
            'select_as_take_a': {'type': 'boolean'},
            'select_as_take_b': {'type': 'boolean'},
          },
          'required': ['take_id'],
        },
        handler: handlers.handleRecorderManageSessionTake,
      ),
    );
  }
}
