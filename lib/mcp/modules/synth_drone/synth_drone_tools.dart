import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'synth_drone_context.dart';
import 'synth_drone_handlers_1.dart';
import 'synth_drone_handlers_2.dart';

class SynthDroneMcpTools {
  final SynthDroneMcpContext ctx;
  final SynthDroneMcpHandlers1 handlers1;
  final SynthDroneMcpHandlers2 handlers2;

  const SynthDroneMcpTools(this.ctx, this.handlers1, this.handlers2);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_synth_tone_wav',
        description:
            'Synthesizes a canonical 16-bit mono WAV file for a pure sine tone, harmonic musical note, or atonal metronome woodblock click.',
        inputSchema: {
          'type': 'object',
          'required': ['type'],
          'properties': {
            'type': {
              'type': 'string',
              'enum': ['sine', 'musical_note', 'metronome_click'],
            },
            'frequencyHz': {
              'type': 'number',
              'minimum': 20.0,
              'maximum': 20000.0,
            },
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.02,
              'maximum': 30.0,
            },
            'isDownbeat': {'type': 'boolean'},
            'seamlessLoop': {'type': 'boolean'},
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'outputPath': {'type': 'string'},
          },
        },
        handler: handlers1.handleSynthToneWav,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_synth_score_wav',
        description:
            'Renders the active session score, a provided scoreJson, or a list of timed MIDI note events to a canonical 16-bit mono WAV file via OfflineScoreWavRenderer.',
        inputSchema: {
          'type': 'object',
          'required': ['outputPath'],
          'properties': {
            'outputPath': {'type': 'string'},
            'scoreJson': {'type': 'object'},
            'fullScoreJson': {'type': 'object'},
            'sampleFormat': {
              'type': 'string',
              'enum': ['pcm16', 'pcm24', 'ieeeFloat32'],
            },
            'enableTpdfDither': {'type': 'boolean'},
            'notes': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['startSeconds', 'durationSeconds', 'midiPitch'],
                'properties': {
                  'startSeconds': {'type': 'number', 'minimum': 0.0},
                  'durationSeconds': {'type': 'number', 'minimum': 0.02},
                  'midiPitch': {
                    'type': 'integer',
                    'minimum': 0,
                    'maximum': 127,
                  },
                  'velocity': {'type': 'integer', 'minimum': 1, 'maximum': 127},
                  'patch': {'type': 'integer', 'minimum': 0, 'maximum': 127},
                },
              },
            },
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'totalDurationSeconds': {
              'type': 'number',
              'minimum': 0.1,
              'maximum': 300.0,
            },
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'a4Ref': {'type': 'number', 'minimum': 220.0, 'maximum': 880.0},
            'engine': {
              'type': 'string',
              'enum': ['additive', 'sf2', 'polyphonic'],
            },
            'sf2Patch': {'type': 'integer', 'minimum': 0, 'maximum': 127},
          },
        },
        handler: handlers1.handleSynthScoreWav,
        advancedHandler: handlers1.handleSynthScoreWavAdvanced,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_sf2_load_bank',
        description:
            'Loads and inspects an external SoundFont2 (.sf2) bank from the sandboxed workspace, or resets to the built-in Tunner Acoustic Essentials bank.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'sf2FilePath': {'type': 'string'},
            'resetToEssentials': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleSf2LoadBank,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_sf2_render_note',
        description:
            'Renders a single MIDI note using the active SoundFont2 bank and patch to a WAV file inside the workspace.',
        inputSchema: {
          'type': 'object',
          'required': ['midiPitch', 'outputPath'],
          'properties': {
            'midiPitch': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'patch': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 30.0,
            },
            'velocity': {'type': 'integer', 'minimum': 1, 'maximum': 127},
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'outputPath': {'type': 'string'},
          },
        },
        handler: handlers1.handleSf2RenderNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_polyphonic_render_chord',
        description:
            'Renders a polyphonic chord using PolyphonicVoicePool to a stereo 16-bit WAV file inside the workspace.',
        inputSchema: {
          'type': 'object',
          'required': ['midiNotes', 'durationSeconds', 'outputPath'],
          'properties': {
            'midiNotes': {
              'type': 'array',
              'minItems': 1,
              'items': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            },
            'waveform': {
              'type': 'string',
              'enum': ['sine', 'sawtooth', 'pulse', 'triangle'],
            },
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 30.0,
            },
            'velocity': {'type': 'number', 'minimum': 0.05, 'maximum': 1.0},
            'adsr': {
              'type': 'object',
              'properties': {
                'attack': {'type': 'number', 'minimum': 0.001, 'maximum': 5.0},
                'decay': {'type': 'number', 'minimum': 0.001, 'maximum': 5.0},
                'sustain': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
                'release': {'type': 'number', 'minimum': 0.001, 'maximum': 5.0},
              },
            },
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'outputPath': {'type': 'string'},
          },
        },
        handler: handlers2.handlePolyphonicRenderChord,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_export_stems_and_midi',
        description:
            'Synthesizes individual audio stems, stereo master mixdown WAV, and Standard MIDI File (SMF) for a score and persists them inside the workspace. Without scoreJson or fullScoreJson it exports the tracks of the active song, each with its own notes; with scoreJson it exports a single track. Tracks with no notes are not exported and are listed in tracksWithoutNotes.',
        inputSchema: {
          'type': 'object',
          'required': ['bpm', 'trackTitle'],
          'properties': {
            'scoreJson': {'type': 'object'},
            'fullScoreJson': {'type': 'object'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'trackTitle': {'type': 'string'},
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'sampleFormat': {
              'type': 'string',
              'enum': ['pcm16', 'pcm24', 'ieeeFloat32'],
            },
            'enableTpdfDither': {'type': 'boolean'},
            'engine': {
              'type': 'string',
              'enum': ['additive', 'sf2', 'polyphonic'],
            },
            'a4Ref': {'type': 'number', 'minimum': 220.0, 'maximum': 880.0},
            'includeMasterMixdown': {'type': 'boolean'},
            'includeIndividualStems': {'type': 'boolean'},
            'includeMidiFile': {'type': 'boolean'},
            'includeMelodyTrack': {'type': 'boolean'},
            'includeMetronomeTrack': {'type': 'boolean'},
            'includeAccompanimentTrack': {'type': 'boolean'},
            'outputSubfolder': {'type': 'string'},
          },
        },
        handler: handlers2.handleExportStemsAndMidi,
        advancedHandler: handlers2.handleExportStemsAndMidiAdvanced,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_drone_generate_wav',
        description:
            'Generates a seamless looping harmonic pedal drone WAV file with configurable timbre, fifth/octave harmonics, volume, A4 reference, and historical temperament.',
        inputSchema: {
          'type': 'object',
          'required': ['rootNoteIndex', 'octave', 'outputPath'],
          'properties': {
            'rootNoteIndex': {'type': 'integer', 'minimum': 0, 'maximum': 11},
            'octave': {'type': 'integer', 'minimum': 0, 'maximum': 8},
            'includeFifth': {'type': 'boolean'},
            'includeOctave': {'type': 'boolean'},
            'timbre': {
              'type': 'string',
              'enum': ['pureSine', 'warmFlute', 'richCello', 'organ'],
            },
            'harmonicBalance': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
            },
            'volume': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'a4Ref': {'type': 'number', 'minimum': 220.0, 'maximum': 880.0},
            'temperamentId': {'type': 'string'},
            'temperamentRootKey': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 11,
            },
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.2,
              'maximum': 30.0,
            },
            'sampleRate': {
              'type': 'integer',
              'minimum': 8000,
              'maximum': 96000,
            },
            'outputPath': {'type': 'string'},
          },
        },
        handler: handlers2.handleDroneGenerateWav,
        advancedHandler: handlers2.handleDroneGenerateWavAdvanced,
      ),
    );
  }
}
