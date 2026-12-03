import '../../../features/modular_rack/domain/rack_module_entity.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'modular_rack_context.dart';
import 'modular_rack_handlers.dart';

class ModularRackMcpTools {
  final ModularRackMcpContext ctx;
  final ModularRackMcpHandlers handlers;

  const ModularRackMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_add_module',
        description:
            'Mounts a new module onto the modular rack and registers its interoperability node and ports in SignalBus.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'module_type': {
              'type': 'string',
              'enum': RackModuleType.values.map((e) => e.code).toList(),
            },
            'custom_id': {'type': 'string'},
            'title': {'type': 'string'},
            'is_powered_on': {'type': 'boolean'},
          },
          'required': const ['module_type'],
        },
        handler: handlers.handleAddModule,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_remove_module',
        description:
            'Removes a mounted module by ID and unregisters its node and associated connections from SignalBus.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'module_id': {'type': 'string'},
          },
          'required': ['module_id'],
        },
        handler: handlers.handleRemoveModule,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_set_module_power',
        description: 'Turns a mounted rack module on or off.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'module_id': {'type': 'string'},
            'is_powered_on': {'type': 'boolean'},
          },
          'required': ['module_id', 'is_powered_on'],
        },
        handler: handlers.handleSetModulePower,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_validate_patch',
        description:
            'Validates a proposed point-to-point cable between two ports against PortPermissionBroker and SynergyPolicyEngine without mutating the bus.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'source_module_id': {'type': 'string'},
            'source_port_id': {'type': 'string'},
            'dest_module_id': {'type': 'string'},
            'dest_port_id': {'type': 'string'},
          },
          'required': [
            'source_module_id',
            'source_port_id',
            'dest_module_id',
            'dest_port_id',
          ],
        },
        handler: handlers.handleValidatePatch,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_patch_ports',
        description:
            'Patches a point-to-point or broadcast cable in SignalBus with strict DAG anti-cycle validation, PortPermissionBroker, and SynergyPolicyEngine enforcement.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'source_module_id': {'type': 'string'},
            'source_port_id': {'type': 'string'},
            'dest_module_id': {'type': 'string'},
            'dest_port_id': {'type': 'string'},
            'broadcast': {'type': 'boolean'},
            'gain': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
            'is_muted': {'type': 'boolean'},
          },
          'required': ['source_module_id', 'source_port_id'],
        },
        handler: handlers.handlePatchPorts,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_update_connection',
        description:
            'Mutates gain [0.0, 2.0], mute state, or enabled state of an existing SignalBus cable.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'connection_id': {'type': 'string'},
            'gain': {'type': 'number', 'minimum': 0.0, 'maximum': 2.0},
            'is_muted': {'type': 'boolean'},
            'is_enabled': {'type': 'boolean'},
          },
          'required': ['connection_id'],
        },
        handler: handlers.handleUpdateConnection,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_unpatch',
        description:
            'Disconnects and removes a cable from SignalBus by connection_id.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'connection_id': {'type': 'string'},
          },
          'required': ['connection_id'],
        },
        handler: handlers.handleUnpatch,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_load_preset',
        description:
            'Loads a canonical modular rack preset (default, calentamiento, transcripcion_partitura, produccion_vocal, dj_studio), clearing previous modules and routes.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset_name': {
              'type': 'string',
              'enum': [
                'default',
                'calentamiento',
                'transcripcion_partitura',
                'produccion_vocal',
                'dj_studio',
              ],
            },
          },
          'required': ['preset_name'],
        },
        handler: handlers.handleLoadPreset,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_inject_signal',
        description:
            'Injects a typed AtomicSignalEvent into SignalBus from a registered output port (or global broadcast) for deterministic headless testing and orchestration.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'source_module_id': {'type': 'string'},
            'source_port_id': {'type': 'string'},
            'signal_type': {
              'type': 'string',
              'enum': [
                'temporal_clock',
                'pitch_events',
                'tuning_calibration',
                'transport_control',
                'audio_pcm',
              ],
            },
            'payload': {'type': 'object'},
            'broadcast': {'type': 'boolean'},
          },
          'required': [
            'source_module_id',
            'source_port_id',
            'signal_type',
            'payload',
          ],
        },
        handler: handlers.handleInjectSignal,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_export_topology',
        description:
            'Exports the complete modular rack topology (modules and SignalBus connections) as JSON, optionally writing it to a sandboxed file path inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'output_path': {
              'type': 'string',
              'description':
                  'Optional workspace file path to persist the topology JSON.',
            },
          },
        },
        handler: handlers.handleExportTopology,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_rack_restore_topology',
        description:
            'Restores a complete modular rack topology from a workspace JSON file or an inline topology JSON object.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'file_path': {
              'type': 'string',
              'description':
                  'Workspace path to a previously exported topology JSON file.',
            },
            'topology': {
              'type': 'object',
              'description':
                  'Inline topology JSON object (used when file_path is omitted).',
            },
          },
        },
        handler: handlers.handleRestoreTopology,
      ),
    );
  }
}
