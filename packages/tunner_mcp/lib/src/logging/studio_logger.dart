import 'dart:io';

/// Pure Dart domain port for structured diagnostic logging across Tunner.
abstract class IStudioLogger {
  /// Logs a non-fatal warning or recoverable error with optional stack trace.
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  });

  /// Logs a critical failure in audio hardware, DSP, or persistence I/O.
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  });
}

/// Implementación silenciosa en dominio puro para pruebas y fallbacks desacoplados.
class NoOpStudioLogger implements IStudioLogger {
  const NoOpStudioLogger();

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {}

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {}
}

/// Pure Dart implementation of [IStudioLogger] that writes strictly to [stderr].
///
/// Designed for CLI and MCP `stdio` server execution where `stdout` is exclusively
/// reserved for JSON-RPC 2.0 protocol frames and must never receive diagnostic output.
class StudioStderrLogger implements IStudioLogger {
  final bool includeStackTrace;

  const StudioStderrLogger({this.includeStackTrace = false});

  /// Shared default stderr logger instance for zero-allocation callsites.
  static const StudioStderrLogger instance = StudioStderrLogger();

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    stderr.writeln(
      '[WARN][$tag] $message${error != null ? ' | error: $error' : ''}',
    );
    if (includeStackTrace && stackTrace != null) {
      stderr.writeln(stackTrace.toString());
    }
  }

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    stderr.writeln(
      '[ERROR][$tag] $message${error != null ? ' | error: $error' : ''}',
    );
    if (includeStackTrace && stackTrace != null) {
      stderr.writeln(stackTrace.toString());
    }
  }
}
