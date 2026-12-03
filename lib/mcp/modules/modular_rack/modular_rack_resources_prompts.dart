import '../../../features/modular_rack/domain/rack_module_entity.dart';
import '../../../features/modular_rack/domain/signal_type.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'modular_rack_context.dart';

class ModularRackMcpResourcesPrompts {
  final ModularRackMcpContext ctx;

  const ModularRackMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://rack/topology',
        name: 'Modular Rack Topology',
        description:
            'Complete topology of mounted rack modules, power states, declared ports, and active SignalBus connections.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://rack/topology',
            data: ctx.facade.modularRackController.toJson(),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://rack/catalog',
        name: 'Modular Rack Catalog',
        description:
            'Canonical catalog of all supported RackModuleType definitions with standard input/output ports and SignalType definitions.',
        mimeType: 'application/json',
        reader: () async {
          final moduleTypes = RackModuleType.values
              .map((type) {
                final sample = RackModuleEntity.standard(type, 0);
                return {
                  'code': type.code,
                  'name': type.name,
                  'displayName': type.displayName,
                  'icon': type.icon,
                  'defaultInputs': sample.inputPorts
                      .map((p) => '${p.id}:${p.signalType.code}')
                      .toList(growable: false),
                  'defaultOutputs': sample.outputPorts
                      .map((p) => '${p.id}:${p.signalType.code}')
                      .toList(growable: false),
                };
              })
              .toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://rack/catalog',
            data: {
              'moduleTypes': moduleTypes,
              'signalTypes': SignalType.values
                  .map(
                    (s) => {
                      'code': s.code,
                      'name': s.name,
                      'displayName': s.displayName,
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
        uri: 'tunner://rack/telemetry',
        name: 'SignalBus Node Telemetry',
        description:
            'Per-node SignalBus execution telemetry including processed event counts, last received signal types, and session state.',
        mimeType: 'application/json',
        reader: () async {
          final ctrl = ctx.facade.modularRackController;
          final nodeTelemetry = <String, dynamic>{};
          int totalProcessedEvents = 0;

          for (final entry in ctrl.nodes.entries) {
            totalProcessedEvents += entry.value.processedEventsCount;
            nodeTelemetry[entry.key] = entry.value.toTelemetryJson();
          }

          return McpResourceContent.json(
            uri: 'tunner://rack/telemetry',
            data: {
              'isSessionRunning': ctrl.isSessionRunning,
              'isRecording': ctrl.isRecording,
              'modulesCount': ctrl.activeModules.length,
              'connectionsCount': ctrl.activeConnections.length,
              'totalProcessedEvents': totalProcessedEvents,
              'nodes': nodeTelemetry,
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'rack_build_hyper_synergy',
        description:
            'Mounts and patches a validated Hyper-Synergy modular rack topology tailored to a musical or pedagogical goal.',
        arguments: const [
          McpPromptArgument(
            name: 'pedagogical_goal',
            description: 'Target practice or studio workflow goal.',
            required: true,
          ),
        ],
        builder: (args) async {
          final goal = args['pedagogical_goal']!;
          return McpPromptResult(
            description:
                'Guided workflow for building a Hyper-Synergy rack topology.',
            messages: [
              McpPromptMessage.user(
                'Design and assemble a modular rack topology for: $goal. '
                'Step 1: Read tunner://rack/catalog to inspect available module types and ports. '
                'Step 2: Mount required modules using tunner_rack_add_module. '
                'Step 3: Validate each proposed connection with tunner_rack_validate_patch and verify isHyperSynergy and pedagogicalNote. '
                'Step 4: Wire approved connections with tunner_rack_patch_ports (respecting DAG acyclicity) and summarize the resulting topology from tunner://rack/topology.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'rack_audit_routing_safety',
        description:
            'Audits the current modular rack topology for acoustic safety, orphan or powered-off modules, and gain staging anomalies.',
        arguments: const [
          McpPromptArgument(
            name: 'focus_area',
            description:
                'Optional audit focus (e.g., "gain staging", "orphan nodes").',
          ),
        ],
        builder: (args) async {
          final focus = args['focus_area'];
          final focusClause = focus != null && focus.trim().isNotEmpty
              ? ' Focus specifically on: $focus.'
              : '';
          return McpPromptResult(
            description:
                'Guided workflow for auditing modular rack routing safety.',
            messages: [
              McpPromptMessage.user(
                'Audit the active modular rack for routing safety and signal hygiene.$focusClause '
                'Step 1: Read tunner://rack/topology and tunner://rack/telemetry. '
                'Step 2: Identify any powered-off modules, unconnected ports, muted cables, or excessive connection gains (>1.5). '
                'Step 3: Propose or apply corrective actions via tunner_rack_update_connection or tunner_rack_set_module_power.',
              ),
            ],
          );
        },
      ),
    );
  }
}
