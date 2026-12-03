import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'project_library_context.dart';
import 'project_library_handlers_1.dart';
import 'project_library_handlers_2.dart';

class ProjectLibraryMcpTools {
  final ProjectLibraryMcpContext ctx;
  final ProjectLibraryMcpHandlers1 handlers1;
  final ProjectLibraryMcpHandlers2 handlers2;

  const ProjectLibraryMcpTools(this.ctx, this.handlers1, this.handlers2);

  void registerTools(McpRegistry registry) {
    registry.registerTool(handlers1.buildProjectSaveTool());
    registry.registerTool(handlers1.buildProjectLoadTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_tool_preset_save',
        description:
            'Saves a modular tool preset (.tnt) safely inside the workspace directory.',
        inputSchema: {
          'type': 'object',
          'required': ['relativePath', 'moduleTypeCode', 'customTitle'],
          'properties': {
            'relativePath': {'type': 'string'},
            'moduleTypeCode': {'type': 'string'},
            'customTitle': {'type': 'string'},
            'defaultViewMode': {'type': 'string'},
            'isPoweredOn': {'type': 'boolean'},
            'toolParameters': {'type': 'object'},
          },
        },
        handler: handlers1.handleToolPresetSave,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_tool_preset_load',
        description:
            'Loads a modular tool preset (.tnt) safely from the workspace directory.',
        inputSchema: {
          'type': 'object',
          'required': ['relativePath'],
          'properties': {
            'relativePath': {'type': 'string'},
          },
        },
        handler: handlers1.handleToolPresetLoad,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_library_load_song',
        description:
            'Loads a curated song package by songId into the active MCP session and updates the active score.',
        inputSchema: {
          'type': 'object',
          'required': ['songId'],
          'properties': {
            'songId': {'type': 'string'},
          },
        },
        handler: handlers1.handleLibraryLoadSong,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_song_decompose',
        description:
            'Parses melodyNotation and decomposes a song into Lead, Harmony/Piano, Bass, and Rhythm stems using SongDecomposerService.',
        inputSchema: {
          'type': 'object',
          'required': ['title', 'bpm', 'timeSignature', 'melodyNotation'],
          'properties': {
            'title': {'type': 'string'},
            'composer': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'melodyNotation': {'type': 'string'},
            'includeLead': {'type': 'boolean'},
            'includePiano': {'type': 'boolean'},
            'includeBass': {'type': 'boolean'},
            'includeRhythm': {'type': 'boolean'},
            'isMinorMode': {'type': 'boolean'},
            'mergeStems': {
              'type': 'boolean',
              'description':
                  'When true (default), merges all generated stems into ScoreSession as exportable staves/parts.',
            },
          },
        },
        handler: handlers1.handleSongDecompose,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_song_adapt_instrument',
        description:
            'Adapts the active song/score (or a curated songId) to a target instrument tessitura from InstrumentProfileEntity.standardInstruments.',
        inputSchema: {
          'type': 'object',
          'required': ['instrumentId'],
          'properties': {
            'songId': {'type': 'string'},
            'instrumentId': {'type': 'string'},
          },
        },
        handler: handlers1.handleSongAdaptInstrument,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_minus_one_configure',
        description:
            'Configures a Minus-One practice ensemble session for the active song, detecting and muting/attenuating the user instrument track.',
        inputSchema: {
          'type': 'object',
          'required': ['activeInstrumentId'],
          'properties': {
            'activeInstrumentId': {'type': 'string'},
            'muteUserTrack': {'type': 'boolean'},
            'guideVolume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
          },
        },
        handler: handlers2.handleMinusOneConfigure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_minus_one_restore',
        description:
            'Restores the full ensemble mixer by unmuting userTrackId and setting its volume back to standardVolume.',
        inputSchema: {
          'type': 'object',
          'required': ['userTrackId'],
          'properties': {
            'userTrackId': {'type': 'string'},
            'standardVolume': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
            },
          },
        },
        handler: handlers2.handleMinusOneRestore,
      ),
    );
  }
}
