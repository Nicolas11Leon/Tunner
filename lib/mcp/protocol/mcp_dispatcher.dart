import '../../core/logging/domain/i_studio_logger.dart';
import '../../core/logging/infrastructure/studio_stderr_logger.dart';
import 'mcp_build_info.dart';
import 'mcp_error_codes.dart';
import 'mcp_json_rpc_message.dart';
import 'mcp_primitives.dart';
import 'mcp_registry.dart';

/// JSON-RPC 2.0 request dispatcher compliant with the Model Context Protocol
/// specification (`2024-11-05`).
class McpDispatcher {
  static const String protocolVersion = '2024-11-05';
  static const String defaultServerName = 'tunner-mcp-server';
  static const String defaultServerVersion = '1.0.0';

  final McpRegistry registry;
  final IStudioLogger logger;
  final String serverName;
  final String serverVersion;
  final String buildHash;
  final void Function(McpJsonRpcRequest notification)? onNotification;

  bool _initialized = false;
  Map<String, dynamic>? _clientInfo;
  final Map<Object, CancelToken> _activeTokens = {};

  McpDispatcher({
    required this.registry,
    this.logger = StudioStderrLogger.instance,
    this.serverName = defaultServerName,
    this.serverVersion = defaultServerVersion,
    String? buildHash,
    this.onNotification,
  }) : buildHash = (buildHash != null && buildHash.trim().isNotEmpty)
           ? buildHash.trim()
           : McpBuildInfo.buildHash;

  /// Whether the MCP `initialize` handshake has completed.
  bool get isInitialized => _initialized;

  /// Optional client identity reported during `initialize`.
  Map<String, dynamic>? get clientInfo => _clientInfo;

  /// Synchronous fast-path for protocol handshakes, cancellations, and `ping`
  /// so pipelined frames in a single stdin chunk preserve deterministic order
  /// while async tool/resource calls execute concurrently.
  ///
  /// Returns `(handled: true, response: ...)` when handled synchronously, or
  /// `(handled: false, response: null)` when async `_dispatchAsync` is needed.
  ({bool handled, McpJsonRpcResponse? response}) tryDispatchSync(
    McpJsonRpcRequest request,
  ) {
    switch (request.method) {
      case 'initialize':
        final result = _handleInitialize(request.params);
        if (request.isNotification) {
          return (handled: true, response: null);
        }
        return (
          handled: true,
          response: McpJsonRpcResponse.success(id: request.id, result: result),
        );
      case 'notifications/initialized':
        _initialized = true;
        return (handled: true, response: null);
      case 'notifications/cancelled':
        _handleCancelled(request.params);
        return (handled: true, response: null);
      case 'ping':
        if (request.isNotification) {
          return (handled: true, response: null);
        }
        return (
          handled: true,
          response: McpJsonRpcResponse.success(
            id: request.id,
            result: const {},
          ),
        );
      default:
        return (handled: false, response: null);
    }
  }

  /// Dispatches a decoded [McpJsonRpcRequest] and returns a [McpJsonRpcResponse],
  /// or `null` when the incoming message is a JSON-RPC notification.
  Future<McpJsonRpcResponse?> dispatch(McpJsonRpcRequest request) {
    final fast = tryDispatchSync(request);
    if (fast.handled) {
      return Future<McpJsonRpcResponse?>.value(fast.response);
    }
    return _dispatchAsync(request);
  }

  Future<McpJsonRpcResponse?> _dispatchAsync(McpJsonRpcRequest request) async {
    CancelToken? cancelToken;
    if (request.id != null) {
      cancelToken = CancelToken();
      _activeTokens[request.id!] = cancelToken;
    }

    try {
      final result = await _route(request, cancelToken: cancelToken);
      if (cancelToken != null && cancelToken.isCancelled) {
        return null;
      }
      if (request.isNotification || result == null) {
        return null;
      }
      return McpJsonRpcResponse.success(id: request.id, result: result);
    } on McpException catch (e) {
      if (cancelToken != null && cancelToken.isCancelled) {
        return null;
      }
      if (request.isNotification) {
        logger.warning(
          'McpDispatcher',
          'Notification "${request.method}" failed with MCP error ${e.code}: ${e.message}',
        );
        return null;
      }
      return McpJsonRpcResponse.failure(
        id: request.id,
        error: McpJsonRpcError.fromException(e),
      );
    } catch (e, st) {
      if (cancelToken != null && cancelToken.isCancelled) {
        return null;
      }
      logger.error(
        'McpDispatcher',
        'Unhandled exception while dispatching "${request.method}"',
        error: e,
        stackTrace: st,
      );
      if (request.isNotification) {
        return null;
      }
      return McpJsonRpcResponse.failure(
        id: request.id,
        error: McpJsonRpcError(
          code: McpErrorCodes.internalError,
          message: 'Internal server error: $e',
        ),
      );
    } finally {
      if (request.id != null) {
        _activeTokens.remove(request.id!);
      }
    }
  }

