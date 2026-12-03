import '../../../features/instrument/domain/musical_phrase_entity.dart';
import '../../../features/instrument/domain/per_note_detuning_profile.dart';
import '../../../features/instrument/domain/universal_instrument_definition.dart';
import '../../../features/instrument/domain/universal_instrument_taxonomy.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'instruments_context.dart';

class InstrumentsMcpResourcesPrompts {
  final InstrumentsMcpContext ctx;

  const InstrumentsMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://catalog/instruments',
        name: 'Unified Universal Instrument Catalog',
        description:
            'Complete unified catalog of 40+ universal instruments with Hornbostel-Sachs taxonomy, acoustic ranges, transpositions, timbral profiles, and legacy profile mappings.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://catalog/instruments',
            data: ctx.catalogBridge.toJson(),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://catalog/taxonomy',
        name: 'Hornbostel-Sachs Instrument Taxonomy',
        description:
            'Formal Hornbostel-Sachs taxonomy (6 categories and 14 subfamilies) with instrument counts per branch.',
        mimeType: 'application/json',
        reader: () async {
          final categories = HornbostelSachsCategory.values
              .map((cat) {
                final count = UniversalInstrumentDefinition.filterByCategory(
                  cat,
                ).length;
                return {
                  'name': cat.name,
                  'code': cat.code,
                  'displayName': cat.displayName,
                  'instrumentCount': count,
                };
              })
              .toList(growable: false);

          final subfamilies = InstrumentSubfamily.values
              .map((sub) {
                final count = UniversalInstrumentDefinition.filterBySubfamily(
                  sub,
                ).length;
                return {
                  'name': sub.name,
                  'code': sub.code,
                  'displayName': sub.displayName,
                  'instrumentCount': count,
                };
              })
              .toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://catalog/taxonomy',
            data: {
              'categoryCount': categories.length,
              'subfamilyCount': subfamilies.length,
              'categories': categories,
              'subfamilies': subfamilies,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://catalog/detuning-presets',
        name: 'Microtonal Detuning Presets',
        description:
            'Canonical per-note and per-string microtonal detuning presets (standard, honky-tonk, Railsback stretch, 12-string shimmer, Maqam quarter-tone).',
        mimeType: 'application/json',
        reader: () async {
          final presets = PerNoteDetuningProfile.presets
              .map(InstrumentsMcpContext.detuningProfileToJson)
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://catalog/detuning-presets',
            data: {'count': presets.length, 'presets': presets},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://catalog/phrases',
        name: 'Canonical Musical Phrases Catalog',
        description:
            'Canonical musical phrases for procedural timbral calibration, synthesis testing, and ethnomusicology demos.',
        mimeType: 'application/json',
        reader: () async {
          final phrases = MusicalPhraseEntity.canonicalPhrases
              .map(InstrumentsMcpContext.phraseToJson)
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://catalog/phrases',
            data: {'count': phrases.length, 'phrases': phrases},
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_orchestration_range_audit',
        description:
            'Audits a multi-instrument arrangement against physical instrument tessituras and derives written parts for transposing instruments.',
        arguments: const [
          McpPromptArgument(
            name: 'ensemble',
            description:
                'Comma-separated list of instruments in the arrangement (e.g. flute, bb_clarinet, f_horn, cello).',
            required: false,
          ),
          McpPromptArgument(
            name: 'pieceTitle',
            description:
                'Optional title of the score or arrangement being audited.',
            required: false,
          ),
        ],
        builder: (args) async {
          final ensemble =
              args['ensemble'] ?? 'flute, bb_clarinet, f_horn, cello';
          final pieceTitle = args['pieceTitle'] ?? 'Untitled Arrangement';
          return McpPromptResult(
            description:
                'Orchestration range and transposition audit workflow.',
            messages: [
              McpPromptMessage.user(
                'Audit the orchestration for "$pieceTitle" with ensemble [$ensemble]. '
                'Step 1: Read tunner://catalog/instruments to inspect exact acoustic ranges and transposition semitones. '
                'Step 2: Call tunner_validate_instrument_range for each instrument part to detect out-of-range MIDI notes or frequencies. '
                'Step 3: Call tunner_transpose_note with direction="sounding_to_written" for every transposing instrument to produce accurate written parts.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_microtonal_ethnomusicology_lab',
        description:
            'Configures and synthesizes a traditional or microtonal phrase (e.g. Maqam Bayati, Andean Charango, Kora, Sitar) with historical temperaments and per-note detuning.',
        arguments: const [
          McpPromptArgument(
            name: 'tradition',
            description:
                'Musical tradition or system (e.g. Maqam Bayati, Andean Pentatonic, Baroque Vallotti).',
            required: false,
          ),
          McpPromptArgument(
            name: 'instrumentId',
            description: 'Target universalId or legacyProfileId.',
            required: false,
          ),
          McpPromptArgument(
            name: 'phraseId',
            description: 'Canonical phrase ID from tunner://catalog/phrases.',
            required: false,
          ),
        ],
        builder: (args) async {
          final tradition = args['tradition'] ?? 'Maqam Bayati';
          final instrumentId = args['instrumentId'] ?? 'sitar';
          final phraseId = args['phraseId'] ?? 'maqam_bayati_stanza';
          return McpPromptResult(
            description: 'Microtonal ethnomusicology synthesis lab workflow.',
            messages: [
              McpPromptMessage.user(
                'Prepare a microtonal ethnomusicology demonstration for "$tradition" using instrument "$instrumentId" and phrase "$phraseId". '
                'Step 1: Read tunner://catalog/detuning-presets and tunner://catalog/phrases. '
                'Step 2: Call tunner_calculate_microtonal_frequency for the key scale degrees to verify cent deviations. '
                'Step 3: Render a WAV demonstration with tunner_synthesize_instrument_phrase using the matching detuningPresetId.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_timbral_identification_diagnostic',
        description:
            'Classifies an acoustic instrument from spectral metrics and provides tessitura, tuning, and transposition guidance.',
        arguments: const [
          McpPromptArgument(
            name: 'fundamentalHz',
            description: 'Measured fundamental frequency in Hz.',
            required: false,
          ),
          McpPromptArgument(
            name: 'context',
            description: 'Optional recording context or acoustic notes.',
            required: false,
          ),
        ],
        builder: (args) async {
          final fundamentalHz = args['fundamentalHz'] ?? '440.0';
          final context = args['context'] ?? 'studio solo take';
          return McpPromptResult(
            description:
                'Timbral instrument identification diagnostic workflow.',
            messages: [
              McpPromptMessage.user(
                'Identify the instrument recorded in "$context" (f0 = $fundamentalHz Hz). '
                'Step 1: Call tunner_detect_instrument_from_signature with the measured fundamental, clarity, overtone amplitudes, and spectral centroid. '
                'Step 2: Call tunner_get_instrument_detail for the top candidate to retrieve its full acoustic range, transposition, and standard tuning. '
                'Step 3: Summarize the diagnostic confidence, expected tessitura, and recommended concert pitch setup.',
              ),
            ],
          );
        },
      ),
    );
  }
}
