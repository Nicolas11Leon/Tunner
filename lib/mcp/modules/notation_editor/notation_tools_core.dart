import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'notation_editor_context.dart';
import 'notation_tools_ergonomic.dart';
import 'notation_handlers_editing.dart';
import 'notation_handlers_measure_ops.dart';
import 'notation_handlers_playback_export.dart';
import 'notation_handlers_project.dart';

class NotationEditorMcpTools1 {
  final NotationEditorMcpContext ctx;
  final NotationEditorMcpHandlers1 handlers1;
  final NotationEditorMcpHandlers2 handlers2;
  final NotationEditorMcpHandlers3 handlers3;
  final NotationEditorMcpHandlers4 handlers4;

  final NotationEditorMcpTools2 tools2;

  const NotationEditorMcpTools1(
    this.tools2,
    this.ctx,
    this.handlers1,
    this.handlers2,
    this.handlers3,
    this.handlers4,
  );

  void registerTools(McpRegistry registry) {
    tools2.registerErgonomicCompositionTools(registry);

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_create',
        description:
            'Creates a new polyphonic HierarchicalScore in the active MCP session with optional Grand Staff support.',
        inputSchema: {
          'type': 'object',
          'required': ['title'],
          'properties': {
            'scoreId': {'type': 'string'},
            'title': {'type': 'string'},
            'composer': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'measureCount': {
              'type': 'integer',
              'minimum': 1,
              'maximum': NotationEditorMcpContext.maxScoreMeasuresCap,
            },
            'staffCount': {'type': 'integer', 'minimum': 1, 'maximum': 4},
          },
        },
        handler: handlers1.handleScoreCreate,
      ),
    );

    registry.registerTool(tools2.buildGetMeasureTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_insert_note',
        description:
            'Inserts or updates a single note or rest ("--") in a measure, preserving independent (staff, voice) polyphony.',
        inputSchema: {
          'type': 'object',
          'required': [
            'measureIndex',
            'startTick',
            'durationTicks',
            'noteName',
          ],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'durationTicks': {'type': 'integer', 'minimum': 1},
            'noteName': {'type': 'string'},
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
            'isTied': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleInsertNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_insert_chord',
        description:
            'Inserts simultaneous chord notes at a given measure and tick within a specific (staff, voice) stream.',
        inputSchema: {
          'type': 'object',
          'required': [
            'measureIndex',
            'startTick',
            'durationTicks',
            'noteNames',
          ],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'durationTicks': {'type': 'integer', 'minimum': 1},
            'noteNames': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
            'isTied': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleInsertChord,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_compose_measures',
        description:
            'Atomically composes or replaces one or more polyphonic measures (supporting staff, voice, chords, rests, and ties) in a single call.',
        inputSchema: {
          'type': 'object',
          'required': ['measures'],
          'properties': {
            'measures': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'index': {'type': 'integer', 'minimum': 0},
                  'timeSignature': {'type': 'string'},
                  'keySignatureFifths': {
                    'type': 'integer',
                    'minimum': -7,
                    'maximum': 7,
                  },
                  'events': {
                    'type': 'array',
                    'items': {
                      'type': 'object',
                      'required': ['startTick', 'durationTicks'],
                      'properties': {
                        'startTick': {'type': 'integer', 'minimum': 0},
                        'durationTicks': {'type': 'integer', 'minimum': 1},
                        'notes': {
                          'type': 'array',
                          'items': {'type': 'string'},
                        },
                        'noteName': {'type': 'string'},
                        'isRest': {'type': 'boolean'},
                        'voice': {'type': 'integer', 'minimum': 1},
                        'staff': {'type': 'integer', 'minimum': 1},
                        'isTied': {'type': 'boolean'},
                      },
                    },
                  },
                },
              },
            },
          },
        },
        handler: handlers1.handleComposeMeasures,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_delete_note',
        description:
            'Deletes a note at the given measure and tick (optionally filtered by noteName, voice, or staff) and replaces emptied slots with a rest.',
        inputSchema: {
          'type': 'object',
          'required': ['measureIndex', 'startTick'],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'noteName': {'type': 'string'},
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
          },
        },
        handler: handlers2.handleDeleteNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_add_measure',
        description:
            'Appends or inserts an empty rest measure into the active score.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'timeSignature': {'type': 'string'},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'insertAtIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: handlers2.handleAddMeasure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_remove_measure',
        description:
            'Removes the measure at measureIndex (preserving at least 1 measure) and re-indexes remaining measures.',
        inputSchema: {
          'type': 'object',
          'required': ['measureIndex'],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: handlers2.handleRemoveMeasure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_set_metadata',
        description:
            'Updates score metadata (title, composer, bpm, staffCount) and/or measure timeSignature and keySignatureFifths.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'title': {'type': 'string'},
            'composer': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'staffCount': {'type': 'integer', 'minimum': 1, 'maximum': 4},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'timeSignature': {'type': 'string'},
          },
        },
        handler: handlers2.handleSetMetadata,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_quantize',
        description:
            'Quantizes note and rest durations in the active score (or a specific measure) to canonical rhythmic values.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: handlers2.handleQuantize,
      ),
    );

    registry.registerTool(tools2.buildTransposeTool());
    registry.registerTool(tools2.buildValidateTool());
    registry.registerTool(tools2.buildQueryTool());
    registry.registerTool(tools2.buildRenderTool());
    registry.registerTool(tools2.buildUndoTool());
    registry.registerTool(tools2.buildRedoTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_preview_note',
        description:
            'Auditions a single note via the headless ScorePlaybackCoordinator and returns its MIDI number and frequency.',
        inputSchema: {
          'type': 'object',
          'required': ['noteName'],
          'properties': {
            'noteName': {'type': 'string'},
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 5.0,
            },
            'velocity': {'type': 'number', 'minimum': 0.05, 'maximum': 1.0},
          },
        },
        handler: handlers3.handlePreviewNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_play',
        description:
            'Starts real score playback on ScorePlaybackCoordinator (and notifies the live GUI via authenticated IPC if connected).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'scoreId': {'type': 'string'},
            'startMeasure': {'type': 'integer', 'minimum': 0},
            'startSubTick': {'type': 'integer', 'minimum': 0},
            'bpm': {'type': 'number', 'minimum': 20.0, 'maximum': 300.0},
          },
          'additionalProperties': false,
        },
        handler: handlers3.handlePlay,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_stop',
        description:
            'Stops (or pauses when pause=true) real score playback on ScorePlaybackCoordinator and notifies the live GUI via IPC.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'pause': {'type': 'boolean'},
          },
          'additionalProperties': false,
        },
        handler: handlers3.handleStop,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_playback_status',
        description:
            'Returns the real-time playback transport state of ScorePlaybackCoordinator.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, dynamic>{},
          'additionalProperties': false,
        },
        handler: handlers3.handlePlaybackStatus,
      ),
    );

    registry.registerTool(tools2.buildExportMusicXmlTool());
    registry.registerTool(tools2.buildExportMidiTool());
    registry.registerTool(tools2.buildExportAbcTool());
    registry.registerTool(tools2.buildExportPdfTool());
  }
}
