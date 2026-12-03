import '../../../features/drone/domain/drone_timbre.dart';
import '../../../features/drone/domain/harmonic_drone_config.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'synth_drone_context.dart';

class SynthDroneMcpResourcesPrompts {
  final SynthDroneMcpContext ctx;

  const SynthDroneMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://synth/soundfonts/active',
        name: 'Active SoundFont2 Bank',
        description:
            'Metadata of the currently loaded SoundFont2 (.sf2) bank and its available GM presets.',
        mimeType: 'application/json',
        reader: () async {
          final sf = ctx.soundFontService.activeSoundFont;
          final presets = sf.presets
              .map(
                (p) => {
                  'name': p.name,
                  'patch': p.patch,
                  'bank': p.bank,
                  'zoneCount': p.zones.length,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://synth/soundfonts/active',
            data: {
              'soundFontName': sf.soundFontName,
              'activePatch': ctx.soundFontService.activePatch,
              'presetCount': sf.presets.length,
              'instrumentCount': sf.instruments.length,
              'sampleCount': sf.sampleHeaders.length,
              'presets': presets,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://synth/polyphonic/state',
        name: 'Polyphonic Voice Pool State',
        description:
            'Current configuration and active voice telemetry of the PolyphonicVoicePool engine.',
        mimeType: 'application/json',
        reader: () async {
          final pool = ctx.voicePool;
          return McpResourceContent.json(
            uri: 'tunner://synth/polyphonic/state',
            data: {
              'maxPolyphony': pool.maxPolyphony,
              'activeVoiceCount': pool.activeVoiceCount,
              'waveform': pool.waveform.name,
              'pulseWidth': pool.pulseWidth,
              'masterGain': pool.masterGain,
              'sampleRate': pool.sampleRate.round(),
              'adsr': {
                'attackSeconds': pool.attackSeconds,
                'decaySeconds': pool.decaySeconds,
                'sustainLevel': pool.sustainLevel,
                'releaseSeconds': pool.releaseSeconds,
              },
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://drone/timbres',
        name: 'Harmonic Drone Timbres Catalog',
        description:
            'Available procedural timbres for harmonic pedal drone synthesis.',
        mimeType: 'application/json',
        reader: () async {
          final timbres = DroneTimbre.values
              .map(
                (t) => {
                  'id': t.name,
                  'displayName': t.displayName,
                  'description': t.description,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://drone/timbres',
            data: {'count': timbres.length, 'timbres': timbres},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://drone/config/default',
        name: 'Default Harmonic Drone Configuration',
        description:
            'Canonical default HarmonicDroneConfig and its calculated frequencies at A4=440 Hz.',
        mimeType: 'application/json',
        reader: () async {
          const config = HarmonicDroneConfig();
          final freqs = ctx.droneSynthesizer.calculateFrequencies(
            config: config,
            a4Ref: 440.0,
          );
          return McpResourceContent.json(
            uri: 'tunner://drone/config/default',
            data: {
              ...config.toJson(),
              'rootDisplayName': config.rootDisplayName,
              'fifthDisplayName': config.fifthDisplayName,
              'octaveDisplayName': config.octaveDisplayName,
              'rootMidiNumber': config.rootMidiNumber,
              'frequenciesHz': freqs,
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'compose_and_render_practice_backing',
        description:
            'Guided workflow to configure a score, synthesize a reference harmonic drone in a target temperament, and export stems + master WAV + MIDI.',
        arguments: const [
          McpPromptArgument(
            name: 'key',
            description: 'Target musical key or tonic (e.g., C, D, La).',
            required: false,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Practice tempo in BPM (default 100).',
            required: false,
          ),
          McpPromptArgument(
            name: 'temperamentId',
            description: 'Historical temperament identifier (default equal).',
            required: false,
          ),
        ],
        builder: (args) async {
          final key = args['key'] ?? 'C';
          final bpm = args['bpm'] ?? '100';
          final temperamentId = args['temperamentId'] ?? 'equal';
          return McpPromptResult(
            description:
                'Practice backing track synthesis and stem export workflow.',
            messages: [
              McpPromptMessage.user(
                'Prepare a complete practice backing package in key $key at $bpm BPM '
                'using temperament "$temperamentId".\n'
                '1. Read `tunner://drone/timbres` and `tunner://drone/config/default`.\n'
                '2. Generate a seamless reference drone with `tunner_drone_generate_wav`.\n'
                '3. Render the active score or custom notes with `tunner_synth_score_wav`.\n'
                '4. Export individual stems, stereo master mixdown, and SMF MIDI using '
                '`tunner_export_stems_and_midi`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'audition_soundfont_instrument_range',
        description:
            'Guided workflow to load an external .sf2 SoundFont bank, inspect presets, and render audition notes across octaves.',
        arguments: const [
          McpPromptArgument(
            name: 'sf2FilePath',
            description: 'Workspace-relative path to the .sf2 SoundFont file.',
            required: true,
          ),
          McpPromptArgument(
            name: 'patch',
            description: 'Optional GM patch number (0..127) to audition.',
            required: false,
          ),
        ],
        builder: (args) async {
          final sf2Path = args['sf2FilePath']!;
          final patch = args['patch'] ?? '0';
          return McpPromptResult(
            description: 'SoundFont2 bank audition workflow.',
            messages: [
              McpPromptMessage.user(
                'Audition SoundFont2 bank at "$sf2Path" (target patch $patch):\n'
                '1. Call `tunner_sf2_load_bank` with `sf2FilePath: "$sf2Path"`.\n'
                '2. Read `tunner://synth/soundfonts/active` to verify presets and zone counts.\n'
                '3. Call `tunner_sf2_render_note` for MIDI notes 48 (C3), 60 (C4), and 72 (C5) '
                'with patch $patch to inspect pitch interpolation and envelope behavior.',
              ),
            ],
          );
        },
      ),
    );
  }
}
