import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'instruments_context.dart';
import 'instruments_handlers_1.dart';
import 'instruments_handlers_2.dart';

class InstrumentsMcpTools {
  final InstrumentsMcpContext ctx;
  final InstrumentsMcpHandlers1 handlers1;
  final InstrumentsMcpHandlers2 handlers2;

  const InstrumentsMcpTools(this.ctx, this.handlers1, this.handlers2);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_search_instruments',
        description:
            'Searches and filters the universal instrument catalog by free-text query, Hornbostel-Sachs category, subfamily, MIDI note coverage, or transposing status.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': 'Optional free-text keyword search query.',
            },
            'category': {
              'type': 'string',
              'description':
                  'Optional Hornbostel-Sachs category name or code (e.g. chordophone, aerophone, vocal).',
            },
            'subfamily': {
              'type': 'string',
              'description':
                  'Optional subfamily name or code (e.g. woodwind, brass, plucked_strings).',
            },
            'minMidiNote': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 127,
              'description':
                  'Optional MIDI note that the instrument must be able to reach.',
            },
            'maxMidiNote': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 127,
              'description':
                  'Optional upper MIDI note that the instrument must be able to reach.',
            },
            'onlyTransposing': {
              'type': 'boolean',
              'description':
                  'When true, returns only transposing instruments (transpositionSemitones != 0).',
            },
          },
        },
        handler: handlers1.handleSearchInstruments,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_get_instrument_detail',
        description:
            'Retrieves full acoustic, timbral, visual, and scaled tuning specifications for a single instrument by universalId or legacyProfileId.',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId'],
          'properties': {
            'instrumentId': {
              'type': 'string',
              'description':
                  'Universal ID (e.g. aerophone.woodwind.clarinet_bb) or legacy profile ID (e.g. bb_clarinet).',
            },
            'referencePitchA4': {
              'type': 'number',
              'minimum': 415.0,
              'maximum': 466.0,
              'default': 440.0,
            },
          },
        },
        handler: handlers1.handleGetInstrumentDetail,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_validate_instrument_range',
        description:
            'Validates whether lists of MIDI notes and/or frequencies in Hz fall within the playable acoustic range (tessitura) of an instrument.',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId'],
          'properties': {
            'instrumentId': {
              'type': 'string',
              'description': 'Universal ID or legacy profile ID.',
            },
            'midiNotes': {
              'type': 'array',
              'items': {'type': 'integer', 'minimum': 0, 'maximum': 127},
              'description': 'Optional list of MIDI note numbers to validate.',
            },
            'frequenciesHz': {
              'type': 'array',
              'items': {'type': 'number', 'exclusiveMinimum': 0},
              'description': 'Optional list of frequencies in Hz to validate.',
            },
          },
        },
        handler: handlers1.handleValidateInstrumentRange,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_transpose_note',
        description:
            'Transposes a note between written notation and concert sounding pitch for any instrument, supporting solfege, scientific notation, and enharmonic boundaries (Cb4, E#4, B#3, Fb4).',
        inputSchema: const {
          'type': 'object',
          'required': ['note', 'instrumentId'],
          'properties': {
            'note': {
              'type': 'string',
              'description':
                  'Input note in scientific or solfege notation (e.g. C4, Cb4, B#3, E#4, Sib3).',
            },
            'instrumentId': {
              'type': 'string',
              'description': 'Universal ID or legacy profile ID.',
            },
            'direction': {
              'type': 'string',
              'enum': ['written_to_sounding', 'sounding_to_written'],
              'default': 'written_to_sounding',
            },
            'a4RefHz': {
              'type': 'number',
              'minimum': 415.0,
              'maximum': 466.0,
              'default': 440.0,
            },
            'outputFormat': {
              'type': 'string',
              'enum': ['scientific', 'solfege'],
              'default': 'scientific',
            },
          },
        },
        handler: handlers1.handleTransposeNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_calculate_microtonal_frequency',
        description:
            'Computes the exact physical frequency in Hz for a MIDI note on an instrument applying concert pitch A4, transposition, historical temperament, and per-note/per-string microtonal detuning.',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId', 'midiNote'],
          'properties': {
            'instrumentId': {'type': 'string'},
            'midiNote': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'stringIndex': {'type': 'integer', 'minimum': 0},
            'referencePitchA4': {
              'type': 'number',
              'minimum': 415.0,
              'maximum': 466.0,
              'default': 440.0,
            },
            'temperamentId': {'type': 'string'},
            'detuningPresetId': {'type': 'string'},
            'customNoteCents': {
              'type': 'object',
              'description': 'Map of MIDI note (string key) to cents offset.',
            },
            'customStringCents': {
              'type': 'object',
              'description':
                  'Map of string index (string key) to cents offset.',
            },
          },
        },
        handler: handlers1.handleCalculateMicrotonalFrequency,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_get_standard_tuning',
        description:
            'Derives pure scaled open-string or standard tuning frequencies for an instrument at any concert pitch A4 (e.g. 440 Hz, 442 Hz, 415 Hz).',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId'],
          'properties': {
            'instrumentId': {'type': 'string'},
            'referencePitchA4': {
              'type': 'number',
              'minimum': 415.0,
              'maximum': 466.0,
              'default': 440.0,
            },
          },
        },
        handler: handlers1.handleGetStandardTuning,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_synthesize_instrument_note',
        description:
            'Synthesizes a procedural single-note PCM WAV file for any universal instrument with configurable sampleRate, resonanceFactor, harmonic brightness, and microtonal customization.',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId', 'outputWavPath'],
          'properties': {
            'instrumentId': {'type': 'string'},
            'midiNote': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'frequencyHz': {'type': 'number', 'exclusiveMinimum': 0},
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 15.0,
              'default': 1.0,
            },
            'velocity': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
              'default': 0.8,
            },
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 192000,
              'default': 44100,
            },
            'outputWavPath': {
              'type': 'string',
              'description':
                  'Relative or workspace-contained path where the 16-bit PCM WAV will be written.',
            },
            'customization': {
              'type': 'object',
              'description':
                  'Optional customization overrides (referencePitchA4, temperamentId, detuningPresetId, attackMultiplier, sustainMultiplier, harmonicBrightness, resonanceFactor).',
            },
          },
        },
        handler: handlers1.handleSynthesizeInstrumentNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_synthesize_instrument_phrase',
        description:
            'Synthesizes a canonical or custom musical phrase into a 16-bit PCM WAV file using ProceduralInstrumentSynthesizer with full timbral and microtonal customization.',
        inputSchema: const {
          'type': 'object',
          'required': ['instrumentId', 'outputWavPath'],
          'properties': {
            'instrumentId': {'type': 'string'},
            'phraseId': {
              'type': 'string',
              'description':
                  'Canonical phrase ID (major_arpeggio, bach_prelude, andean_pentatonic, funk_bassline, maqam_bayati_stanza).',
            },
            'customNotes': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['midiNote', 'durationTicks'],
                'properties': {
                  'midiNote': {'type': 'integer', 'minimum': 0, 'maximum': 127},
                  'durationTicks': {'type': 'integer', 'minimum': 1},
                  'velocity': {
                    'type': 'number',
                    'minimum': 0.0,
                    'maximum': 1.0,
                  },
                  'isRest': {'type': 'boolean'},
                },
              },
            },
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 192000,
              'default': 44100,
            },
            'outputWavPath': {'type': 'string'},
            'customization': {'type': 'object'},
          },
        },
        handler: handlers2.handleSynthesizeInstrumentPhrase,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_detect_instrument_from_signature',
        description:
            'Classifies the most likely musical instrument from an acoustic spectral signature (fundamental Hz, clarity, 8 overtone amplitudes, spectral centroid) using SmartInstrumentDetector.',
        inputSchema: const {
          'type': 'object',
          'required': [
            'fundamentalFrequencyHz',
            'clarity',
            'overtoneAmplitudes',
            'spectralCentroidHz',
          ],
          'properties': {
            'fundamentalFrequencyHz': {'type': 'number', 'minimum': 20.0},
            'clarity': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'overtoneAmplitudes': {
              'type': 'array',
              'items': {'type': 'number', 'minimum': 0.0},
              'minItems': 1,
              'maxItems': 8,
            },
            'spectralCentroidHz': {'type': 'number', 'minimum': 0.0},
            'limit': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 9,
              'default': 3,
            },
            'minimumConfidence': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
              'default': 0.75,
            },
          },
        },
        handler: handlers2.handleDetectInstrumentFromSignature,
      ),
    );
  }
}
