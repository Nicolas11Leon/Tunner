import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'importers_omr_context.dart';

class ImportersOmrMcpResourcesPrompts {
  final ImportersOmrMcpContext ctx;

  const ImportersOmrMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://importer/formats',
        name: 'Supported Import and Export Formats',
        description:
            'Lists all score, OMR, and audio formats supported by Tunner in headless Pure Dart mode.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://importer/formats',
            data: {
              'import': const [
                'musicxml',
                'xml',
                'mxl',
                'mid',
                'midi',
                'abc',
                'pdf_vector_omr',
                'wav_monophonic',
              ],
              'export': const [
                'musicxml',
                'midi_smf0',
                'midi_smf1',
                'abc',
                'pdf_vector',
              ],
              'transcriptionModes': const [
                'wav_mpm_monophonic',
                'pitch_contour_offline',
                'frames_monophonic',
                'frames_polyphonic',
              ],
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://importer/last-result',
        name: 'Last Import or Transcription Result',
        description:
            'Metadata, counts, and warnings from the most recent import, OMR, or transcription operation in this session.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://importer/last-result',
            data:
                ctx.lastImportResult ??
                const {
                  'hasResult': false,
                  'format': null,
                  'title': null,
                  'totalMeasures': 0,
                  'totalNotes': 0,
                  'warnings': <String>[],
                },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'convert_score_pipeline',
        description:
            'Guides an AI agent through importing a score from any supported format, validating metric integrity, and exporting to target formats.',
        arguments: const [
          McpPromptArgument(
            name: 'sourcePath',
            description: 'Workspace-relative path to the source score file.',
            required: true,
          ),
          McpPromptArgument(
            name: 'targetFormats',
            description:
                'Comma-separated export targets (e.g. "musicxml,midi,pdf").',
            required: false,
          ),
        ],
        builder: (args) async {
          final sourcePath = args['sourcePath']!.trim();
          final targets = (args['targetFormats']?.trim().isNotEmpty ?? false)
              ? args['targetFormats']!.trim()
              : 'musicxml, midi, pdf';

          return McpPromptResult(
            description:
                'End-to-end score conversion pipeline with metric validation.',
            messages: [
              McpPromptMessage.user(
                'Convert "$sourcePath" into [$targets] using Tunner MCP:\n'
                '1. Call `tunner_import_score` with `filePath: "$sourcePath"` and `loadAsActive: true`.\n'
                '2. Read `tunner://importer/last-result` and inspect any parser warnings.\n'
                '3. Run `tunner_score_validate` to verify every measure meets its time signature.\n'
                '4. If any measure is invalid, repair it with `tunner_score_quantize` or `tunner_score_insert_note`.\n'
                '5. Export the validated score using the requested exporters (`tunner_export_musicxml`, `tunner_export_midi`, `tunner_export_abc`, `tunner_export_pdf`).',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'transcribe_recording_and_publish',
        description:
            'Transcribes a WAV recording into a clean score, optionally transposes it, and publishes printable PDF and MIDI files.',
        arguments: const [
          McpPromptArgument(
            name: 'wavPath',
            description: 'Workspace-relative path to the WAV recording.',
            required: true,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Estimated tempo in BPM (default: 120).',
            required: false,
          ),
          McpPromptArgument(
            name: 'targetKey',
            description: 'Optional target key or transposition description.',
            required: false,
          ),
        ],
        builder: (args) async {
          final wavPath = args['wavPath']!.trim();
          final bpm = (args['bpm']?.trim().isNotEmpty ?? false)
              ? args['bpm']!.trim()
              : '120';
          final targetKey = (args['targetKey']?.trim().isNotEmpty ?? false)
              ? args['targetKey']!.trim()
              : 'original key';

          return McpPromptResult(
            description:
                'Audio transcription, cleanup, and publication workflow.',
            messages: [
              McpPromptMessage.user(
                'Transcribe "$wavPath" at $bpm BPM and prepare for publication ($targetKey):\n'
                '1. Call `tunner_transcribe_wav` with `filePath: "$wavPath"`, `bpm: $bpm`, `includePitchContour: true`, `loadAsActive: true`.\n'
                '2. Read `tunner://score/active` and inspect the transcribed notes.\n'
                '3. Clean transient artifacts with `tunner_score_quantize`, `tunner_score_delete_note`, or `tunner_score_insert_note`.\n'
                '4. Transpose if needed via `tunner_score_transpose` and validate with `tunner_score_validate`.\n'
                '5. Export printable PDF (`tunner_export_pdf`) and reference MIDI (`tunner_export_midi`).',
              ),
            ],
          );
        },
      ),
    );
  }
}