  Future<Map<String, dynamic>?> _route(
    McpJsonRpcRequest request, {
    CancelToken? cancelToken,
  }) async {
    switch (request.method) {
      case 'initialize':
        return _handleInitialize(request.params);
      case 'notifications/initialized':
        _initialized = true;
        return null;
      case 'notifications/cancelled':
        _handleCancelled(request.params);
        return null;
      case 'ping':
        return const {};
      case 'resources/list':
        return {'resources': registry.listResources()};
      case 'resources/read':
        return _handleResourcesRead(request.params);
      case 'tools/list':
        return {'tools': registry.listTools()};
      case 'tools/call':
        return _handleToolsCall(request.params, cancelToken: cancelToken);
      case 'prompts/list':
        return {'prompts': registry.listPrompts()};
      case 'prompts/get':
        return _handlePromptsGet(request.params);
      default:
        if (request.isNotification) {
          logger.warning(
            'McpDispatcher',
            'Ignoring unsupported notification method: ${request.method}',
          );
          return null;
        }
        throw McpException.methodNotFound(
          'Unknown MCP method: ${request.method}',
        );
    }
  }

  void _handleCancelled(Map<String, dynamic>? params) {
    final requestId = params?['requestId'] ?? params?['id'];
    if (requestId != null) {
      final token = _activeTokens[requestId];
      token?.cancel();
    }
  }

  Map<String, dynamic> _handleInitialize(Map<String, dynamic>? params) {
    _initialized = true;
    final rawClientInfo = params?['clientInfo'];
    if (rawClientInfo is Map<String, dynamic>) {
      _clientInfo = Map<String, dynamic>.unmodifiable(rawClientInfo);
    }

    return {
      'protocolVersion': protocolVersion,
      'capabilities': {
        'resources': {'subscribe': false, 'listChanged': false},
        'tools': {'listChanged': false},
        'prompts': {'listChanged': false},
      },
      'serverInfo': {
        'name': serverName,
        'version': serverVersion,
        'buildHash': buildHash,
      },
    };
  }

  Future<Map<String, dynamic>> _handleResourcesRead(
    Map<String, dynamic>? params,
  ) async {
    final uri = params?['uri'];
    if (uri is! String || uri.trim().isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "uri" must be a non-empty string for resources/read.',
      );
    }

    final content = await registry.readResource(uri);
    return {
      'contents': [content.toJson()],
    };
  }

  Future<Map<String, dynamic>> _handleToolsCall(
    Map<String, dynamic>? params, {
    CancelToken? cancelToken,
  }) async {
    final name = params?['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "name" must be a non-empty string for tools/call.',
      );
    }

    final rawArguments = params?['arguments'];
    if (rawArguments != null && rawArguments is! Map<String, dynamic>) {
      throw const McpException.invalidParams(
        'Parameter "arguments" must be a JSON object for tools/call.',
      );
    }

    final arguments =
        (rawArguments as Map<String, dynamic>?) ?? const <String, dynamic>{};

    Object? progressToken;
    final meta = params?['_meta'];
    if (meta is Map<String, dynamic>) {
      progressToken = meta['progressToken'];
    }

    void Function(double progress, double total)? onProgress;
    if (progressToken != null && onNotification != null) {
      onProgress = (progress, total) {
        onNotification!(
          McpJsonRpcRequest(
            method: 'notifications/progress',
            params: {
              'progressToken': progressToken,
              'progress': progress,
              'total': total,
            },
          ),
        );
      };
    }

    final result = await registry.callTool(
      name,
      arguments,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
    return result.toJson();
  }

  Future<Map<String, dynamic>> _handlePromptsGet(
    Map<String, dynamic>? params,
  ) async {
    final name = params?['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "name" must be a non-empty string for prompts/get.',
      );
    }

    final rawArguments = params?['arguments'];
    final stringArguments = <String, String>{};
    if (rawArguments != null) {
      if (rawArguments is! Map) {
        throw const McpException.invalidParams(
          'Parameter "arguments" must be a JSON object for prompts/get.',
        );
      }
      for (final entry in rawArguments.entries) {
        if (entry.key is! String) {
          throw const McpException.invalidParams(
            'Prompt argument keys must be strings.',
          );
        }
        final value = entry.value;
        stringArguments[entry.key as String] = value == null
            ? ''
            : value.toString();
      }
    }

    final result = await registry.getPrompt(name, stringArguments);
    return result.toJson();
  }
}
