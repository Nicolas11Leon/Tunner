import '../../../features/metronome/domain/tempo_entity.dart';
import '../../../features/vocal_autotune/domain/autotune_config_entity.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'autotune_metronome_context.dart';

class AutotuneMetronomeMcpResourcesPrompts {
  final AutotuneMetronomeMcpContext ctx;

  const AutotuneMetronomeMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://vocal-autotune/scales',
        name: 'Vocal AutoTune Musical Scales',
        description:
            'Catalog of the 7 musical scales supported by VocalScaleType and their semitone intervals.',
        mimeType: 'application/json',
        reader: () async {
          final scales = VocalScaleType.values
              .map(
                (s) => {
                  'id': s.name,
                  'displayName': s.displayName,
                  'intervals': s.intervals,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://vocal-autotune/scales',
            data: {'count': scales.length, 'scales': scales},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://vocal-autotune/presets',
        name: 'Vocal AutoTune Presets',
        description:
            'Canonical AutoTuneConfigEntity presets (naturalStudio, smoothPop, hardTuneUrban, vocalDoubler).',
        mimeType: 'application/json',
        reader: () async {
          final presets = [
            {
              'id': 'naturalStudio',
              'config': AutoTuneConfigEntity.naturalStudio().toJson(),
            },
            {
              'id': 'smoothPop',
              'config': AutoTuneConfigEntity.smoothPop().toJson(),
            },
            {
              'id': 'hardTuneUrban',
              'config': AutoTuneConfigEntity.hardTuneUrban().toJson(),
            },
            {
              'id': 'vocalDoubler',
              'config': AutoTuneConfigEntity.vocalDoubler().toJson(),
            },
          ];
          return McpResourceContent.json(
            uri: 'tunner://vocal-autotune/presets',
            data: {'count': presets.length, 'presets': presets},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://metronome/tempo-marks',
        name: 'Italian Tempo Marks Catalog',
        description:
            'Canonical catalog of the 8 standard Italian tempo markings (Larghissimo to Prestissimo) with BPM ranges.',
        mimeType: 'application/json',
        reader: () async {
          final marks = TempoMark.standardMarks
              .map((m) => m.toJson())
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://metronome/tempo-marks',
            data: {'count': marks.length, 'marks': marks},
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'vocal_take_postproduction_pipeline',
        description:
            'Guided vocal post-production pipeline: pitch audit, preset selection, autonomous TD-PSOLA autotune rendering, and voice-to-score transcription.',
        arguments: const [
          McpPromptArgument(
            name: 'inputWavPath',
            description: 'Workspace-relative path to the raw vocal WAV take.',
            required: true,
          ),
          McpPromptArgument(
            name: 'scaleRoot',
            description: 'Chromatic tonic index 0..11 (default 0 = Do/C).',
            required: false,
          ),
          McpPromptArgument(
            name: 'scaleType',
            description: 'Target VocalScaleType (default major).',
            required: false,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Target transcription tempo in BPM (default 120).',
            required: false,
          ),
        ],
        builder: (args) async {
          final inputPath = args['inputWavPath']!;
          final scaleRoot = args['scaleRoot'] ?? '0';
          final scaleType = args['scaleType'] ?? 'major';
          final bpm = args['bpm'] ?? '120';
          return McpPromptResult(
            description:
                'Vocal take post-production and transcription workflow.',
            messages: [
              McpPromptMessage.user(
                'Process the vocal take at "$inputPath" in scaleRoot=$scaleRoot, '
                'scaleType="$scaleType", bpm=$bpm:\n'
                '1. Read `tunner://vocal-autotune/scales` and `tunner://vocal-autotune/presets`.\n'
                '2. Inspect raw intonation with `tunner_detect_pitch_wav`.\n'
                '3. Run `tunner_vocal_autotune_wav` with formant preservation enabled.\n'
                '4. Transcribe the corrected WAV to sheet music via `tunner_vocal_wav_to_score`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'build_rehearsal_click_track',
        description:
            'Guided workflow to calibrate tempo via tap-tempo analysis, inspect Italian tempo markings, and render a rehearsal click-track WAV.',
        arguments: const [
          McpPromptArgument(
            name: 'bpm',
            description: 'Target BPM if already known (default 108).',
            required: false,
          ),
          McpPromptArgument(
            name: 'meter',
            description:
                'Time signature such as 3/4, 4/4, or 6/8 (default 4/4).',
            required: false,
          ),
          McpPromptArgument(
            name: 'bars',
            description: 'Number of rehearsal bars (default 8).',
            required: false,
          ),
        ],
        builder: (args) async {
          final bpm = args['bpm'] ?? '108';
          final meter = args['meter'] ?? '4/4';
          final bars = args['bars'] ?? '8';
          return McpPromptResult(
            description: 'Rehearsal click-track generation workflow.',
            messages: [
              McpPromptMessage.user(
                'Build a rehearsal click track at $bpm BPM in $meter for $bars bars:\n'
                '1. If tap timestamps are provided, analyze them with `tunner_metronome_analyze_tap_tempo`.\n'
                '2. Read `tunner://metronome/tempo-marks` to confirm the Italian tempo marking.\n'
                '3. Render the WAV click track with `tunner_metronome_generate_click_wav` '
                'including 1 count-in bar.',
              ),
            ],
          );
        },
      ),
    );
  }
}
