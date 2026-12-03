import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'vault_recorder_context.dart';
import 'vault_recorder_handlers.dart';

class VaultRecorderMcpResourcesPrompts {
  final VaultRecorderMcpContext ctx;
  final VaultRecorderMcpHandlers handlers;

  const VaultRecorderMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://vault/assets',
        name: 'Media Vault Assets Catalog',
        description:
            'Indexed media assets in the Multimedia Vault (metadata only, without rawBytesBase64).',
        mimeType: 'application/json',
        reader: () async {
          final assets = ctx.facade.mediaVaultController.assets;
          return McpResourceContent.json(
            uri: 'tunner://vault/assets',
            data: {
              'count': assets.length,
              'assets': assets
                  .map((a) => a.toMetadataJson(includeRawBytes: false))
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://vault/timeline',
        name: 'Media Vault Multi-Track Timeline',
        description:
            'Current multi-track timeline arrangement including tracks, clips, mute/solo state, beatgrid, and total duration.',
        mimeType: 'application/json',
        reader: () async {
          final project = ctx.facade.mediaVaultController.project;
          return McpResourceContent.json(
            uri: 'tunner://vault/timeline',
            data: {
              ...project.toJson(),
              'totalDurationMs': project.totalDurationMs,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://recorder/history',
        name: 'Practice Recorder History',
        description:
            'History of analyzed and registered practice recordings with duration and BPM metadata.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://recorder/history',
            data: {
              'count': ctx.recordingsHistory.length,
              'recordings': ctx.recordingsHistory
                  .map((r) => r.toMap())
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://recorder/session',
        name: 'Multi-Track Practice Session',
        description:
            'Active multi-track practice session with analyzed takes, pitch deviation averages, spectral centroids, and A/B selection.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://recorder/session',
            data: handlers.sessionSummaryToJson(ctx.session),
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'vault_arrange_and_export_mix',
        description:
            'Inspects Media Vault assets, arranges harmonically compatible clips on the timeline without collisions, and exports WAV mixdown and CUE sheet.',
        arguments: const [
          McpPromptArgument(
            name: 'arrangement_goal',
            description: 'Target arrangement structure or mood.',
            required: true,
          ),
          McpPromptArgument(
            name: 'output_prefix',
            description:
                'Optional workspace filename prefix for exports (default vault_mix).',
          ),
        ],
        builder: (args) async {
          final goal = args['arrangement_goal']!;
          final prefix = (args['output_prefix']?.trim().isNotEmpty ?? false)
              ? args['output_prefix']!.trim()
              : 'vault_mix';
          return McpPromptResult(
            description:
                'Guided workflow for Media Vault timeline arrangement and export.',
            messages: [
              McpPromptMessage.user(
                'Arrange and export a multi-track timeline for: $goal. '
                'Step 1: Read tunner://vault/assets and tunner://vault/timeline. '
                'Step 2: Select harmonically compatible assets by camelotKey and BPM, then place clips using tunner_vault_place_clip. '
                'Step 3: Configure track mute/solo states with tunner_vault_set_track_state if needed. '
                'Step 4: Export both wavMixdown to "${prefix}_mixdown.wav" and cueSheet to "$prefix.cue" using tunner_vault_export_timeline.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'practice_take_diagnostic_coach',
        description:
            'Analyzes two student WAV takes offline, runs spectral and intonation comparison, and produces a technical practice correction plan.',
        arguments: const [
          McpPromptArgument(
            name: 'take_a_path',
            description: 'Workspace WAV path for baseline Take A.',
            required: true,
          ),
          McpPromptArgument(
            name: 'take_b_path',
            description: 'Workspace WAV path for follow-up Take B.',
            required: true,
          ),
          McpPromptArgument(
            name: 'instrument',
            description: 'Optional instrument or vocal register context.',
          ),
        ],
        builder: (args) async {
          final takeAPath = args['take_a_path']!;
          final takeBPath = args['take_b_path']!;
          final instrument = args['instrument'];
          final instClause = instrument != null && instrument.trim().isNotEmpty
              ? ' for $instrument'
              : '';
          return McpPromptResult(
            description:
                'Guided workflow for offline practice take acoustic coaching.',
            messages: [
              McpPromptMessage.user(
                'Evaluate two practice takes$instClause: "$takeAPath" (Take A) and "$takeBPath" (Take B). '
                'Step 1: Analyze both WAV files using tunner_recorder_analyze_wav_take with add_to_session=true. '
                'Step 2: Call tunner_recorder_compare_takes on the resulting take IDs. '
                'Step 3: Draft an objective technical improvement plan grounded in pitchStabilityDelta, inTunePercentageA/B, and centroidDeltaHz.',
              ),
            ],
          );
        },
      ),
    );
  }
}
