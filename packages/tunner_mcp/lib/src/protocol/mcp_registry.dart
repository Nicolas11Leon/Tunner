import 'mcp_error_codes.dart';
import 'mcp_primitives.dart';

/// Central registry for MCP Resources, Tools, Prompts, and domain feature modules.
class McpRegistry {
  final Map<String, McpResourceDefinition> _resources = {};
  final Map<String, McpToolDefinition> _tools = {};
  final Map<String, McpPromptDefinition> _prompts = {};
  final Set<String> _registeredModules = {};

  int get resourceCount => _resources.length;
  int get toolCount => _tools.length;
  int get promptCount => _prompts.length;
  List<String> get registeredModules => List.unmodifiable(_registeredModules);

  bool hasResource(String uri) => _resources.containsKey(uri);
  bool hasTool(String name) => _tools.containsKey(name);
  bool hasPrompt(String name) => _prompts.containsKey(name);

  /// Registers a read-only MCP Resource, rejecting duplicate URIs.
  void registerResource(McpResourceDefinition definition) {
    if (definition.uri.trim().isEmpty) {
      throw ArgumentError.value(
        definition.uri,
        'definition.uri',
        'Resource URI must not be empty.',
      );
    }
    if (_resources.containsKey(definition.uri)) {
      throw ArgumentError(
        'Duplicate MCP resource URI registered: ${definition.uri}',
      );
    }
    _resources[definition.uri] = definition;
  }

  /// Registers an executable MCP Tool, rejecting duplicate tool names.
  void registerTool(McpToolDefinition definition) {
    if (definition.name.trim().isEmpty) {
      throw ArgumentError.value(
        definition.name,
        'definition.name',
        'Tool name must not be empty.',
      );
    }
    if (_tools.containsKey(definition.name)) {
      throw ArgumentError(
        'Duplicate MCP tool name registered: ${definition.name}',
      );
    }
    _tools[definition.name] = definition;
  }

  /// Registers a guided MCP Prompt, rejecting duplicate prompt names.
  void registerPrompt(McpPromptDefinition definition) {
    if (definition.name.trim().isEmpty) {
      throw ArgumentError.value(
        definition.name,
        'definition.name',
        'Prompt name must not be empty.',
      );
    }
    if (_prompts.containsKey(definition.name)) {
      throw ArgumentError(
        'Duplicate MCP prompt name registered: ${definition.name}',
      );
    }
    _prompts[definition.name] = definition;
  }

  /// Registers all primitives exposed by [module], preventing duplicate module names.
  void registerModule(IMcpFeatureModule module) {
    final name = module.moduleName.trim();
    if (name.isEmpty) {
      throw ArgumentError('MCP feature module name must not be empty.');
    }
    if (_registeredModules.contains(name)) {
      throw ArgumentError('Duplicate MCP feature module registered: $name');
    }
    _registeredModules.add(name);
    module.register(this);
  }

  /// Returns all registered Resource descriptors for `resources/list`.
  List<Map<String, dynamic>> listResources() {
    return _resources.values
        .map((r) => r.toDescriptorJson())
        .toList(growable: false);
  }

  /// Reads the content of the Resource identified by [fullUri].
  Future<McpResourceContent> readResource(String fullUri) async {
    final parsed = Uri.parse(fullUri);
    final baseUri = '${parsed.scheme}://${parsed.authority}${parsed.path}';
    final definition = _resources[baseUri] ?? _resources[fullUri];
    if (definition == null) {
      throw McpException.fileNotFound('MCP resource not found: $fullUri');
    }
    return definition.read(queryParameters: parsed.queryParameters);
  }

  /// Returns all registered Tool descriptors for `tools/list`.
  List<Map<String, dynamic>> listTools() {
    return _tools.values
        .map((t) => t.toDescriptorJson())
        .toList(growable: false);
  }

  /// Validates [arguments] against the tool's `inputSchema` (Story #360).
  /// Returns `null` when valid, or an error message string when invalid.
  String? validateToolArguments(
    McpToolDefinition definition,
    Map<String, dynamic> arguments,
  ) {
    final schema = definition.inputSchema;
    final properties = schema['properties'];
    final requiredProps = schema['required'];

    if (requiredProps is List) {
      for (final req in requiredProps) {
        if (req is String && !arguments.containsKey(req)) {
          return 'Missing required parameter: "$req"';
        }
      }
    }

    if (properties is Map<String, dynamic>) {
      for (final entry in arguments.entries) {
        final key = entry.key;
        final val = entry.value;
        final propSchema = properties[key];

        if (propSchema is Map<String, dynamic>) {
          // Check type
          final expectedType = propSchema['type'];
          if (expectedType == 'string' && val is! String) {
            return 'Parameter "$key" must be of type string.';
          } else if (expectedType == 'integer' &&
              val is! int &&
              val is! double) {
            return 'Parameter "$key" must be of type integer/number.';
          } else if (expectedType == 'number' && val is! num) {
            return 'Parameter "$key" must be of type number.';
          } else if (expectedType == 'boolean' && val is! bool) {
            return 'Parameter "$key" must be of type boolean.';
          } else if (expectedType == 'array' && val is! List) {
            return 'Parameter "$key" must be of type array.';
          } else if (expectedType == 'object' && val is! Map) {
            return 'Parameter "$key" must be of type object.';
          }

          // Check enum
          final enumValues = propSchema['enum'];
          if (enumValues is List && !enumValues.contains(val)) {
            return 'Parameter "$key" has invalid value "$val". Allowed: $enumValues';
          }

          // Check minimum / maximum
          if (val is num) {
            final min = propSchema['minimum'];
            if (min is num && val < min) {
              return 'Parameter "$key" ($val) is less than minimum ($min).';
            }
            final max = propSchema['maximum'];
            if (max is num && val > max) {
              return 'Parameter "$key" ($val) exceeds maximum ($max).';
            }
          }
        }
      }
    }

    return null;
  }

  /// Executes the Tool identified by [name] with validated [arguments] (Story #360).
  Future<McpToolResult> callTool(
    String name,
    Map<String, dynamic> arguments, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  }) async {
    final definition = _tools[name];
    if (definition == null) {
      throw McpException.methodNotFound('MCP tool not found: $name');
    }

    // Validate inputSchema
    final validationError = validateToolArguments(definition, arguments);
    if (validationError != null) {
      return McpToolResult.error(validationError);
    }

    return definition.call(
      arguments,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  /// Returns all registered Prompt descriptors for `prompts/list`.
  List<Map<String, dynamic>> listPrompts() {
    return _prompts.values
        .map((p) => p.toDescriptorJson())
        .toList(growable: false);
  }

  /// Resolves the Prompt identified by [name] with [arguments].
  Future<McpPromptResult> getPrompt(
    String name,
    Map<String, String> arguments,
  ) async {
    final definition = _prompts[name];
    if (definition == null) {
      throw McpException.methodNotFound('MCP prompt not found: $name');
    }

    for (final arg in definition.arguments) {
      if (arg.required) {
        final value = arguments[arg.name];
        if (value == null || value.trim().isEmpty) {
          throw McpException.invalidParams(
            'Missing required argument "${arg.name}" for prompt "$name".',
          );
        }
      }
    }

    return definition.builder(arguments);
  }
}
