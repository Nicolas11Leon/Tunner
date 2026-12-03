import '../../../features/dj_console/domain/dj_hardware_catalog.dart';
import '../../../features/dj_console/domain/dj_harmonic_camelot_engine.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'dj_mixer_context.dart';
import 'dj_mixer_handlers.dart';

class DjMixerMcpResourcesPrompts {
  final DjMixerMcpContext ctx;
  final DjMixerMcpHandlers handlers;

  const DjMixerMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://dj/state',
        name: 'DJ Console Live Headless State',
        description:
            'Complete state of Decks A and B, crossfader, EQ, FX, 4-Stems, loops, hot cues, Camelot compatibility, and Smart Automix.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://dj/state',
            data: ctx.facade.djController.toJson(),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://dj/camelot-wheel',
        name: 'Camelot Harmonic Wheel Table',
        description:
            'Canonical 24-key Camelot Wheel (1A-12B) and harmonic compatibility classifications.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://dj/camelot-wheel',
            data: {
              'keys': DjHarmonicCamelotEngine.wheel
                  .map((k) => k.toJson())
                  .toList(growable: false),
              'compatibilityRules': CamelotCompatibility.values
                  .map((c) => {'id': c.name, 'label': c.label})
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://dj/hardware-skins',
        name: 'DJ Hardware Controller Skins Catalog',
        description:
            'Catalog of built-in and custom vector DJ hardware controller skins.',
        mimeType: 'application/json',
        reader: () async {
          final skins = DjHardwareCatalog.allSkins();
          return McpResourceContent.json(
            uri: 'tunner://dj/hardware-skins',
            data: {
              'count': skins.length,
              'skins': skins
                  .map(
                    (s) => {
                      'id': s.id,
                      'name': s.name,
                      'manufacturer': s.manufacturer,
                      'aspectRatio': s.aspectRatio,
                      'zonesCount': s.zones.length,
                    },
                  )
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://mixer/state',
        name: 'Multi-Track Stem Mixer State',
        description:
            'Current state of the multi-track stem mixer including volume, stereo pan, mute, solo, and effective linear gain per track.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://mixer/state',
            data: handlers.mixerStateToJson(ctx.mixerConsole),
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'dj_harmonic_setlist_planner',
        description:
            'Analyzes a list of WAV tracks and orders them by optimal Camelot Wheel harmonic progression and smooth BPM transitions.',
        arguments: const [
          McpPromptArgument(
            name: 'track_paths',
            description: 'Comma-separated workspace WAV file paths to analyze.',
            required: true,
          ),
          McpPromptArgument(
            name: 'target_bpm',
            description: 'Optional target starting BPM for the setlist.',
          ),
        ],
        builder: (args) async {
          final trackPaths = args['track_paths']!;
          final targetBpm = args['target_bpm'];
          final bpmClause = targetBpm != null && targetBpm.trim().isNotEmpty
              ? ' Anchor the setlist opening near $targetBpm BPM.'
              : '';
          return McpPromptResult(
            description: 'Guided workflow for harmonic DJ setlist planning.',
            messages: [
              McpPromptMessage.user(
                'Plan an optimal harmonic DJ setlist for the following workspace WAV tracks: $trackPaths.$bpmClause '
                'Step 1: Read tunner://dj/camelot-wheel. '
                'Step 2: Call tunner_dj_analyze_track for each file to obtain BPM and Camelot key. '
                'Step 3: Use tunner_dj_check_harmonic_compatibility to order transitions favoring perfectUnison, harmonicStep, relativeSwitch, or energyBoost while keeping BPM jumps within +/-6%. '
                'Step 4: Return the ordered setlist table with transition notes.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'dj_auto_mashup_builder',
        description:
            'Loads an instrumental on Deck A and a vocal track on Deck B, synchronizes BPM and key, isolates acapella stems, and renders a Bass-Swap mashup WAV.',
        arguments: const [
          McpPromptArgument(
            name: 'instrumental_path',
            description:
                'Workspace WAV path for the instrumental backing track (Deck A).',
            required: true,
          ),
          McpPromptArgument(
            name: 'vocal_path',
            description: 'Workspace WAV path for the vocal track (Deck B).',
            required: true,
          ),
          McpPromptArgument(
            name: 'output_path',
            description:
                'Optional output WAV path inside workspace (default mashup_output.wav).',
          ),
        ],
        builder: (args) async {
          final instPath = args['instrumental_path']!;
          final vocalPath = args['vocal_path']!;
          final outPath = (args['output_path']?.trim().isNotEmpty ?? false)
              ? args['output_path']!.trim()
              : 'mashup_output.wav';
          return McpPromptResult(
            description:
                'Guided workflow for automated harmonic DJ mashup creation.',
            messages: [
              McpPromptMessage.user(
                'Build a harmonic mashup combining instrumental "$instPath" and vocal "$vocalPath". '
                'Step 1: Load Deck A with tunner_dj_load_deck (file_path="$instPath") and Deck B with tunner_dj_load_deck (file_path="$vocalPath"). '
                'Step 2: Call tunner_dj_sync_decks on Deck B with sync_bpm=true and sync_key=true. '
                'Step 3: Call tunner_dj_configure_deck_dsp on Deck B with stem_preset="acapella". '
                'Step 4: Render the transition using tunner_dj_render_transition_wav to output_path="$outPath" with enable_bass_swap=true and report the resulting WAV telemetry.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'stem_mixdown_engineer',
        description:
            'Inspects the stem mixer state, configures gain, stereo panning, mute/solo for balanced or Minus-One mixes, and renders the stereo WAV mixdown.',
        arguments: const [
          McpPromptArgument(
            name: 'mix_goal',
            description:
                'Mixing objective (e.g., "Minus-One vocal backing track" or "wide stereo balance").',
            required: true,
          ),
          McpPromptArgument(
            name: 'output_path',
            description: 'Optional destination WAV path inside workspace.',
          ),
        ],
        builder: (args) async {
          final goal = args['mix_goal']!;
          final outPath = (args['output_path']?.trim().isNotEmpty ?? false)
              ? args['output_path']!.trim()
              : 'stem_mixdown.wav';
          return McpPromptResult(
            description:
                'Guided workflow for multi-track stem mixdown engineering.',
            messages: [
              McpPromptMessage.user(
                'Act as a mixing engineer to achieve: $goal. '
                'Step 1: Read tunner://mixer/state to inspect current stems, gains, pan, mute, and solo flags. '
                'Step 2: Adjust channel parameters using tunner_mixer_configure_track. '
                'Step 3: Render the final stereo mixdown to "$outPath" using tunner_mixer_render_stems_wav and verify peakDbfs headroom.',
              ),
            ],
          );
        },
      ),
    );
  }
}
