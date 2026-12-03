import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'importers_omr_context.dart';
import 'importers_omr_handlers_1.dart';
import 'importers_omr_handlers_2.dart';

class ImportersOmrMcpTools {
  final ImportersOmrMcpContext ctx;
  final ImportersOmrMcpHandlers1 handlers1;
  final ImportersOmrMcpHandlers2 handlers2;

  const ImportersOmrMcpTools(this.ctx, this.handlers1, this.handlers2);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_import_score',
        description:
            'Universally imports a score from MusicXML (.musicxml/.xml/.mxl), MIDI (.mid/.midi), ABC (.abc), vector PDF (.pdf), or WAV (.wav) via filePath, contentBase64, or textContent.',
        inputSchema: {
          'type': 'object',
          'required': ['fileName'],
          'properties': {
            'filePath': {'type': 'string'},
            'contentBase64': {'type': 'string'},
            'textContent': {'type': 'string'},
            'fileName': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'loadAsActive': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleImportScore,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_import_pdf_omr',
        description:
            'Runs headless Vector OMR on a vector PDF score (from workspace filePath or contentBase64) and reconstructs a HierarchicalScore.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'filePath': {'type': 'string'},
            'contentBase64': {'type': 'string'},
            'fileName': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'loadAsActive': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleImportPdfOmr,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_omr_process_geometry',
        description:
            'Invokes VectorOmrEngine directly on raw vector lines and rectangles to reconstruct a HierarchicalScore headless.',
        inputSchema: {
          'type': 'object',
          'required': ['lines'],
          'properties': {
            'title': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'loadAsActive': {'type': 'boolean'},
            'lines': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['x1', 'y1', 'x2', 'y2'],
                'properties': {
                  'x1': {'type': 'number'},
                  'y1': {'type': 'number'},
                  'x2': {'type': 'number'},
                  'y2': {'type': 'number'},
                },
              },
            },
            'rects': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['x', 'y', 'width', 'height'],
                'properties': {
                  'x': {'type': 'number'},
                  'y': {'type': 'number'},
                  'width': {'type': 'number'},
                  'height': {'type': 'number'},
                  'isFilled': {'type': 'boolean'},
                },
              },
            },
          },
        },
        handler: handlers1.handleOmrProcessGeometry,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_transcribe_wav',
        description:
            'Transcribes a WAV audio buffer or workspace file into a rhythmically quantized HierarchicalScore using MPM, with optional OfflinePitchContourAnalyzer diagnostics.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'filePath': {'type': 'string'},
            'audioBase64': {'type': 'string'},
            'title': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'minClarity': {'type': 'number', 'minimum': 0.1, 'maximum': 1.0},
            'silenceRms': {'type': 'number', 'minimum': 0.0, 'maximum': 0.5},
            'includePitchContour': {'type': 'boolean'},
            'loadAsActive': {'type': 'boolean'},
          },
        },
        handler: handlers1.handleTranscribeWav,
      ),
    );

    registry.registerTool(handlers1.buildTranscribeAudioTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_transcribe_frames',
        description:
            'Transcribes a sequence of monophonic or polyphonic pitch frames into a quantized HierarchicalScore using LiveTranscriptionEngine or PolyphonicTranscriptionEngine.',
        inputSchema: {
          'type': 'object',
          'required': ['mode', 'bpm', 'frames'],
          'properties': {
            'mode': {
              'type': 'string',
              'enum': ['monophonic', 'polyphonic'],
            },
            'title': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'loadAsActive': {'type': 'boolean'},
            'frames': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': ['frameDurationMs'],
                'properties': {
                  'noteName': {'type': 'string'},
                  'noteNames': {
                    'type': 'array',
                    'items': {'type': 'string'},
                  },
                  'frequencyHz': {'type': 'number'},
                  'clarity': {'type': 'number'},
                  'energyRms': {'type': 'number'},
                  'frameDurationMs': {'type': 'number', 'minimum': 1.0},
                },
              },
            },
          },
        },
        handler: handlers2.handleTranscribeFrames,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_pitch_convert',
        description:
            'Converts between Latin/English note names, MIDI numbers (0..127), and frequencies in Hz using CanonicalPitchNotationCodec.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'noteName': {'type': 'string'},
            'midiNumber': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'frequencyHz': {
              'type': 'number',
              'minimum': 15.0,
              'maximum': 20000.0,
            },
            'a4Ref': {'type': 'number', 'minimum': 350.0, 'maximum': 500.0},
            'preferFlats': {'type': 'boolean'},
          },
        },
        handler: handlers2.handlePitchConvert,
      ),
    );
  }
}
