import '../logging/studio_logger.dart';
import 'mcp_build_info.dart';
import 'mcp_error_codes.dart';
import 'mcp_json_rpc_message.dart';
import 'mcp_primitives.dart';
import 'mcp_registry.dart';

/// JSON-RPC 2.0 request dispatcher compliant with the Model Context Protocol
/// specification (`2025-03-26` / `2025-06-18`).
class McpDispatcher {
  static const List<String> supportedProtocolVersions = [
    '2025-06-18',
    '2025-03-26',
    '2024-11-05',
  ];
  static const String protocolVersion = '2025-03-26';
  static const String defaultServerName = 'tunner-mcp-server';
  static const String defaultServerVersion = '1.0.0';

  final McpRegistry registry;
  final IStudioLogger logger;
  final String serverName;
  final String serverVersion;
  final String buildHash;
  final void Function(McpJsonRpcRequest notification)? onNotification;

  bool _initialized = false;
  String _negotiatedVersion = protocolVersion;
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

  /// Negotiated MCP protocol version.
  String get negotiatedVersion => _negotiatedVersion;

  /// Optional client identity reported during `initialize`.
  Map<String, dynamic>? get clientInfo => _clientInfo;

  /// Synchronous fast-path for protocol handshakes, cancellations, and `ping`.
  ({bool handled, McpJsonRpcResponse? response}) tryDispatchSync(
    McpJsonRpcRequest request,
  ) {
    // Lifecycle enforcement: Reject ordinary requests/notifications before initialize
    if (!_initialized &&
        request.method != 'initialize' &&
        request.method != 'notifications/initialized' &&
        request.method != 'ping') {
      if (request.isNotification) {
        return (handled: true, response: null);
      }
      return (
        handled: true,
        response: McpJsonRpcResponse.failure(
          id: request.id,
          error: const McpJsonRpcError(
            code: McpErrorCodes.invalidRequest,
            message:
                'Server not initialized. Must call "initialize" prior to other requests.',
          ),
        ),
      );
    }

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
          message: 'Internal error: $e',
        ),
      );
    } finally {
      if (request.id != null) {
        _activeTokens.remove(request.id);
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
    final clientVersion = params?['protocolVersion'];
    if (clientVersion is String && clientVersion.trim().isNotEmpty) {
      if (supportedProtocolVersions.contains(clientVersion.trim())) {
        _negotiatedVersion = clientVersion.trim();
      } else {
        // Fallback to highest common or server default
        _negotiatedVersion = protocolVersion;
      }
    }

    final rawClientInfo = params?['clientInfo'];
    if (rawClientInfo is Map<String, dynamic>) {
      _clientInfo = Map<String, dynamic>.unmodifiable(rawClientInfo);
    }

    return {
      'protocolVersion': _negotiatedVersion,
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
