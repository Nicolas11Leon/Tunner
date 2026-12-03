import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'core_audio_context.dart';
import 'core_audio_handlers.dart';

class CoreAudioMcpResourcesPrompts {
  final CoreAudioMcpContext ctx;
  final CoreAudioMcpHandlers handlers;

  const CoreAudioMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://audio/matrix',
        name: 'Audio Device Matrix',
        description:
            'Hardware audio matrix configuration, 3-band EQ, master compressor, gains, channel routings, and master capture state.',
        mimeType: 'application/json',
        reader: () async {
          final m = ctx.matrixService.matrix;
          final payload = <String, dynamic>{
            ...m.toJson(),
            'latencyMs': m.estimatedBufferLatencyMs,
            'effectiveMasterGain': m.effectiveMasterGain,
            'masterGainDb': m.masterGainDb,
            'availableInputs': m.availableInputs
                .map((d) => d.toJson())
                .toList(growable: false),
            'availableOutputs': m.availableOutputs
                .map((d) => d.toJson())
                .toList(growable: false),
          };
          return McpResourceContent.json(
            uri: 'tunner://audio/matrix',
            data: payload,
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://audio/clock',
        name: 'Studio Master Clock',
        description:
            'Real-time state of the unified Studio Master Clock and global transport.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.json(
          uri: 'tunner://audio/clock',
          data: handlers.clockSnapshot(),
        ),
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://audio/meters',
        name: 'Master Stereo Meters',
        description:
            'Latest stereo RMS, peak dBFS, clipping indicator, and dynamics gain reduction telemetry.',
        mimeType: 'application/json',
        reader: () async {
          final meter = ctx.matrixService.masterMeterData;
          final gainReduction = meter.gainReductionDb != 0.0
              ? meter.gainReductionDb
              : ctx.matrixService.dynamicsProcessor.currentGainReductionDb;
          return McpResourceContent.json(
            uri: 'tunner://audio/meters',
            data: {
              'leftRms': meter.leftRms,
              'rightRms': meter.rightRms,
              'leftPeakDb': meter.leftPeakDb,
              'rightPeakDb': meter.rightPeakDb,
              'isClipping': meter.isClipping,
              'gainReductionDb': gainReduction,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://audio/dsp/status',
        name: 'DSP Bridge & Effects Status',
        description:
            'Native FFI/SIMD DSP bridge availability, latest benchmark telemetry, Schroeder reverb, and 3D binaural panner parameters.',
        mimeType: 'application/json',
        reader: () async {
          final bridge = ctx.dspChain.bridge;
          final rev = ctx.reverbEngine;
          final bin = ctx.binauralEngine;
          final bench = ctx.lastBenchmark;
          return McpResourceContent.json(
            uri: 'tunner://audio/dsp/status',
            data: {
              'isNativeAvailable': bridge.isNativeAvailable,
              'engineName': bridge.engineName,
              'lastBenchmark': bench == null
                  ? null
                  : {
                      'engineName': bench.engineName,
                      'isNative': bench.isNative,
                      'iterations': bench.iterations,
                      'blockSize': bench.blockSize,
                      'elapsedMicroseconds': bench.elapsedMicroseconds,
                      'throughputMegaSamplesPerSec':
                          bench.throughputMegaSamplesPerSec,
                    },
              'reverb': {
                'sampleRate': rev.sampleRate,
                'roomSize': rev.roomSize,
                'damping': rev.damping,
                'wetMix': rev.wetMix,
                'dryMix': rev.dryMix,
                'width': rev.width,
              },
              'binaural': {
                'sampleRate': bin.sampleRate,
                'azimuthDegrees': bin.coordinates.azimuthDegrees,
                'elevationDegrees': bin.coordinates.elevationDegrees,
                'distanceMeters': bin.coordinates.distanceMeters,
                'itdMs': bin.itdMs,
                'distanceGain': bin.distanceGain,
              },
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://channels/patchbay',
        name: 'Modular Channel Patchbay',
        description:
            'Complete topology of channel buses, registered modular plugs, active connections, and compiled DSP opcode sequence.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.json(
          uri: 'tunner://channels/patchbay',
          data: handlers.patchbaySnapshot(),
        ),
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_mastering_chain_setup',
        description:
            'Guides the agent to inspect audio matrix and stereo meters, diagnose clipping/headroom, and configure 3-band EQ and dynamics compression for a target genre.',
        arguments: const [
          McpPromptArgument(
            name: 'targetGenre',
            description:
                'Target musical profile (e.g., vocal_academic, club_mix, acoustic_chamber).',
            required: false,
          ),
        ],
        builder: (args) async {
          final genre = args['targetGenre']?.trim().isNotEmpty == true
              ? args['targetGenre']!.trim()
              : 'balanced_studio';
          return McpPromptResult(
            description: 'Mastering chain calibration workflow for $genre.',
            messages: [
              McpPromptMessage.user(
                'Inspect resources tunner://audio/matrix and tunner://audio/meters to audit current master gain, EQ, compressor, and clipping state. '
                'Then configure a clean mastering chain for target genre "$genre" using tunner_audio_configure_eq, tunner_audio_configure_compressor, and tunner_audio_set_master_gain while keeping peak levels below -0.1 dBFS.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_patchbay_routing_wizard',
        description:
            'Guides the agent to inspect tunner://channels/patchbay and construct a loop-free routing topology between Score, DJ, and Modular Rack buses.',
        arguments: const [
          McpPromptArgument(
            name: 'goal',
            description:
                'Routing objective (e.g., sync_dj_and_score, vocal_monitoring).',
            required: false,
          ),
        ],
        builder: (args) async {
          final goal = args['goal']?.trim().isNotEmpty == true
              ? args['goal']!.trim()
              : 'sync_score_dj_and_rack';
          return McpPromptResult(
            description: 'Modular patchbay routing workflow for $goal.',
            messages: [
              McpPromptMessage.user(
                'Read tunner://channels/patchbay to inspect existing channel buses, plugs, and compiled DSP opcodes. '
                'Design and apply a loop-free routing topology for goal "$goal" using tunner_patchbay_manage_channel, tunner_patchbay_connect_plug, and tunner_patchbay_publish_params.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_audio_diagnostics_and_latency_audit',
        description:
            'Runs DSP throughput benchmarks and inspects buffer latency and native FFI availability to emit technical audio recommendations.',
        builder: (args) async {
          return const McpPromptResult(
            description: 'Audio engine latency and SIMD/FFI diagnostics audit.',
            messages: [
              McpPromptMessage.user(
                'Execute tunner_dsp_benchmark, read tunner://audio/dsp/status and tunner://audio/matrix, and produce a concise technical audit covering buffer size, theoretical latency in milliseconds (sub-10ms target), and native libtunner_dsp SIMD availability.',
              ),
            ],
          );
        },
      ),
    );
  }
}
