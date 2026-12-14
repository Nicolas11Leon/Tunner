import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

Object? _schemaSample(Map<String, dynamic> schema) {
  final values = schema['enum'];
  if (values is List && values.isNotEmpty) return values.first;

  switch (schema['type']) {
    case 'string':
      return 'contract-value';
    case 'integer':
      return _numericSample(schema, integer: true);
    case 'number':
      return _numericSample(schema);
    case 'boolean':
      return false;
    case 'array':
      return <Object?>[];
    case 'object':
      return <String, Object?>{};
    default:
      return 'contract-value';
  }
}

num _numericSample(Map<String, dynamic> schema, {bool integer = false}) {
  final min = schema['minimum'];
  final max = schema['maximum'];
  final candidate = min is num
      ? min
      : max is num
      ? max
      : 1;
  if (integer) {
    return candidate.round();
  }
  return candidate;
}

Object? _invalidValue(Map<String, dynamic> schema) {
  switch (schema['type']) {
    case 'string':
      return 42;
    case 'integer':
    case 'number':
      return 'invalid';
    case 'boolean':
      return 1;
    case 'array':
      return <String, Object?>{};
    case 'object':
      return <Object?>[];
    default:
      return null;
  }
}

void main() {
  late Directory workspace;
  late TunnerHeadlessFacade facade;
  late McpRegistry registry;
  late McpDispatcher dispatcher;
  late List<Map<String, dynamic>> tools;
  var requestId = 0;

  Future<McpJsonRpcResponse> dispatch(
    String method, {
    Map<String, dynamic>? params,
  }) async {
    final response = await dispatcher.dispatch(
      McpJsonRpcRequest(id: requestId++, method: method, params: params),
    );
    expect(response, isNotNull, reason: '$method must reply to a request');
    return response!;
  }

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('tunner_qa07_contract_');
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: workspace,
      logger: const NoOpStudioLogger(),
    );
    registry = TunnerMcpBootstrap.createRegistry(
      facade: facade,
      headlessOnly: true,
    );
    dispatcher = McpDispatcher(
      registry: registry,
      logger: const NoOpStudioLogger(),
    );
    final initialized = await dispatch('initialize', params: const {});
    expect(initialized.isError, isFalse);
    final listResponse = await dispatch('tools/list');
    tools = (listResponse.result!['tools'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
  });

  tearDown(() async {
    facade.dispose();
    if (await workspace.exists()) await workspace.delete(recursive: true);
  });

  group('QA-07 JSON-RPC contracts for the complete MCP tool registry', () {
    test('publishes every registered tool with a consistent object schema', () {
      expect(
        registry.registeredModules,
        hasLength(TunnerMcpBootstrap.expectedModuleCount),
      );
      expect(tools, isNotEmpty);
      expect(tools, hasLength(registry.toolCount));

      final names = tools.map((tool) => tool['name']).toList();
      expect(names.toSet(), hasLength(names.length));

      for (final descriptor in tools) {
        final name = descriptor['name'];
        expect(name, isA<String>(), reason: 'Tool name: $name');
        expect((name as String).trim(), isNotEmpty);
        expect(descriptor['description'], isA<String>(), reason: name);
        expect(
          (descriptor['description'] as String).trim(),
          isNotEmpty,
          reason: name,
        );

        final schema = descriptor['inputSchema'];
        expect(schema, isA<Map<String, dynamic>>(), reason: name);
        final inputSchema = schema as Map<String, dynamic>;
        expect(inputSchema['type'], 'object', reason: name);
        final properties = inputSchema['properties'];
        expect(properties, isA<Map<String, dynamic>>(), reason: name);
        final outputSchema = descriptor['outputSchema'];
        if (outputSchema != null) {
          expect(outputSchema, isA<Map<String, dynamic>>(), reason: name);
          expect(
            (outputSchema as Map<String, dynamic>)['type'],
            'object',
            reason: '$name outputSchema',
          );
        }
        final required = inputSchema['required'];
        if (required != null) {
          expect(required, isA<List<dynamic>>(), reason: name);
          for (final property in required as List<dynamic>) {
            expect(property, isA<String>(), reason: name);
            expect(
              (properties as Map<String, dynamic>).containsKey(property),
              isTrue,
              reason: '$name requires undeclared property $property',
            );
          }
        }

        // The public descriptor must be safe to serialize over JSON-RPC.
        expect(() => jsonEncode(descriptor), returnsNormally, reason: name);
      }
    });

    test(
      'rejects non-object arguments for every published tool name',
      () async {
        for (final descriptor in tools) {
          final name = descriptor['name'] as String;
          final id = requestId++;
          final response = await dispatcher.dispatch(
            McpJsonRpcRequest(
              id: id,
              method: 'tools/call',
              params: {
                'name': name,
                'arguments': <Object?>['invalid'],
              },
            ),
          );

          expect(response, isNotNull, reason: name);
          expect(response!.id, id, reason: name);
          expect(
            response.error?.code,
            McpErrorCodes.invalidParams,
            reason: name,
          );
          final decoded =
              jsonDecode(const McpJsonRpcCodec().encode(response))
                  as Map<String, dynamic>;
          expect(
            decoded['jsonrpc'],
            McpJsonRpcCodec.jsonRpcVersion,
            reason: name,
          );
          expect(decoded['id'], id, reason: name);
          expect(decoded['error'], isA<Map<String, dynamic>>(), reason: name);
        }
      },
    );

    test(
      'reports each required argument omission as an MCP tool error',
      () async {
        for (final descriptor in tools) {
          final name = descriptor['name'] as String;
          final schema = descriptor['inputSchema'] as Map<String, dynamic>;
          final properties = schema['properties'] as Map<String, dynamic>;
          final required = (schema['required'] as List<dynamic>? ?? const [])
              .cast<String>();

          for (final omitted in required) {
            final arguments = <String, dynamic>{
              for (final other in required)
                if (other != omitted)
                  other: _schemaSample(
                    properties[other] is Map<String, dynamic>
                        ? properties[other] as Map<String, dynamic>
                        : const <String, dynamic>{},
                  ),
            };
            final id = requestId++;
            final response = await dispatcher.dispatch(
              McpJsonRpcRequest(
                id: id,
                method: 'tools/call',
                params: {'name': name, 'arguments': arguments},
              ),
            );

            expect(response, isNotNull, reason: '$name missing $omitted');
            expect(response!.id, id, reason: '$name missing $omitted');
            expect(response.error, isNull, reason: '$name missing $omitted');
            expect(response.result?['isError'], isTrue, reason: name);
            final content = response.result?['content'] as List<dynamic>;
            expect(
              (content.first as Map<String, dynamic>)['text'],
              contains('Missing required parameter: "$omitted"'),
              reason: name,
            );
          }
        }
      },
    );

    test(
      'rejects wrong primitive types declared by every input schema',
      () async {
        for (final descriptor in tools) {
          final name = descriptor['name'] as String;
          final schema = descriptor['inputSchema'] as Map<String, dynamic>;
          final properties = schema['properties'] as Map<String, dynamic>;
          final required = (schema['required'] as List<dynamic>? ?? const [])
              .cast<String>();

          for (final entry in properties.entries) {
            if (entry.value is! Map<String, dynamic>) continue;
            final propertySchema = entry.value as Map<String, dynamic>;
            final invalid = _invalidValue(propertySchema);
            if (invalid == null) continue;

            final arguments = <String, dynamic>{
              for (final requiredName in required)
                requiredName: _schemaSample(
                  properties[requiredName] is Map<String, dynamic>
                      ? properties[requiredName] as Map<String, dynamic>
                      : const <String, dynamic>{},
                ),
            };
            arguments[entry.key] = invalid;
            final id = requestId++;
            final response = await dispatcher.dispatch(
              McpJsonRpcRequest(
                id: id,
                method: 'tools/call',
                params: {'name': name, 'arguments': arguments},
              ),
            );

            expect(response, isNotNull, reason: '$name.${entry.key}');
            expect(response!.id, id, reason: '$name.${entry.key}');
            expect(response.error, isNull, reason: '$name.${entry.key}');
            expect(
              response.result?['isError'],
              isTrue,
              reason: '$name.${entry.key}',
            );
            final content = response.result?['content'] as List<dynamic>;
            expect(
              (content.first as Map<String, dynamic>)['text'],
              contains('Parameter "${entry.key}"'),
              reason: '$name.${entry.key}',
            );
          }
        }
      },
    );
  });
}
