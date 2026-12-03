import 'modules/tunner_core_mcp_module.dart';
import 'protocol/mcp_primitives.dart';
import 'protocol/mcp_registry.dart';
import 'security/workspace_path_guard.dart';

/// Pure Dart bootstrapper for the standalone `tunner_mcp` package server.
///
/// Registers server status/health primitives alongside [TunnerCoreMcpModule]
/// without any dependency on Flutter UI libraries or the root app package.
class TunnerMcpCoreBootstrap {
  const TunnerMcpCoreBootstrap._();

  /// Creates and populates a standalone Pure Dart [McpRegistry].
  static McpRegistry createRegistry({
    required WorkspacePathGuard pathGuard,
    bool headlessOnly = true,
    int? ipcPort,
    DateTime? startedAtUtc,
  }) {
    final startedAt = startedAtUtc ?? DateTime.now().toUtc();
    final registry = McpRegistry();

    Map<String, dynamic> statusSnapshot() {
      return {
        'status': 'ready',
        'workspacePath': pathGuard.canonicalRootPath,
        'headlessOnly': headlessOnly,
        'ipcPort': ipcPort,
        'startedAtUtc': startedAt.toIso8601String(),
        'uptimeMs': DateTime.now().toUtc().difference(startedAt).inMilliseconds,
        'registeredCounts': {
          'resources': registry.resourceCount,
          'tools': registry.toolCount,
          'prompts': registry.promptCount,
          'modules': registry.registeredModules.length,
        },
        'registeredModules': registry.registeredModules,
      };
    }

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://server/status',
        name: 'Tunner MCP Server Status',
        description:
            'Runtime status, workspace root, and registered MCP primitive counts.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.json(
          uri: 'tunner://server/status',
          data: statusSnapshot(),
        ),
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_server_health',
        description:
            'Checks health, uptime, workspace path, and loaded primitive counts of the pure Dart Tunner MCP server.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, dynamic>{},
          'additionalProperties': false,
        },
        handler: (_) async {
          final snapshot = statusSnapshot();
          return McpToolResult.json(
            snapshot,
            summary:
                'Tunner MCP Server is ${snapshot['status']} (uptime ${snapshot['uptimeMs']} ms).',
          );
        },
      ),
    );

    registry.registerModule(TunnerCoreMcpModule(pathGuard: pathGuard));
    return registry;
  }
}
