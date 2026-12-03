import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'autotune_metronome_context.dart';
import 'autotune_metronome_handlers.dart';

class AutotuneMetronomeMcpTools {
  final AutotuneMetronomeMcpContext ctx;
  final AutotuneMetronomeMcpHandlers handlers;

  const AutotuneMetronomeMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vocal_autotune_wav',
        description:
            'Autonomously extracts F0 contour and applies TD-PSOLA pitch correction with optional formant preservation to a WAV file inside the workspace.',
        inputSchema: {
          'type': 'object',
          'required': ['inputWavPath'],
          'properties': {
            'inputWavPath': {'type': 'string'},
            'outputWavPath': {'type': 'string'},
            'scaleRoot': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'scaleType': {
              'type': 'string',
              'enum': [
                'chromatic',
                'major',
                'naturalMinor',
                'harmonicMinor',
                'majorPentatonic',
                'minorPentatonic',
                'blues',
              ],
            },
            'preset': {
              'type': 'string',
              'enum': [
                'naturalStudio',
                'smoothPop',
                'hardTuneUrban',
                'vocalDoubler',
              ],
            },
            'retuneSpeedMs': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 500.0,
            },
            'correctionAmount': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
            },
            'formantPreservation': {'type': 'boolean'},
            'leadVocalMix': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'a4Reference': {
              'type': 'number',
              'minimum': 220.0,
              'maximum': 880.0,
            },
            'windowSize': {'type': 'integer', 'minimum': 256, 'maximum': 16384},
            'hopSize': {'type': 'integer', 'minimum': 64, 'maximum': 8192},
            'crossfadeMs': {'type': 'number', 'minimum': 0.0, 'maximum': 40.0},
          },
        },
        handler: handlers.handleVocalAutotuneWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vocal_quantize_pitch',
        description:
            'Quantizes a detected pitch in Hz to the nearest allowed pitch class of a configured musical scale using ScaleQuantizer.',
        inputSchema: {
          'type': 'object',
          'required': ['detectedPitchHz', 'config'],
          'properties': {
            'detectedPitchHz': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 20000.0,
            },
            'config': {'type': 'object'},
            'deltaSeconds': {
              'type': 'number',
              'minimum': 0.001,
              'maximum': 1.0,
            },
          },
        },
        handler: handlers.handleVocalQuantizePitch,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vocal_wav_to_score',
        description:
            'Extracts a pitch contour from a vocal WAV file and transcribes it into a quantized HierarchicalScore via VocalScoreConverter.',
        inputSchema: {
          'type': 'object',
          'required': ['inputWavPath', 'bpm'],
          'properties': {
            'inputWavPath': {'type': 'string'},
            'title': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 30, 'maximum': 300},
            'timeSignatureNumerator': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
            },
            'timeSignatureDenominator': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
            },
            'preferCorrectedPitch': {'type': 'boolean'},
            'setAsActiveScore': {'type': 'boolean'},
            'snapToScale': {
              'type': 'object',
              'required': ['rootKey', 'scaleType'],
              'properties': {
                'rootKey': {'type': 'integer', 'minimum': 0, 'maximum': 11},
                'scaleType': {'type': 'string'},
              },
            },
          },
        },
        handler: handlers.handleVocalWavToScore,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_vocal_snap_score_to_scale',
        description:
            'Snaps all pitched notes in a SongPackage JSON object to the nearest allowed degree of a target scale (Melodyne-style 1-Tap Snap).',
        inputSchema: {
          'type': 'object',
          'required': ['scorePackageJson', 'rootKey', 'scaleType'],
          'properties': {
            'scorePackageJson': {'type': 'object'},
            'rootKey': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'scaleType': {'type': 'string'},
          },
        },
        handler: handlers.handleVocalSnapScoreToScale,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_metronome_generate_click_wav',
        description:
            'Generates a deterministic 16-bit mono WAV metronome click-track supporting simple and compound meters (3/4, 4/4, 6/8, etc.), subdivisions, and count-in bars.',
        inputSchema: {
          'type': 'object',
          'required': ['bpm', 'bars', 'outputPath'],
          'properties': {
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'numerator': {'type': 'integer', 'minimum': 1, 'maximum': 32},
            'denominator': {'type': 'integer', 'minimum': 1, 'maximum': 16},
            'bars': {'type': 'integer', 'minimum': 1, 'maximum': 256},
            'countInBars': {'type': 'integer', 'minimum': 0, 'maximum': 16},
            'subdivision': {'type': 'integer', 'minimum': 1, 'maximum': 4},
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'outputPath': {'type': 'string'},
          },
        },
        handler: handlers.handleMetronomeGenerateClickWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_metronome_analyze_tap_tempo',
        description:
            'Analyzes a sequence of tap timestamps in milliseconds using TapTempoEngine to compute weighted BPM, jitter statistics, and Italian tempo mark.',
        inputSchema: {
          'type': 'object',
          'required': ['timestampsMs'],
          'properties': {
            'timestampsMs': {
              'type': 'array',
              'minItems': 1,
              'items': {'type': 'integer', 'minimum': 0},
            },
            'minBpm': {'type': 'integer', 'minimum': 20, 'maximum': 250},
            'maxBpm': {'type': 'integer', 'minimum': 40, 'maximum': 300},
            'inactivityTimeoutMs': {
              'type': 'integer',
              'minimum': 500,
              'maximum': 10000,
            },
          },
        },
        handler: handlers.handleMetronomeAnalyzeTapTempo,
      ),
    );
  }
}
