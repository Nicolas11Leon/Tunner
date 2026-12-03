import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'harmony_chords_context.dart';
import 'harmony_chords_handlers.dart';

class HarmonyChordsMcpTools {
  final HarmonyChordsMcpContext ctx;
  final HarmonyChordsMcpHandlers handlers;

  const HarmonyChordsMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_analyze_chord_from_pcm',
        description:
            'Identifies a polyphonic chord from raw PCM samples or a workspace WAV file using ChromaVectorCalculator and PolyphonicChordRecognizer (defaults to stateless mode).',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'samples': {
              'type': 'array',
              'items': {'type': 'number'},
              'description':
                  'Normalized mono PCM samples in [-1.0, 1.0]. Provide either samples or wavPath.',
            },
            'wavPath': {
              'type': 'string',
              'description':
                  'Workspace-relative or workspace-contained path to a RIFF/WAVE file.',
            },
            'sampleRate': {
              'type': 'number',
              'default': 44100.0,
              'description':
                  'Sample rate in Hz (overridden by WAV header when wavPath is used).',
            },
            'a4Ref': {
              'type': 'number',
              'default': 440.0,
              'description': 'Concert pitch reference for A4 in Hz.',
            },
            'noiseGateRms': {
              'type': 'number',
              'default': 0.008,
              'description': 'Minimum RMS energy threshold to reject silence.',
            },
            'minMidi': {
              'type': 'integer',
              'default': 21,
              'description': 'Lowest MIDI note analyzed (21 = A0).',
            },
            'maxMidi': {
              'type': 'integer',
              'default': 108,
              'description': 'Highest MIDI note analyzed (108 = C8).',
            },
            'stateless': {
              'type': 'boolean',
              'default': true,
              'description':
                  'When true, bypasses temporal hysteresis for atomic one-shot MCP calls.',
            },
          },
        },
        handler: handlers.handleAnalyzeChordFromPcm,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_analyze_chord_from_frequencies',
        description:
            'Identifies a chord from a discrete map of frequency (Hz) to amplitude pairs.',
        inputSchema: const {
          'type': 'object',
          'required': ['frequencyAmplitudes'],
          'properties': {
            'frequencyAmplitudes': {
              'type': 'object',
              'additionalProperties': {'type': 'number'},
              'description':
                  'Map of frequency in Hz (as string keys) to linear amplitude values.',
            },
            'a4Ref': {
              'type': 'number',
              'default': 440.0,
              'description': 'Concert pitch reference for A4 in Hz.',
            },
            'stateless': {
              'type': 'boolean',
              'default': true,
              'description':
                  'When true, bypasses temporal hysteresis for atomic one-shot MCP calls.',
            },
          },
        },
        handler: handlers.handleAnalyzeChordFromFrequencies,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_detect_polyphonic_voicing',
        description:
            'Decomposes simultaneous polyphonic voices (piano/guitar/ensemble) from PCM samples or a workspace WAV file, reporting individual voice cents, salience, harmonic roles, and bass inversion.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'samples': {
              'type': 'array',
              'items': {'type': 'number'},
              'description':
                  'Normalized mono PCM samples in [-1.0, 1.0]. Provide either samples or wavPath.',
            },
            'wavPath': {
              'type': 'string',
              'description':
                  'Workspace-relative or workspace-contained path to a RIFF/WAVE file.',
            },
            'sampleRate': {'type': 'number', 'default': 44100.0},
            'a4Ref': {'type': 'number', 'default': 440.0},
            'maxVoices': {'type': 'integer', 'default': 6},
            'minMidi': {'type': 'integer', 'default': 21},
            'maxMidi': {'type': 'integer', 'default': 108},
            'noiseGateRms': {'type': 'number', 'default': 0.008},
            'stateless': {'type': 'boolean', 'default': true},
          },
        },
        handler: handlers.handleDetectPolyphonicVoicing,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_analyze_just_intonation',
        description:
            'Computes Just Intonation target frequency, cents offset vs JI and 12-TET, acoustic beat frequency in Hz, lock status, and tuning advice for a performed frequency against a root.',
        inputSchema: const {
          'type': 'object',
          'required': ['userFrequencyHz', 'rootFrequencyHz'],
          'properties': {
            'userFrequencyHz': {
              'type': 'number',
              'description': 'Detected user pitch frequency in Hz.',
            },
            'rootFrequencyHz': {
              'type': 'number',
              'description': 'Harmonic root frequency in Hz.',
            },
            'forcedRole': {
              'type': 'string',
              'description':
                  'Optional HarmonicRole enum name (e.g., majorThird, perfectFifth, harmonicSeventh).',
            },
            'rootNoteName': {
              'type': 'string',
              'description':
                  'Optional root note label to record in the active session.',
            },
            'chordType': {
              'type': 'string',
              'description':
                  'Optional HarmonicChordType enum name for session state.',
            },
            'updateSession': {
              'type': 'boolean',
              'default': true,
              'description':
                  'When true, updates tunner://harmony/tutor/session/current.',
            },
          },
        },
        handler: handlers.handleAnalyzeJustIntonation,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_calculate_ji_target_frequency',
        description:
            'Calculates the exact Just Intonation target frequency in Hz for a root frequency, HarmonicRole, and optional octave offset.',
        inputSchema: const {
          'type': 'object',
          'required': ['rootFrequencyHz', 'role'],
          'properties': {
            'rootFrequencyHz': {
              'type': 'number',
              'description': 'Harmonic root frequency in Hz.',
            },
            'role': {
              'type': 'string',
              'description':
                  'HarmonicRole enum name (e.g., majorThird, perfectFifth).',
            },
            'octaveOffset': {
              'type': 'integer',
              'default': 0,
              'description': 'Octave transposition offset (e.g., -1, 0, +1).',
            },
          },
        },
        handler: handlers.handleCalculateJiTargetFrequency,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_synthesize_ji_reference_chord',
        description:
            'Synthesizes a pure Just Intonation reference chord/drone using HarmonicReferenceSynth and optionally writes a 16-bit mono WAV file inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'required': ['rootFrequencyHz'],
          'properties': {
            'rootFrequencyHz': {
              'type': 'number',
              'description': 'Harmonic root frequency in Hz.',
            },
            'chordType': {
              'type': 'string',
              'description':
                  'HarmonicChordType enum name (defaults to majorTriad when roles is omitted).',
            },
            'roles': {
              'type': 'array',
              'items': {'type': 'string'},
              'description':
                  'Explicit list of HarmonicRole names overriding chordType.',
            },
            'durationMs': {
              'type': 'integer',
              'default': 2000,
              'description': 'Duration in milliseconds (50 to 30000).',
            },
            'volume': {
              'type': 'number',
              'default': 0.4,
              'description': 'Normalized volume in [0.0, 1.0].',
            },
            'sampleRate': {
              'type': 'integer',
              'default': 44100,
              'description': 'Sample rate in Hz.',
            },
            'outputPath': {
              'type': 'string',
              'description':
                  'Optional workspace-contained output path for exporting a 16-bit PCM WAV file.',
            },
          },
        },
        handler: handlers.handleSynthesizeJiReferenceChord,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_harmonic_tutor_configure_session',
        description:
            'Configures the active Harmonic Tutor session state (root note, root frequency, chord type, forced role, drone/listening flags).',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'rootNoteName': {'type': 'string'},
            'rootFrequencyHz': {'type': 'number'},
            'chordType': {'type': 'string'},
            'forcedRole': {'type': 'string'},
            'clearForcedRole': {'type': 'boolean', 'default': false},
            'isDroneActive': {'type': 'boolean'},
            'isListening': {'type': 'boolean'},
          },
        },
        handler: handlers.handleConfigureTutorSession,
      ),
    );
  }
}
