import 'dart:io';
import '../../../core/audio/infrastructure/memory_studio_master_capture_service.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'core_audio_context.dart';
import 'core_audio_handlers.dart';

class CoreAudioMcpTools1 {
  final CoreAudioMcpContext ctx;
  final CoreAudioMcpHandlers handlers;

  const CoreAudioMcpTools1(this.ctx, this.handlers);

  void registerToolsPart1(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_set_master_gain',
        description:
            'Sets the master bus gain in linear scale (0.0..1.5) or decibels (-60.0..3.5).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'gainLinear': {'type': 'number', 'minimum': 0.0, 'maximum': 1.5},
            'gainDb': {'type': 'number', 'minimum': -60.0, 'maximum': 3.5},
          },
        },
        handler: (args) async {
          final gainLinear = CoreAudioMcpContext.optionalDouble(
            args,
            'gainLinear',
          );
          final gainDb = CoreAudioMcpContext.optionalDouble(args, 'gainDb');
          if (gainLinear == null && gainDb == null) {
            throw const McpException.invalidParams(
              'Provide either "gainLinear" or "gainDb".',
            );
          }
          if (gainLinear != null) {
            CoreAudioMcpContext.requireRange(
              gainLinear,
              0.0,
              1.5,
              'gainLinear',
            );
            ctx.matrixService.setMasterGain(gainLinear);
          } else if (gainDb != null) {
            CoreAudioMcpContext.requireRange(gainDb, -60.0, 3.5, 'gainDb');
            ctx.matrixService.setMasterGainDb(gainDb);
          }

          final m = ctx.matrixService.matrix;
          final data = {
            'masterGain': m.masterGain,
            'effectiveMasterGain': m.effectiveMasterGain,
            'masterGainDb': m.masterGainDb,
          };
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_toggle_master_control',
        description:
            'Toggles a master hardware console switch: mute, dim, mono, eq_bypass, or comp_bypass.',
        inputSchema: {
          'type': 'object',
          'required': ['control'],
          'properties': {
            'control': {
              'type': 'string',
              'enum': ['mute', 'dim', 'mono', 'eq_bypass', 'comp_bypass'],
            },
          },
        },
        handler: (args) async {
          final control = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'control',
          ).toLowerCase();
          late final bool active;
          switch (control) {
            case 'mute':
              ctx.matrixService.toggleMute();
              active = ctx.matrixService.matrix.isMuted;
            case 'dim':
              ctx.matrixService.toggleDim();
              active = ctx.matrixService.matrix.isDimmed;
            case 'mono':
              ctx.matrixService.toggleMono();
              active = ctx.matrixService.matrix.isMono;
            case 'eq_bypass':
              ctx.matrixService.toggleEqBypass();
              active = ctx.matrixService.matrix.isEqBypassed;
            case 'comp_bypass':
              ctx.matrixService.toggleCompBypass();
              active = ctx.matrixService.matrix.isCompBypassed;
            default:
              throw McpException.invalidParams(
                'Unsupported control "$control". Expected mute, dim, mono, eq_bypass, or comp_bypass.',
              );
          }

          final data = {'control': control, 'active': active};
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_configure_eq',
        description:
            'Configures the 3-band master equalizer gains in dB (-12.0..12.0).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'lowDb': {'type': 'number', 'minimum': -12.0, 'maximum': 12.0},
            'midDb': {'type': 'number', 'minimum': -12.0, 'maximum': 12.0},
            'highDb': {'type': 'number', 'minimum': -12.0, 'maximum': 12.0},
          },
        },
        handler: (args) async {
          final lowDb = CoreAudioMcpContext.optionalDouble(args, 'lowDb');
          final midDb = CoreAudioMcpContext.optionalDouble(args, 'midDb');
          final highDb = CoreAudioMcpContext.optionalDouble(args, 'highDb');
          if (lowDb == null && midDb == null && highDb == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "lowDb", "midDb", or "highDb".',
            );
          }
          if (lowDb != null) {
            CoreAudioMcpContext.requireRange(lowDb, -12.0, 12.0, 'lowDb');
            ctx.matrixService.setEqLow(lowDb);
          }
          if (midDb != null) {
            CoreAudioMcpContext.requireRange(midDb, -12.0, 12.0, 'midDb');
            ctx.matrixService.setEqMid(midDb);
          }
          if (highDb != null) {
            CoreAudioMcpContext.requireRange(highDb, -12.0, 12.0, 'highDb');
            ctx.matrixService.setEqHigh(highDb);
          }

          final m = ctx.matrixService.matrix;
          final data = {
            'eqLowDb': m.eqLowDb,
            'eqMidDb': m.eqMidDb,
            'eqHighDb': m.eqHighDb,
            'isEqBypassed': m.isEqBypassed,
          };
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_configure_compressor',
        description:
            'Configures master bus dynamics compressor threshold (-30.0..0.0 dB) and ratio (1.0..20.0).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'thresholdDb': {'type': 'number', 'minimum': -30.0, 'maximum': 0.0},
            'ratio': {'type': 'number', 'minimum': 1.0, 'maximum': 20.0},
          },
        },
        handler: (args) async {
          final thresholdDb = CoreAudioMcpContext.optionalDouble(
            args,
            'thresholdDb',
          );
          final ratio = CoreAudioMcpContext.optionalDouble(args, 'ratio');
          if (thresholdDb == null && ratio == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "thresholdDb" or "ratio".',
            );
          }
          if (thresholdDb != null) {
            CoreAudioMcpContext.requireRange(
              thresholdDb,
              -30.0,
              0.0,
              'thresholdDb',
            );
            ctx.matrixService.setCompThreshold(thresholdDb);
          }
          if (ratio != null) {
            CoreAudioMcpContext.requireRange(ratio, 1.0, 20.0, 'ratio');
            ctx.matrixService.setCompRatio(ratio);
          }

          final m = ctx.matrixService.matrix;
          final data = {
            'compThresholdDb': m.compThresholdDb,
            'compRatio': m.compRatio,
            'isCompBypassed': m.isCompBypassed,
          };
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_select_device',
        description: 'Selects an active audio input or output hardware device.',
        inputSchema: {
          'type': 'object',
          'required': ['direction', 'deviceId'],
          'properties': {
            'direction': {
              'type': 'string',
              'enum': ['input', 'output'],
            },
            'deviceId': {'type': 'string'},
          },
        },
        handler: (args) async {
          final direction = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'direction',
          ).toLowerCase();
          final deviceId = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'deviceId',
          );

          if (direction == 'input') {
            try {
              await ctx.matrixService.selectInputDevice(deviceId);
            } on ArgumentError catch (e) {
              return McpToolResult.error(
                e.message?.toString() ??
                    'Audio input device "$deviceId" not found.',
                details: {
                  'direction': direction,
                  'deviceId': deviceId,
                  'availableDeviceIds': ctx.matrixService.matrix.availableInputs
                      .map((d) => d.id)
                      .toList(growable: false),
                },
              );
            } on StateError catch (e) {
              return McpToolResult.error(
                e.message,
                details: {'direction': direction, 'deviceId': deviceId},
              );
            }
          } else if (direction == 'output') {
            try {
              await ctx.matrixService.selectOutputDevice(deviceId);
            } on ArgumentError catch (e) {
              return McpToolResult.error(
                e.message?.toString() ??
                    'Audio output device "$deviceId" not found.',
                details: {
                  'direction': direction,
                  'deviceId': deviceId,
                  'availableDeviceIds': ctx
                      .matrixService
                      .matrix
                      .availableOutputs
                      .map((d) => d.id)
                      .toList(growable: false),
                },
              );
            } on StateError catch (e) {
              return McpToolResult.error(
                e.message,
                details: {'direction': direction, 'deviceId': deviceId},
              );
            }
          } else {
            throw McpException.invalidParams(
              'Invalid direction "$direction". Expected "input" or "output".',
            );
          }

          final activeDevice = direction == 'input'
              ? ctx.matrixService.matrix.activeInputDevice.toJson()
              : ctx.matrixService.matrix.activeOutputDevice.toJson();
          final data = {'direction': direction, 'activeDevice': activeDevice};
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_set_buffer_size',
        description:
            'Sets the audio buffer size in samples (128, 256, 512, or 1024) and returns resulting theoretical latency.',
        inputSchema: {
          'type': 'object',
          'required': ['bufferSize'],
          'properties': {
            'bufferSize': {
              'type': 'integer',
              'enum': [128, 256, 512, 1024],
            },
          },
        },
        handler: (args) async {
          final bufferSize = CoreAudioMcpContext.requireInt(args, 'bufferSize');
          const allowed = {128, 256, 512, 1024};
          if (!allowed.contains(bufferSize)) {
            throw McpException.invalidParams(
              'Invalid bufferSize $bufferSize. Allowed values: 128, 256, 512, 1024.',
            );
          }
          ctx.matrixService.setBufferSize(bufferSize);
          final m = ctx.matrixService.matrix;
          final data = {
            'bufferSize': m.bufferSize,
            'sampleRate': m.sampleRate,
            'latencyMs': m.estimatedBufferLatencyMs,
          };
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_route_channel',
        description:
            'Routes a logical audio channel to a destination bus (master, cue, or mute).',
        inputSchema: {
          'type': 'object',
          'required': ['channelId', 'destinationBus'],
          'properties': {
            'channelId': {'type': 'string'},
            'destinationBus': {
              'type': 'string',
              'enum': ['master', 'cue', 'mute'],
            },
          },
        },
        handler: (args) async {
          final channelId = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'channelId',
          );
          final destinationBus = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'destinationBus',
          ).toLowerCase();
          const allowed = {'master', 'cue', 'mute'};
          if (!allowed.contains(destinationBus)) {
            throw McpException.invalidParams(
              'Invalid destinationBus "$destinationBus". Expected master, cue, or mute.',
            );
          }
          ctx.matrixService.setChannelRouting(channelId, destinationBus);
          final data = {
            'channelId': channelId,
            'destinationBus': destinationBus,
          };
          ctx.facade.emitIpcEvent('audio.matrix.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_audio_master_capture',
        description:
            'Starts or stops master bus audio capture to a WAV destination inside the workspace sandbox.',
        inputSchema: {
          'type': 'object',
          'required': ['action'],
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['start', 'stop'],
            },
            'destinationPath': {'type': 'string'},
          },
        },
        handler: (args) async {
          final action = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'action',
          ).toLowerCase();
          final isHeadlessMemoryCapture =
              ctx.matrixService.captureService
                  is MemoryStudioMasterCaptureService;
          if (action == 'start') {
            final rawDest = CoreAudioMcpContext.requireNonEmptyString(
              args,
              'destinationPath',
            );
            final safeDest = ctx.facade.pathGuard.resolvePath(rawDest);
            if (isHeadlessMemoryCapture) {
              return McpToolResult.error(
                'Master audio capture is not available in headless mode: no live hardware audio stream or disk capture backend is active.',
                details: {'headless': true, 'action': action},
              );
            }
            await ctx.matrixService.startMasterRecording(safeDest);
            final data = {
              'isMasterRecording': ctx.matrixService.matrix.isMasterRecording,
              'filePath': safeDest,
            };
            ctx.facade.emitIpcEvent('audio.matrix.updated', data);
            return McpToolResult.json(data);
          } else if (action == 'stop') {
            if (isHeadlessMemoryCapture) {
              return McpToolResult.error(
                'Master audio capture is not available in headless mode: no live hardware audio stream or disk capture backend is active.',
                details: {'headless': true, 'action': action},
              );
            }
            final filePath = await ctx.matrixService.stopMasterRecording();
            if (filePath == null || !File(filePath).existsSync()) {
              return McpToolResult.error(
                'Master audio capture stopped without producing a WAV file on disk.',
                details: {
                  'isMasterRecording':
                      ctx.matrixService.matrix.isMasterRecording,
                  'action': action,
                },
              );
            }
            final data = {
              'isMasterRecording': ctx.matrixService.matrix.isMasterRecording,
              'filePath': filePath,
            };
            ctx.facade.emitIpcEvent('audio.matrix.updated', data);
            return McpToolResult.json(data);
          } else {
            throw McpException.invalidParams(
              'Invalid action "$action". Expected "start" or "stop".',
            );
          }
        },
      ),
    );
  }
}
