import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'dj_mixer_context.dart';
import 'dj_mixer_handlers.dart';

class DjMixerMcpTools {
  final DjMixerMcpContext ctx;
  final DjMixerMcpHandlers handlers;

  const DjMixerMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_analyze_track',
        description:
            'Statelessly decodes a local WAV file inside the workspace and estimates BPM, multi-window Camelot key, duration, and RGB spectral waveform summary.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'file_path': {
              'type': 'string',
              'description':
                  'Workspace-relative or sandboxed path to a WAV file.',
            },
            'deck_id': {
              'type': 'string',
              'enum': ['A', 'B'],
              'description':
                  'Optional deck label for the analysis summary (does not mutate deck state).',
            },
            'waveform_buckets': {
              'type': 'integer',
              'minimum': 8,
              'maximum': 512,
              'description':
                  'Number of RGB spectral summary buckets (default 64).',
            },
          },
          'required': ['file_path'],
        },
        handler: handlers.handleAnalyzeTrack,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_check_harmonic_compatibility',
        description:
            'Evaluates Camelot Wheel harmonic compatibility between two keys and computes the optimal semitone shift.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'source_key': {
              'type': 'string',
              'description': 'Source Camelot key code (1A..12B).',
            },
            'target_key': {
              'type': 'string',
              'description': 'Target Camelot key code (1A..12B).',
            },
          },
          'required': ['source_key', 'target_key'],
        },
        handler: handlers.handleCheckHarmonicCompatibility,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_load_deck',
        description:
            'Loads a WAV file from the workspace into Deck A or Deck B with optional automatic BPM and Camelot key analysis.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'deck_id': {
              'type': 'string',
              'enum': ['A', 'B'],
            },
            'file_path': {
              'type': 'string',
              'description':
                  'Workspace-relative or sandboxed path to a WAV file.',
            },
            'title': {'type': 'string'},
            'artist': {'type': 'string'},
            'auto_analyze': {
              'type': 'boolean',
              'description':
                  'Run BPM and Camelot analysis on load (default true).',
            },
          },
          'required': ['deck_id', 'file_path'],
        },
        handler: handlers.handleLoadDeck,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_configure_deck_dsp',
        description:
            'Configures volume, trim, 3-band EQ, EQ kills, bipolar filter, beat-synced delay, and 4-stem isolation presets for Deck A or Deck B.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'deck_id': {
              'type': 'string',
              'enum': ['A', 'B'],
            },
            'volume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'trim': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
            'eq_low': {'type': 'number', 'minimum': 0.0, 'maximum': 1.5},
            'eq_mid': {'type': 'number', 'minimum': 0.0, 'maximum': 1.5},
            'eq_high': {'type': 'number', 'minimum': 0.0, 'maximum': 1.5},
            'toggle_kill_band': {
              'type': 'string',
              'enum': ['low', 'mid', 'high'],
            },
            'filter': {'type': 'number', 'minimum': -1.0, 'maximum': 1.0},
            'delay_active': {'type': 'boolean'},
            'delay_division': {
              'type': 'string',
              'enum': [
                'halfBeat',
                'quarterBeat',
                'eighthBeat',
                'sixteenthBeat',
              ],
            },
            'delay_feedback': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 0.8,
            },
            'delay_dry_wet': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'stem_preset': {
              'type': 'string',
              'enum': ['acapella', 'instrumental', 'rhythm', 'reset'],
            },
          },
          'required': ['deck_id'],
        },
        handler: handlers.handleConfigureDeckDsp,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_control_mixer_and_loops',
        description:
            'Controls DJ crossfader position/curve, master volume, quantized auto-loops, beat jumps, slip mode, and hot cues.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'crossfader_position': {
              'type': 'number',
              'minimum': -1.0,
              'maximum': 1.0,
            },
            'crossfader_curve': {
              'type': 'string',
              'enum': [
                'linear',
                'equalPower',
                'constantPower',
                'fastCut',
                'sharpCut',
              ],
            },
            'master_volume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'deck_id': {
              'type': 'string',
              'enum': ['A', 'B'],
            },
            'loop_action': {
              'type': 'string',
              'enum': ['engage', 'toggle', 'exit', 'halve', 'double'],
            },
            'loop_beats': {'type': 'number', 'minimum': 0.125, 'maximum': 32.0},
            'beat_jump': {'type': 'number'},
            'toggle_slip_mode': {'type': 'boolean'},
            'hot_cue_trigger': {'type': 'integer', 'minimum': 1, 'maximum': 4},
            'hot_cue_clear': {'type': 'integer', 'minimum': 1, 'maximum': 4},
          },
        },
        handler: handlers.handleControlMixerAndLoops,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_sync_decks',
        description:
            'Synchronizes target deck BPM and/or Camelot musical key to the opposite deck.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'target_deck_id': {
              'type': 'string',
              'enum': ['A', 'B'],
            },
            'sync_bpm': {'type': 'boolean'},
            'sync_key': {'type': 'boolean'},
          },
          'required': ['target_deck_id'],
        },
        handler: handlers.handleSyncDecks,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_render_transition_wav',
        description:
            'Renders an offline Smart Automix transition between Deck A and Deck B (with optional Bass-Swap EQ automation) to a stereo 16-bit PCM WAV file inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'deck_a_path': {
              'type': 'string',
              'description':
                  'Optional WAV file path for Deck A; uses currently loaded Deck A buffer if omitted.',
            },
            'deck_b_path': {
              'type': 'string',
              'description':
                  'Optional WAV file path for Deck B; uses currently loaded Deck B buffer if omitted.',
            },
            'output_path': {
              'type': 'string',
              'description': 'Destination WAV file path inside the workspace.',
            },
            'direction': {
              'type': 'string',
              'enum': ['deckAToDeckB', 'deckBToDeckA'],
            },
            'duration_bars': {'type': 'integer', 'minimum': 1, 'maximum': 64},
            'enable_bass_swap': {'type': 'boolean'},
            'crossfader_curve': {
              'type': 'string',
              'enum': [
                'linear',
                'equalPower',
                'constantPower',
                'fastCut',
                'sharpCut',
              ],
            },
            'reference_bpm': {
              'type': 'number',
              'minimum': 40.0,
              'maximum': 240.0,
            },
            'sample_rate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
          },
          'required': ['output_path'],
        },
        handler: handlers.handleRenderTransitionWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dj_extract_stem_wav',
        description:
            'Applies 4-stem isolation (acapella, instrumental, rhythm, or custom gains) to an input WAV file and writes the processed WAV inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'input_path': {'type': 'string'},
            'output_path': {'type': 'string'},
            'preset': {
              'type': 'string',
              'enum': ['acapella', 'instrumental', 'rhythm', 'custom'],
            },
            'gains': {
              'type': 'object',
              'properties': {
                'vocals': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
                'drums': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
                'bass': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
                'melody': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
              },
            },
          },
          'required': ['input_path', 'output_path', 'preset'],
        },
        handler: handlers.handleExtractStemWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_mixer_configure_track',
        description:
            'Configures volume, stereo pan, mute, and solo flags for a track in the multi-track stem mixer.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'track_id': {'type': 'string'},
            'title': {'type': 'string'},
            'volume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'pan': {'type': 'number', 'minimum': -1.0, 'maximum': 1.0},
            'is_muted': {'type': 'boolean'},
            'is_solo': {'type': 'boolean'},
            'add_if_missing': {'type': 'boolean'},
          },
          'required': ['track_id'],
        },
        handler: handlers.handleMixerConfigureTrack,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_mixer_render_stems_wav',
        description:
            'Renders a stereo 16-bit PCM WAV mixdown from multiple WAV stem files using constant-power panning, mute/solo logic, and soft-knee master limiting.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'stems': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'track_id': {'type': 'string'},
                  'file_path': {'type': 'string'},
                  'title': {'type': 'string'},
                  'volume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
                  'pan': {'type': 'number', 'minimum': -1.0, 'maximum': 1.0},
                  'is_muted': {'type': 'boolean'},
                  'is_solo': {'type': 'boolean'},
                },
                'required': ['track_id', 'file_path'],
              },
            },
            'output_path': {'type': 'string'},
            'sample_rate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'master_gain': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
          },
          'required': ['stems', 'output_path'],
        },
        handler: handlers.handleMixerRenderStemsWav,
      ),
    );
  }
}
