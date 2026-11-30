import 'mcp_registry.dart';

/// Modular feature registration interface implemented by each domain MCP module.
abstract interface class IMcpFeatureModule {
  /// Unique human-readable module identifier (e.g., `core_audio`, `notation_editor`).
  String get moduleName;

  /// Registers all Resources, Tools, and Prompts owned by this module into [registry].
  void register(McpRegistry registry);
}
