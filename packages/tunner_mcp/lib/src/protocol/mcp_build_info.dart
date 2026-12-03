/// Compile-time build identity metadata for the Tunner MCP Server.
///
/// Prefers `-DTUNNER_BUILD_HASH=<sha>` via [String.fromEnvironment] when
/// available, falling back to [defaultBuildHash] (which `scripts/build_mcp_cli`
/// stamps atomically during `dart build cli` builds because `dart build cli`
/// in Dart 3.11.5 does not yet accept `-D` defines).
class McpBuildInfo {
  const McpBuildInfo._();

  /// Fallback/stamped build hash used when `-DTUNNER_BUILD_HASH` is not set.
  static const String defaultBuildHash = 'dev-local';

  static const String _envBuildHash = String.fromEnvironment(
    'TUNNER_BUILD_HASH',
    defaultValue: '',
  );

  /// Resolved non-empty build hash reported in MCP `initialize` `serverInfo`.
  static String get buildHash {
    final env = _envBuildHash.trim();
    if (env.isNotEmpty) {
      return env;
    }
    final stamped = defaultBuildHash.trim();
    return stamped.isNotEmpty ? stamped : 'dev-local';
  }
}
