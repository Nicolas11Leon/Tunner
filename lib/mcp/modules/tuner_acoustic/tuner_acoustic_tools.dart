import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'tuner_acoustic_context.dart';
import 'tuner_acoustic_handlers.dart';

class TunerAcousticMcpTools {
  final TunerAcousticMcpContext ctx;
  final TunerAcousticMcpHandlers handlers;

  const TunerAcousticMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_detect_pitch_wav',
        description:
            'Runs sliding-window McLeod Pitch Method (MPM) contour analysis on a WAV file inside the workspace, computing median/mean pitch, dominant note, and cents deviation against a chosen temperament.',
        inputSchema: {
          'type': 'object',
          'required': ['wavFilePath'],
          'properties': {
            'wavFilePath': {'type': 'string'},
            'windowSize': {'type': 'integer', 'minimum': 256, 'maximum': 16384},
            'hopSize': {'type': 'integer', 'minimum': 64, 'maximum': 8192},
            'a4Ref': {'type': 'number', 'minimum': 220.0, 'maximum': 880.0},
            'temperamentId': {'type': 'string'},
            'rootKey': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'anchorA4': {'type': 'boolean'},
            'minClarity': {'type': 'number', 'minimum': 0.05, 'maximum': 0.99},
            'silenceThreshold': {
              'type': 'number',
              'minimum': 0.0001,
              'maximum': 0.5,
            },
            'rigorPreset': {
              'type': 'string',
              'enum': [
                'beginner',
                'balancedRehearsal',
                'studioRecording',
                'noisyStage',
                'conservatoryMastery',
                'custom',
              ],
            },
            'applyDcBlocker': {'type': 'boolean'},
            'maxFrames': {'type': 'integer', 'minimum': 1, 'maximum': 5000},
          },
        },
        handler: handlers.handleDetectPitchWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_frequency_to_note',
        description:
            'Maps a frequency in Hz (or noteName) to solfege/English note names, MIDI number, target frequency, and cents deviation under a selected historical temperament.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'frequencyHz': {
              'type': 'number',
              'minimum': TunerAcousticMcpContext.minValidFrequencyHz,
              'maximum': TunerAcousticMcpContext.maxValidFrequencyHz,
            },
            'noteName': {'type': 'string'},
            'a4Ref': {
              'type': 'number',
              'minimum': TunerAcousticMcpContext.minValidA4RefHz,
              'maximum': TunerAcousticMcpContext.maxValidA4RefHz,
            },
            'temperamentId': {'type': 'string'},
            'rootKey': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'anchorA4': {'type': 'boolean'},
          },
        },
        handler: handlers.handleFrequencyToNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_temperament_table',
        description:
            'Computes the 12-tone chromatic frequency and cents-offset table for a given historical temperament, tonic rootKey, octave, and A4 reference.',
        inputSchema: {
          'type': 'object',
          'required': ['temperamentId'],
          'properties': {
            'temperamentId': {'type': 'string'},
            'rootKey': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'octave': {'type': 'integer', 'minimum': 0, 'maximum': 8},
            'a4Ref': {'type': 'number', 'minimum': 220.0, 'maximum': 880.0},
            'anchorA4': {'type': 'boolean'},
          },
        },
        handler: handlers.handleTemperamentTable,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_analyze_harmonics_wav',
        description:
            'Performs directed Hann-windowed DFT harmonic series analysis on a WAV file, with optional auto-F0 detection, returning partial amplitudes, spectral centroid, THD %, and timbre classification.',
        inputSchema: {
          'type': 'object',
          'required': ['wavFilePath'],
          'properties': {
            'wavFilePath': {'type': 'string'},
            'fundamentalHz': {
              'type': 'number',
              'minimum': TunerAcousticMcpContext.minValidFrequencyHz,
              'maximum': TunerAcousticMcpContext.maxValidFrequencyHz,
            },
            'startTimeMs': {'type': 'integer', 'minimum': 0},
            'windowSize': {'type': 'integer', 'minimum': 256, 'maximum': 16384},
            'maxHarmonics': {'type': 'integer', 'minimum': 1, 'maximum': 24},
          },
        },
        handler: handlers.handleAnalyzeHarmonicsWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_analyze_noise_floor_wav',
        description:
            'Measures ambient RMS, peak RMS, DC-offset, and recommended noise gate threshold on a WAV file using SignalConditioningFilter.',
        inputSchema: {
          'type': 'object',
          'required': ['wavFilePath'],
          'properties': {
            'wavFilePath': {'type': 'string'},
            'frameSize': {'type': 'integer', 'minimum': 128, 'maximum': 16384},
          },
        },
        handler: handlers.handleAnalyzeNoiseFloorWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_simulate_echo_suppression',
        description:
            'Simulates AcousticEchoSuppressor (AES) blanking window behavior on a timeline of metronome click timestamps and detected pitch events.',
        inputSchema: {
          'type': 'object',
          'required': ['clickTimestampsMs', 'pitchEvents'],
          'properties': {
            'clickTimestampsMs': {
              'type': 'array',
              'items': {'type': 'integer', 'minimum': 0},
            },
            'pitchEvents': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['timeMs', 'pitchHz'],
                'properties': {
                  'timeMs': {'type': 'integer', 'minimum': 0},
                  'pitchHz': {'type': 'number', 'minimum': 0.0},
                },
              },
            },
            'blankingDurationMs': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 500,
            },
          },
        },
        handler: handlers.handleSimulateEchoSuppression,
      ),
    );
  }
}
