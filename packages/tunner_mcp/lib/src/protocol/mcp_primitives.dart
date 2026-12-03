import 'dart:convert';

import 'package:meta/meta.dart';

import 'mcp_registry.dart';

/// Cooperative cancellation token for MCP request execution.
class CancelToken {
  bool _cancelled = false;

  /// Whether cancellation has been requested.
  bool get isCancelled => _cancelled;

  /// Requests cancellation.
  void cancel() {
    _cancelled = true;
  }
}

/// Content payload returned by reading an MCP Resource (`resources/read`).
@immutable
class McpResourceContent {
  final String uri;
  final String mimeType;
  final String? text;
  final String? blob;

  const McpResourceContent({
    required this.uri,
    required this.mimeType,
    this.text,
    this.blob,
  });

  factory McpResourceContent.text({
    required String uri,
    required String text,
    String mimeType = 'text/plain',
  }) {
    return McpResourceContent(uri: uri, mimeType: mimeType, text: text);
  }

  factory McpResourceContent.json({
    required String uri,
    required Object data,
    String mimeType = 'application/json',
  }) {
    return McpResourceContent(
      uri: uri,
      mimeType: mimeType,
      text: jsonEncode(data),
    );
  }

  factory McpResourceContent.blob({
    required String uri,
    required String base64Data,
    String mimeType = 'application/octet-stream',
  }) {
    return McpResourceContent(uri: uri, mimeType: mimeType, blob: base64Data);
  }

  /// Creates a resource link content payload with [mimeType] (Story #360).
  factory McpResourceContent.resourceLink({
    required String uri,
    required String mimeType,
  }) {
    return McpResourceContent(uri: uri, mimeType: mimeType);
  }

  Map<String, dynamic> toJson() => {
    'uri': uri,
    'mimeType': mimeType,
    if (text != null) 'text': text,
    if (blob != null) 'blob': blob,
  };
}

/// Registration contract for a read-only MCP Resource (`tunner://...`).
@immutable
class McpResourceDefinition {
  final String uri;
  final String name;
  final String description;
  final String mimeType;
  final Future<McpResourceContent> Function() reader;
  final Future<McpResourceContent> Function({
    Map<String, String>? queryParameters,
  })?
  queryReader;

  const McpResourceDefinition({
    required this.uri,
    required this.name,
    required this.description,
    required this.mimeType,
    required this.reader,
    this.queryReader,
  });

  /// Reads resource content, optionally accepting query parameters.
  Future<McpResourceContent> read({
    Map<String, String>? queryParameters,
  }) async {
    if (queryReader != null) {
      return queryReader!(queryParameters: queryParameters);
    }
    return reader();
  }

  Map<String, dynamic> toDescriptorJson() => {
    'uri': uri,
    'name': name,
    'description': description,
    'mimeType': mimeType,
  };
}

/// Result returned by executing an MCP Tool (`tools/call`), supporting `structuredContent` (Story #360).
@immutable
class McpToolResult {
  final List<Map<String, dynamic>> content;
  final Map<String, dynamic>? structuredData;
  final Map<String, dynamic>? structuredContent;
  final bool isError;

  const McpToolResult({
    required this.content,
    this.structuredData,
    this.structuredContent,
    this.isError = false,
  });

  /// Creates a successful JSON tool result with optional human-readable [summary].
  factory McpToolResult.json(Map<String, dynamic> data, {String? summary}) {
    return McpToolResult(
      content: [
        {'type': 'text', 'text': summary ?? jsonEncode(data)},
      ],
      structuredData: data,
      structuredContent: data,
      isError: false,
    );
  }

  /// Creates a successful plain-text tool result.
  factory McpToolResult.text(
    String text, {
    Map<String, dynamic>? structuredData,
    Map<String, dynamic>? structuredContent,
  }) {
    return McpToolResult(
      content: [
        {'type': 'text', 'text': text},
      ],
      structuredData: structuredData,
      structuredContent: structuredContent,
      isError: false,
    );
  }

  /// Creates a tool-level error result compliant with MCP (`isError: true`).
  factory McpToolResult.error(String message, {Map<String, dynamic>? details}) {
    return McpToolResult(
      content: [
        {'type': 'text', 'text': message},
      ],
      structuredData: details,
      structuredContent: details,
      isError: true,
    );
  }

