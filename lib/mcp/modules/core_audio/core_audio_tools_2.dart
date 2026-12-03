import 'dart:io';
import 'dart:typed_data';
import '../../../core/audio/domain/reverb/ir_convolution_processor.dart';
import '../../../core/channels/domain/studio_modular_plug.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'core_audio_context.dart';
import 'core_audio_handlers.dart';

class CoreAudioMcpTools2 {
  final CoreAudioMcpContext ctx;
  final CoreAudioMcpHandlers handlers;

  const CoreAudioMcpTools2(this.ctx, this.handlers);

  void registerToolsPart2(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_clock_control',
        description:
            'Controls the Studio Master Clock transport (play, pause, stop, toggle, tap), BPM (20..300), and time signature meter.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['play', 'pause', 'stop', 'toggle', 'tap'],
            },
            'bpm': {'type': 'number', 'minimum': 20.0, 'maximum': 300.0},
            'numerator': {'type': 'integer', 'minimum': 1, 'maximum': 16},
            'denominator': {'type': 'integer', 'minimum': 1, 'maximum': 16},
          },
        },
        handler: (args) async {
          final action = CoreAudioMcpContext.optionalString(
            args,
            'action',
          )?.toLowerCase();
          final bpm = CoreAudioMcpContext.optionalDouble(args, 'bpm');
          final numerator = CoreAudioMcpContext.optionalInt(args, 'numerator');
          final denominator = CoreAudioMcpContext.optionalInt(
            args,
            'denominator',
          );

          if (action == null &&
              bpm == null &&
              numerator == null &&
              denominator == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "action", "bpm", "numerator", or "denominator".',
            );
          }

          if (bpm != null) {
            CoreAudioMcpContext.requireRange(bpm, 20.0, 300.0, 'bpm');
            ctx.clockService.setBpm(bpm);
          }

          if (numerator != null || denominator != null) {
            final numVal = numerator ?? ctx.clockService.meterNumerator;
            final denVal = denominator ?? ctx.clockService.meterDenominator;
            if (numVal < 1 || numVal > 16) {
              throw McpException.invalidParams(
                'Parameter "numerator" must be between 1 and 16.',
              );
            }
            if (denVal < 1 || denVal > 16) {
              throw McpException.invalidParams(
                'Parameter "denominator" must be between 1 and 16.',
              );
            }
            ctx.clockService.setMeter(numVal, denVal);
          }

          if (action != null) {
            switch (action) {
              case 'play':
                ctx.clockService.startTransport(bpm: bpm);
              case 'pause':
                ctx.clockService.pauseTransport();
              case 'stop':
                ctx.clockService.stopTransport();
              case 'toggle':
                ctx.clockService.togglePlayPause();
              case 'tap':
                ctx.clockService.registerTap();
              default:
                throw McpException.invalidParams(
                  'Invalid clock action "$action". Expected play, pause, stop, toggle, or tap.',
                );
            }
          }

          final data = handlers.clockSnapshot();
          ctx.facade.emitIpcEvent('audio.clock.state', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsp_benchmark',
        description:
            'Runs a deterministic throughput benchmark on the active SIMD/FFI or Pure Dart DSP chain.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'iterations': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 5000,
              'default': 100,
            },
            'blockSize': {
              'type': 'integer',
              'minimum': 128,
              'maximum': 16384,
              'default': 2048,
            },
          },
        },
        handler: (args) async {
          final iterations =
              CoreAudioMcpContext.optionalInt(args, 'iterations') ?? 100;
          final blockSize =
              CoreAudioMcpContext.optionalInt(args, 'blockSize') ?? 2048;
          if (iterations < 1 || iterations > 5000) {
            throw const McpException.invalidParams(
              'Parameter "iterations" must be between 1 and 5000.',
            );
          }
          if (blockSize < 128 || blockSize > 16384) {
            throw const McpException.invalidParams(
              'Parameter "blockSize" must be between 128 and 16384.',
            );
          }

          final result = ctx.dspChain.runBenchmark(
            iterations: iterations,
            blockSize: blockSize,
          );
          ctx.lastBenchmark = result;

          return McpToolResult.json({
            'engineName': result.engineName,
            'isNative': result.isNative,
            'iterations': result.iterations,
            'blockSize': result.blockSize,
            'elapsedMicroseconds': result.elapsedMicroseconds,
            'throughputMegaSamplesPerSec': result.throughputMegaSamplesPerSec,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsp_configure_reverb',
        description:
            'Configures Schroeder-Moorer algorithmic stereo reverb parameters (0.0..1.0).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'roomSize': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'damping': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'wetMix': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'dryMix': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
            'width': {'type': 'number', 'minimum': 0.0, 'maximum': 1.0},
          },
        },
        handler: (args) async {
          final roomSize = CoreAudioMcpContext.optionalDouble(args, 'roomSize');
          final damping = CoreAudioMcpContext.optionalDouble(args, 'damping');
          final wetMix = CoreAudioMcpContext.optionalDouble(args, 'wetMix');
          final dryMix = CoreAudioMcpContext.optionalDouble(args, 'dryMix');
          final width = CoreAudioMcpContext.optionalDouble(args, 'width');

          if (roomSize == null &&
              damping == null &&
              wetMix == null &&
              dryMix == null &&
              width == null) {
            throw const McpException.invalidParams(
              'Provide at least one reverb parameter.',
            );
          }

          final rev = ctx.reverbEngine;
          if (roomSize != null) {
            CoreAudioMcpContext.requireRange(roomSize, 0.0, 1.0, 'roomSize');
            rev.roomSize = roomSize;
          }
          if (damping != null) {
            CoreAudioMcpContext.requireRange(damping, 0.0, 1.0, 'damping');
            rev.damping = damping;
          }
          if (wetMix != null) {
            CoreAudioMcpContext.requireRange(wetMix, 0.0, 1.0, 'wetMix');
            rev.wetMix = wetMix;
          }
          if (dryMix != null) {
            CoreAudioMcpContext.requireRange(dryMix, 0.0, 1.0, 'dryMix');
            rev.dryMix = dryMix;
          }
          if (width != null) {
            CoreAudioMcpContext.requireRange(width, 0.0, 1.0, 'width');
            rev.width = width;
          }

          final data = {
            'sampleRate': rev.sampleRate,
            'roomSize': rev.roomSize,
            'damping': rev.damping,
            'wetMix': rev.wetMix,
            'dryMix': rev.dryMix,
            'width': rev.width,
          };
          ctx.facade.emitIpcEvent('audio.dsp.reverb.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsp_configure_binaural',
        description:
            'Configures 3D Woodworth ITD/ILD binaural spatialization coordinates.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'azimuthDegrees': {
              'type': 'number',
              'minimum': -180.0,
              'maximum': 180.0,
            },
            'elevationDegrees': {
              'type': 'number',
              'minimum': -90.0,
              'maximum': 90.0,
            },
            'distanceMeters': {'type': 'number', 'exclusiveMinimum': 0.0},
          },
        },
        handler: (args) async {
          final azimuth = CoreAudioMcpContext.optionalDouble(
            args,
            'azimuthDegrees',
          );
          final elevation = CoreAudioMcpContext.optionalDouble(
            args,
            'elevationDegrees',
          );
          final distance = CoreAudioMcpContext.optionalDouble(
            args,
            'distanceMeters',
          );

          if (azimuth == null && elevation == null && distance == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "azimuthDegrees", "elevationDegrees", or "distanceMeters".',
            );
          }

          final bin = ctx.binauralEngine;
          if (azimuth != null) {
            CoreAudioMcpContext.requireRange(
              azimuth,
              -180.0,
              180.0,
              'azimuthDegrees',
            );
            bin.setAzimuth(azimuth);
          }
          if (elevation != null) {
            CoreAudioMcpContext.requireRange(
              elevation,
              -90.0,
              90.0,
              'elevationDegrees',
            );
            bin.setElevation(elevation);
          }
          if (distance != null) {
            if (distance <= 0.0 || distance > 1000.0) {
              throw const McpException.invalidParams(
                'Parameter "distanceMeters" must be > 0.0 and <= 1000.0.',
              );
            }
            bin.setDistance(distance);
          }

          final data = {
            'azimuthDegrees': bin.coordinates.azimuthDegrees,
            'elevationDegrees': bin.coordinates.elevationDegrees,
            'distanceMeters': bin.coordinates.distanceMeters,
            'itdMs': bin.itdMs,
            'distanceGain': bin.distanceGain,
          };
          ctx.facade.emitIpcEvent('audio.dsp.binaural.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsp_render_ir_convolution',
        description:
            'Renders offline stereo IR convolution in a background Isolate from a workspace WAV file and either an IR WAV file or synthetic RT60.',
        inputSchema: {
          'type': 'object',
          'required': ['inputWavPath', 'outputWavPath'],
          'properties': {
            'inputWavPath': {'type': 'string'},
            'irWavPath': {'type': 'string'},
            'syntheticRt60': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 10.0,
            },
            'outputWavPath': {'type': 'string'},
            'normalize': {'type': 'boolean', 'default': true},
          },
        },
        handler: (args) async {
          final inputRel = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'inputWavPath',
          );
          final outputRel = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'outputWavPath',
          );
          final irRel = CoreAudioMcpContext.optionalString(args, 'irWavPath');
          final syntheticRt60 = CoreAudioMcpContext.optionalDouble(
            args,
            'syntheticRt60',
          );
          final normalize = (args['normalize'] as bool?) ?? true;

          if (irRel == null && syntheticRt60 == null) {
            throw const McpException.invalidParams(
              'Provide either "irWavPath" or "syntheticRt60".',
            );
          }
          if (syntheticRt60 != null) {
            CoreAudioMcpContext.requireRange(
              syntheticRt60,
              0.05,
              10.0,
              'syntheticRt60',
            );
          }

          final inputAbs = ctx.facade.pathGuard.resolvePath(inputRel);
          final outputAbs = ctx.facade.pathGuard.resolvePath(outputRel);
          final irAbs = irRel != null
              ? ctx.facade.pathGuard.resolvePath(irRel)
              : null;

          final inputFile = File(inputAbs);
          if (!await inputFile.exists()) {
            throw McpException.fileNotFound(
              'Input WAV file not found: $inputRel',
            );
          }
          final inputBytes = await inputFile.readAsBytes();
          final decodedInput = handlers.decodePcm16Wav(inputBytes, inputRel);

          late final Float32List irSamples;
          if (irAbs != null) {
            final irFile = File(irAbs);
            if (!await irFile.exists()) {
              throw McpException.fileNotFound(
                'Impulse response WAV file not found: $irRel',
              );
            }
            final irBytes = await irFile.readAsBytes();
            final decodedIr = handlers.decodePcm16Wav(irBytes, irRel!);
            irSamples = decodedIr.left;
          } else {
            irSamples = IrConvolutionProcessor.generateSyntheticIr(
              rt60Seconds: syntheticRt60!,
              sampleRate: decodedInput.sampleRate.toDouble(),
            );
          }

          final stopwatch = Stopwatch()..start();
          final convolved = await CoreAudioMcpContext.runConvolutionInIsolate(
            processor: ctx.convolutionProcessor,
            leftIn: decodedInput.left,
            rightIn: decodedInput.right,
            irSamples: irSamples,
            normalize: normalize,
          );
          stopwatch.stop();

          final wavBytes = handlers.encodePcm16StereoWav(
            convolved[0],
            convolved[1],
            decodedInput.sampleRate,
          );
          final outFile = File(outputAbs);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(wavBytes, flush: true);

          ctx.facade.emitIpcEvent('workspace.fs.changed', {
            'action': 'write',
            'relativePath': outputRel,
          });

          return McpToolResult.json({
            'outputWavPath': outputRel,
            'outputSamples': convolved[0].length,
            'sampleRate': decodedInput.sampleRate,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_patchbay_manage_channel',
        description:
            'Creates, renames, removes, sets gain, or toggles mute on a modular patchbay channel bus.',
        inputSchema: {
          'type': 'object',
          'required': ['action'],
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['create', 'rename', 'remove', 'set_gain', 'toggle_mute'],
            },
            'channelId': {'type': 'string'},
            'name': {'type': 'string'},
            'shortCode': {'type': 'string'},
            'colorHex': {'type': 'integer'},
            'gain': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
          },
        },
        handler: (args) async {
          final action = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'action',
          ).toLowerCase();
          late final Map<String, dynamic> result;

          switch (action) {
            case 'create':
              final name = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'name',
              );
              final shortCode = CoreAudioMcpContext.optionalString(
                args,
                'shortCode',
              );
              final colorHex = CoreAudioMcpContext.optionalInt(
                args,
                'colorHex',
              );
              final created = ctx.patchbayService.createCustomChannel(
                name: name,
                shortCode: shortCode,
                colorHex: colorHex,
              );
              result = {
                'action': action,
                'channel': handlers.channelToJson(created),
              };
            case 'rename':
              final channelId = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'channelId',
              );
              final name = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'name',
              );
              handlers.requireChannelExists(channelId);
              ctx.patchbayService.renameChannel(channelId, name);
              result = {
                'action': action,
                'channel': handlers.channelToJson(
                  ctx.patchbayService.matrix.channels[channelId]!,
                ),
              };
            case 'remove':
              final channelId = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'channelId',
              );
              handlers.requireChannelExists(channelId);
              ctx.patchbayService.removeCustomChannel(channelId);
              result = {
                'action': action,
                'removedChannelId': channelId,
                'remainingChannels': ctx.patchbayService.channels
                    .map((c) => c.id)
                    .toList(),
              };
            case 'set_gain':
              final channelId = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'channelId',
              );
              final gain = CoreAudioMcpContext.requireDouble(args, 'gain');
              CoreAudioMcpContext.requireRange(gain, 0.0, 2.0, 'gain');
              handlers.requireChannelExists(channelId);
              ctx.patchbayService.setChannelGain(channelId, gain);
              result = {
                'action': action,
                'channel': handlers.channelToJson(
                  ctx.patchbayService.matrix.channels[channelId]!,
                ),
              };
            case 'toggle_mute':
              final channelId = CoreAudioMcpContext.requireNonEmptyString(
                args,
                'channelId',
              );
              handlers.requireChannelExists(channelId);
              ctx.patchbayService.toggleChannelMute(channelId);
              result = {
                'action': action,
                'channel': handlers.channelToJson(
                  ctx.patchbayService.matrix.channels[channelId]!,
                ),
              };
            default:
              throw McpException.invalidParams(
                'Unsupported patchbay channel action "$action".',
              );
          }

          ctx.facade.emitIpcEvent('channels.patchbay.updated', result);
          return McpToolResult.json(result);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_patchbay_connect_plug',
        description:
            'Connects or disconnects a modular plug to/from a patchbay channel bus.',
        inputSchema: {
          'type': 'object',
          'required': ['action', 'plugId'],
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['connect', 'disconnect'],
            },
            'plugId': {'type': 'string'},
            'channelId': {'type': 'string'},
            'label': {'type': 'string'},
            'plugType': {'type': 'string'},
            'toolId': {'type': 'string'},
          },
        },
        handler: (args) async {
          final action = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'action',
          ).toLowerCase();
          final plugId = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'plugId',
          );

          if (!ctx.patchbayService.plugs.containsKey(plugId)) {
            final plugTypeStr = CoreAudioMcpContext.optionalString(
              args,
              'plugType',
            );
            if (action == 'connect' && plugTypeStr != null) {
              final plugType = handlers.parsePlugType(plugTypeStr);
              ctx.patchbayService.registerPlug(
                StudioModularPlug(
                  id: plugId,
                  label:
                      CoreAudioMcpContext.optionalString(args, 'label') ??
                      plugId,
                  type: plugType,
                  toolId:
                      CoreAudioMcpContext.optionalString(args, 'toolId') ??
                      'mcp_tool',
                ),
              );
            } else {
              throw McpException.invalidParams(
                'Plug "$plugId" is not registered in patchbay. Provide "plugType" to register it when connecting.',
              );
            }
          }

          if (action == 'connect') {
            final channelId = CoreAudioMcpContext.requireNonEmptyString(
              args,
              'channelId',
            );
            handlers.requireChannelExists(channelId);
            ctx.patchbayService.connectPlugToChannel(plugId, channelId);
          } else if (action == 'disconnect') {
            ctx.patchbayService.disconnectPlug(plugId);
          } else {
            throw McpException.invalidParams(
              'Invalid action "$action". Expected "connect" or "disconnect".',
            );
          }

          final updatedPlug = ctx.patchbayService.plugs[plugId]!;
          final data = {
            'plugId': updatedPlug.id,
            'connectedChannelId': updatedPlug.connectedChannelId,
          };
          ctx.facade.emitIpcEvent('channels.patchbay.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_patchbay_publish_params',
        description:
            'Publishes full-duplex playback parameters (title, BPM, Camelot key, playing state, positionMs) onto a patchbay channel bus.',
        inputSchema: {
          'type': 'object',
          'required': ['channelId'],
          'properties': {
            'channelId': {'type': 'string'},
            'title': {'type': 'string'},
            'bpm': {'type': 'number', 'minimum': 20.0, 'maximum': 300.0},
            'key': {'type': 'string'},
            'isPlaying': {'type': 'boolean'},
            'positionMs': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: (args) async {
          final channelId = CoreAudioMcpContext.requireNonEmptyString(
            args,
            'channelId',
          );
          handlers.requireChannelExists(channelId);

          final title = CoreAudioMcpContext.optionalString(args, 'title');
          final bpm = CoreAudioMcpContext.optionalDouble(args, 'bpm');
          final key = CoreAudioMcpContext.optionalString(args, 'key');
          final isPlaying = args['isPlaying'] is bool
              ? args['isPlaying'] as bool
              : null;
          final positionMs = CoreAudioMcpContext.optionalInt(
            args,
            'positionMs',
          );

          if (bpm != null) {
            CoreAudioMcpContext.requireRange(bpm, 20.0, 300.0, 'bpm');
          }
          if (positionMs != null && positionMs < 0) {
            throw const McpException.invalidParams(
              'Parameter "positionMs" must be >= 0.',
            );
          }

          ctx.patchbayService.publishChannelParameters(
            channelId,
            title: title,
            bpm: bpm,
            key: key,
            isPlaying: isPlaying,
            positionMs: positionMs,
          );

          final updated = ctx.patchbayService.matrix.channels[channelId]!;
          final data = handlers.channelToJson(updated);
          ctx.facade.emitIpcEvent('channels.patchbay.updated', data);
          return McpToolResult.json(data);
        },
      ),
    );
  }
}
