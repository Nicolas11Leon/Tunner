import 'dart:convert';
import 'dart:io';
import '../../../features/modular_rack/domain/atomic_signal_event.dart';
import '../../../features/modular_rack/domain/port_id.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'modular_rack_context.dart';

class ModularRackMcpHandlers {
  final ModularRackMcpContext ctx;

  const ModularRackMcpHandlers(this.ctx);

  Future<McpToolResult> handleAddModule(Map<String, dynamic> args) async {
    final typeRaw = ModularRackMcpContext.requireNonEmptyString(
      args,
      'module_type',
    );
    final moduleType = ModularRackMcpContext.parseRackModuleType(typeRaw);
    final customId = ModularRackMcpContext.optionalString(args, 'custom_id');
    final title = ModularRackMcpContext.optionalString(args, 'title');
    final isPoweredOn =
        ModularRackMcpContext.optionalBool(args, 'is_powered_on') ?? true;

    final module = ctx.facade.modularRackController.addModule(
      moduleType,
      customId: customId,
      title: title,
      isPoweredOn: isPoweredOn,
    );
    return McpToolResult.json(module.toJson());
  }

  Future<McpToolResult> handleRemoveModule(Map<String, dynamic> args) async {
    final moduleId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'module_id',
    );
    final removed = ctx.facade.modularRackController.removeModule(moduleId);
    if (!removed) {
      throw McpException.invalidParams('Rack module not found: "$moduleId".');
    }
    return McpToolResult.json({
      'removedModuleId': moduleId,
      'remainingModulesCount':
          ctx.facade.modularRackController.activeModules.length,
      'activeConnectionsCount':
          ctx.facade.modularRackController.activeConnections.length,
    });
  }

  Future<McpToolResult> handleSetModulePower(Map<String, dynamic> args) async {
    final moduleId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'module_id',
    );
    final isPoweredOn = ModularRackMcpContext.requireBool(
      args,
      'is_powered_on',
    );

    final updated = ctx.facade.modularRackController.setModulePower(
      moduleId,
      isPoweredOn,
    );
    if (updated == null) {
      throw McpException.invalidParams('Rack module not found: "$moduleId".');
    }
    return McpToolResult.json({
      'moduleId': updated.moduleId,
      'isPoweredOn': updated.isPoweredOn,
    });
  }

  Future<McpToolResult> handleValidatePatch(Map<String, dynamic> args) async {
    final srcMod = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_module_id',
    );
    final srcPortId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_port_id',
    );
    final dstMod = ModularRackMcpContext.requireNonEmptyString(
      args,
      'dest_module_id',
    );
    final dstPortId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'dest_port_id',
    );

    final bus = ctx.facade.modularRackController.signalBus;
    final source = bus.findPort(srcMod, srcPortId);
    if (source == null) {
      throw McpException.invalidParams(
        'Source port not found: $srcMod.$srcPortId',
      );
    }
    final dest = bus.findPort(dstMod, dstPortId);
    if (dest == null) {
      throw McpException.invalidParams(
        'Destination port not found: $dstMod.$dstPortId',
      );
    }

    final result = ctx.facade.modularRackController.validatePatch(source, dest);
    return McpToolResult.json({
      'isApproved': result.isApproved,
      'isHyperSynergy': result.isHyperSynergy,
      'pedagogicalNote': result.pedagogicalNote,
      'rejectionReason': result.rejectionReason,
    });
  }

  Future<McpToolResult> handlePatchPorts(Map<String, dynamic> args) async {
    final srcMod = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_module_id',
    );
    final srcPortId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_port_id',
    );
    final broadcast =
        ModularRackMcpContext.optionalBool(args, 'broadcast') ?? false;
    final dstMod = ModularRackMcpContext.optionalString(args, 'dest_module_id');
    final dstPortId = ModularRackMcpContext.optionalString(
      args,
      'dest_port_id',
    );
    final gain = ModularRackMcpContext.optionalDouble(args, 'gain') ?? 1.0;
    final isMuted =
        ModularRackMcpContext.optionalBool(args, 'is_muted') ?? false;

    if (!broadcast && (dstMod == null || dstPortId == null)) {
      throw const McpException.invalidParams(
        'Parameters "dest_module_id" and "dest_port_id" are required unless broadcast=true.',
      );
    }

    final ctrl = ctx.facade.modularRackController;
    final bus = ctrl.signalBus;
    final source = bus.findPort(srcMod, srcPortId);
    if (source == null) {
      throw McpException.invalidParams(
        'Source port not found: $srcMod.$srcPortId',
      );
    }

    PortId? dest;
    if (!broadcast) {
      dest = bus.findPort(dstMod!, dstPortId!);
      if (dest == null) {
        throw McpException.invalidParams(
          'Destination port not found: $dstMod.$dstPortId',
        );
      }
    }

    final validation = dest != null ? ctrl.validatePatch(source, dest) : null;

    try {
      final connection = ctrl.connectPorts(
        source,
        dest,
        gain: gain,
        isMuted: isMuted,
      );
      return McpToolResult.json({
        ...connection.toJson(),
        'isHyperSynergy': validation?.isHyperSynergy ?? false,
        'pedagogicalNote': validation?.pedagogicalNote,
      });
    } on ArgumentError catch (e) {
      throw McpException.acousticError(e.message.toString());
    }
  }

  Future<McpToolResult> handleUpdateConnection(
    Map<String, dynamic> args,
  ) async {
    final connectionId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'connection_id',
    );
    final gain = ModularRackMcpContext.optionalDouble(args, 'gain');
    final isMuted = ModularRackMcpContext.optionalBool(args, 'is_muted');
    final isEnabled = ModularRackMcpContext.optionalBool(args, 'is_enabled');

    final updated = ctx.facade.modularRackController.updateConnection(
      connectionId,
      gain: gain,
      isMuted: isMuted,
      isEnabled: isEnabled,
    );
    if (updated == null) {
      throw McpException.invalidParams(
        'SignalBus connection not found: "$connectionId".',
      );
    }
    return McpToolResult.json(updated.toJson());
  }

  Future<McpToolResult> handleUnpatch(Map<String, dynamic> args) async {
    final connectionId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'connection_id',
    );
    final existed = ctx.facade.modularRackController.activeConnections.any(
      (c) => c.connectionId == connectionId,
    );
    if (!existed) {
      throw McpException.invalidParams(
        'SignalBus connection not found: "$connectionId".',
      );
    }
    ctx.facade.modularRackController.disconnect(connectionId);
    return McpToolResult.json({
      'removedConnectionId': connectionId,
      'activeConnectionsCount':
          ctx.facade.modularRackController.activeConnections.length,
    });
  }

  Future<McpToolResult> handleLoadPreset(Map<String, dynamic> args) async {
    final presetName = ModularRackMcpContext.requireNonEmptyString(
      args,
      'preset_name',
    );
    ctx.facade.modularRackController.loadPreset(presetName);
    return McpToolResult.json({
      'presetName': presetName,
      ...ctx.facade.modularRackController.toJson(),
    });
  }

  Future<McpToolResult> handleInjectSignal(Map<String, dynamic> args) async {
    final srcMod = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_module_id',
    );
    final srcPortId = ModularRackMcpContext.requireNonEmptyString(
      args,
      'source_port_id',
    );
    final signalTypeRaw = ModularRackMcpContext.requireNonEmptyString(
      args,
      'signal_type',
    );
    final broadcast =
        ModularRackMcpContext.optionalBool(args, 'broadcast') ?? false;
    final payload = args['payload'];
    if (payload is! Map<String, dynamic>) {
      throw const McpException.invalidParams(
        'Parameter "payload" must be a JSON object.',
      );
    }

    final ctrl = ctx.facade.modularRackController;
    final sourcePort = ctrl.signalBus.findPort(srcMod, srcPortId);
    if (sourcePort == null) {
      throw McpException.invalidParams(
        'Source port not found: $srcMod.$srcPortId',
      );
    }

    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    final eventId = 'mcp_sig_$nowMicros';
    final AtomicSignalEvent event;

    switch (signalTypeRaw.toLowerCase()) {
      case 'temporal_clock':
        final bpm =
            (ModularRackMcpContext.optionalDouble(payload, 'bpm') ?? 120.0)
                .clamp(20.0, 300.0);
        event = ClockTickEvent(
          eventId: eventId,
          sourcePort: sourcePort,
          timestampMicros: nowMicros,
          tickIndex:
              ModularRackMcpContext.optionalInt(payload, 'tick_index') ?? 0,
          beatsPerBar:
              ModularRackMcpContext.optionalInt(payload, 'beats_per_bar') ?? 4,
          bpm: bpm,
          isDownbeat:
              ModularRackMcpContext.optionalBool(payload, 'is_downbeat') ??
              true,
          tickDurationMs: 60000.0 / bpm,
        );
      case 'pitch_events':
        event = PitchDetectionEvent(
          eventId: eventId,
          sourcePort: sourcePort,
          timestampMicros: nowMicros,
          frequencyHz:
              ModularRackMcpContext.optionalDouble(payload, 'frequency_hz') ??
              440.0,
          noteName:
              ModularRackMcpContext.optionalString(payload, 'note_name') ??
              'A4',
          centsOffset:
              ModularRackMcpContext.optionalDouble(payload, 'cents_offset') ??
              0.0,
          clarity:
              ModularRackMcpContext.optionalDouble(payload, 'clarity') ?? 0.95,
          amplitude:
              ModularRackMcpContext.optionalDouble(payload, 'amplitude') ?? 0.5,
        );
      case 'tuning_calibration':
        event = TuningCalibrationEvent(
          eventId: eventId,
          sourcePort: sourcePort,
          timestampMicros: nowMicros,
          referenceA4Hz:
              ModularRackMcpContext.optionalDouble(
                payload,
                'reference_a4_hz',
              ) ??
              440.0,
          temperamentName:
              ModularRackMcpContext.optionalString(
                payload,
                'temperament_name',
              ) ??
              'equal',
        );
      case 'transport_control':
        final cmdRaw =
            (ModularRackMcpContext.optionalString(payload, 'command') ?? 'play')
                .toLowerCase();
        final command = TransportCommand.values.firstWhere(
          (c) => c.name.toLowerCase() == cmdRaw,
          orElse: () => TransportCommand.play,
        );
        event = TransportControlEvent(
          eventId: eventId,
          sourcePort: sourcePort,
          timestampMicros: nowMicros,
          command: command,
        );
      case 'audio_pcm':
        final rawSamples = payload['samples'];
        final samples = rawSamples is List
            ? rawSamples
                  .whereType<num>()
                  .map((n) => n.toDouble())
                  .toList(growable: false)
            : const <double>[0.0, 0.25, -0.25, 0.0];
        event = AudioPcmEvent(
          eventId: eventId,
          sourcePort: sourcePort,
          timestampMicros: nowMicros,
          samples: samples,
          sampleRate:
              ModularRackMcpContext.optionalInt(payload, 'sample_rate') ??
              44100,
          rmsLevel:
              ModularRackMcpContext.optionalDouble(payload, 'rms_level') ?? 0.2,
        );
      default:
        throw McpException.invalidParams(
          'Unsupported signal_type "$signalTypeRaw".',
        );
    }

    if (broadcast) {
      ctrl.broadcastGlobalSignal(event);
    } else {
      ctrl.emitAtomicEvent(event);
    }

    // Allow microtask stream listeners on SignalBus to flush synchronously.
    await Future<void>.delayed(Duration.zero);

    final affectedNodes = ctrl.nodes.values
        .where((n) => n.lastReceivedEvent?.eventId == eventId)
        .map((n) => n.nodeId)
        .toList(growable: false);

    return McpToolResult.json({
      'dispatched': true,
      'eventId': eventId,
      'signalType': event.signalType.code,
      'broadcast': broadcast,
      'affectedNodes': affectedNodes,
    });
  }

  Future<McpToolResult> handleExportTopology(Map<String, dynamic> args) async {
    final topology = ctx.facade.modularRackController.toJson();
    final rawOutputPath = ModularRackMcpContext.optionalString(
      args,
      'output_path',
    );

    if (rawOutputPath != null) {
      final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);
      final file = File(outputPath);
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      final encoded = jsonEncode(topology);
      file.writeAsStringSync(encoded, flush: true);

      return McpToolResult.json({
        'outputPath': outputPath,
        'bytesWritten': utf8.encode(encoded).length,
        'modulesCount': ctx.facade.modularRackController.activeModules.length,
        'connectionsCount':
            ctx.facade.modularRackController.activeConnections.length,
        'topology': topology,
      });
    }

    return McpToolResult.json({
      'modulesCount': ctx.facade.modularRackController.activeModules.length,
      'connectionsCount':
          ctx.facade.modularRackController.activeConnections.length,
      'topology': topology,
    });
  }

  Future<McpToolResult> handleRestoreTopology(Map<String, dynamic> args) async {
    final rawFilePath = ModularRackMcpContext.optionalString(args, 'file_path');
    final inlineTopology = args['topology'];

    Map<String, dynamic> topologyMap;
    if (rawFilePath != null) {
      final resolvedPath = ctx.facade.pathGuard.resolvePath(rawFilePath);
      final file = File(resolvedPath);
      if (!file.existsSync()) {
        throw McpException.fileNotFound(
          'Topology JSON file not found: $rawFilePath',
        );
      }
      try {
        final decoded = jsonDecode(file.readAsStringSync());
        if (decoded is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Topology file does not contain a JSON object.',
          );
        }
        topologyMap = decoded;
      } on FormatException catch (e) {
        throw McpException.invalidParams('Invalid JSON topology: ${e.message}');
      }
    } else if (inlineTopology is Map<String, dynamic>) {
      topologyMap = inlineTopology;
    } else {
      throw const McpException.invalidParams(
        'Either "file_path" or "topology" JSON object must be provided.',
      );
    }

    ctx.facade.modularRackController.loadTopologyFromJson(topologyMap);
    return McpToolResult.json({
      'restored': true,
      'modulesCount': ctx.facade.modularRackController.activeModules.length,
      'connectionsCount':
          ctx.facade.modularRackController.activeConnections.length,
      'topology': ctx.facade.modularRackController.toJson(),
    });
  }
}