  Map<String, dynamic> toJson() => {
    'content': content,
    if (structuredData != null) 'structuredData': structuredData,
    if (structuredContent != null) 'structuredContent': structuredContent,
    'isError': isError,
  };
}

/// Tool execution behavior annotations (Story #360).
@immutable
class McpToolAnnotations {
  final bool readOnlyHint;
  final bool destructiveHint;
  final bool idempotentHint;
  final bool openWorldHint;

  const McpToolAnnotations({
    this.readOnlyHint = false,
    this.destructiveHint = false,
    this.idempotentHint = false,
    this.openWorldHint = false,
  });

  Map<String, dynamic> toJson() => {
    'readOnlyHint': readOnlyHint,
    'destructiveHint': destructiveHint,
    'idempotentHint': idempotentHint,
    'openWorldHint': openWorldHint,
  };
}

/// Registration contract for an executable MCP Tool (`tunner_*`) supporting `outputSchema` and `annotations` (Story #360).
@immutable
class McpToolDefinition {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;
  final Map<String, dynamic>? outputSchema;
  final McpToolAnnotations? annotations;
  final Future<McpToolResult> Function(Map<String, dynamic> arguments) handler;
  final Future<McpToolResult> Function(
    Map<String, dynamic> arguments, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  })?
  advancedHandler;

  const McpToolDefinition({
    required this.name,
    required this.description,
    required this.inputSchema,
    this.outputSchema,
    this.annotations,
    required this.handler,
    this.advancedHandler,
  });

  /// Executes tool handler with optional cancellation and progress support.
  Future<McpToolResult> call(
    Map<String, dynamic> arguments, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  }) async {
    if (advancedHandler != null) {
      return advancedHandler!(
        arguments,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    }
    return handler(arguments);
  }

  Map<String, dynamic> toDescriptorJson() => {
    'name': name,
    'description': description,
    'inputSchema': inputSchema,
    if (outputSchema != null) 'outputSchema': outputSchema,
    if (annotations != null) 'annotations': annotations!.toJson(),
  };
}

/// Formal argument descriptor for an MCP Prompt template.
@immutable
class McpPromptArgument {
  final String name;
  final String description;
  final bool required;

  const McpPromptArgument({
    required this.name,
    required this.description,
    this.required = false,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': description,
    'required': required,
  };
}

/// Individual message entry returned by `prompts/get`.
@immutable
class McpPromptMessage {
  final String role;
  final String text;

  const McpPromptMessage({required this.role, required this.text});

  const McpPromptMessage.user(String text) : this(role: 'user', text: text);

  const McpPromptMessage.assistant(String text)
    : this(role: 'assistant', text: text);

  Map<String, dynamic> toJson() => {
    'role': role,
    'content': {'type': 'text', 'text': text},
  };
}

/// Resolved prompt payload returned by `prompts/get`.
@immutable
class McpPromptResult {
  final String description;
  final List<McpPromptMessage> messages;

  const McpPromptResult({required this.description, required this.messages});

  Map<String, dynamic> toJson() => {
    'description': description,
    'messages': messages.map((m) => m.toJson()).toList(growable: false),
  };
}

/// Registration contract for a guided MCP Prompt workflow.
@immutable
class McpPromptDefinition {
  final String name;
  final String description;
  final List<McpPromptArgument> arguments;
  final Future<McpPromptResult> Function(Map<String, String> arguments) builder;

  const McpPromptDefinition({
    required this.name,
    required this.description,
    this.arguments = const [],
    required this.builder,
  });

  Map<String, dynamic> toDescriptorJson() => {
    'name': name,
    'description': description,
    'arguments': arguments.map((a) => a.toJson()).toList(growable: false),
  };
}

/// Modular feature registration interface implemented by each domain MCP module.
abstract interface class IMcpFeatureModule {
  /// Unique human-readable module identifier (e.g., `core_audio`, `notation_editor`).
  String get moduleName;

  /// Registers all Resources, Tools, and Prompts owned by this module into [registry].
  void register(McpRegistry registry);
}
