import 'package:flutter_test/flutter_test.dart';
import 'package:tunner_mcp/src/protocol/mcp_dispatcher.dart';
import 'package:tunner_mcp/src/protocol/mcp_json_rpc_message.dart';
import 'package:tunner_mcp/src/protocol/mcp_primitives.dart';
import 'package:tunner_mcp/src/protocol/mcp_registry.dart';

void main() {
  group('A2-US-6.2 Protocolo MCP v2 (Story #360)', () {
    late McpRegistry registry;
    late McpDispatcher dispatcher;

    setUp(() {
      registry = McpRegistry();
      dispatcher = McpDispatcher(registry: registry);
    });

    test(
      '1. Negociación de versión de protocolo (2025-03-26 / 2025-06-18)',
      () async {
        final req = McpJsonRpcRequest(
          id: 1,
          method: 'initialize',
          params: {
            'protocolVersion': '2025-06-18',
            'clientInfo': {'name': 'test-client', 'version': '1.0'},
          },
        );

        final response = await dispatcher.dispatch(req);
        expect(response, isNotNull);
        expect(response!.result, isNotNull);
        expect(response.result!['protocolVersion'], equals('2025-06-18'));
        expect(dispatcher.isInitialized, isTrue);
        await dispatcher.dispatch(
          const McpJsonRpcRequest(method: 'notifications/initialized'),
        );
        expect(dispatcher.isInitialized, isTrue);
        expect(dispatcher.clientInfo?['name'], equals('test-client'));
      },
    );

    test('2. Fallback de versión ante versión no soportada', () async {
      final req = McpJsonRpcRequest(
        id: 1,
        method: 'initialize',
        params: {'protocolVersion': '2030-01-01'},
      );

      final response = await dispatcher.dispatch(req);
      expect(response!.result!['protocolVersion'], equals('2025-03-26'));
    });

    test(
      '3. Ciclo de vida: rechazo de peticiones antes de initialize',
      () async {
        final req = McpJsonRpcRequest(id: 1, method: 'tools/list');

        final response = await dispatcher.dispatch(req);
        expect(response, isNotNull);
        expect(response!.isError, isTrue);
        expect(response.error!.code, equals(-32600)); // Invalid Request
        expect(response.error!.message, contains('Server not initialized'));
      },
    );

    test(
      '4. Soporte de structuredContent, outputSchema y annotations en Tool',
      () async {
        registry.registerTool(
          McpToolDefinition(
            name: 'analyze_audio',
            description: 'Analyzes audio frame',
            inputSchema: {
              'type': 'object',
              'properties': {
                'frequency': {
                  'type': 'number',
                  'minimum': 20.0,
                  'maximum': 20000.0,
                },
              },
              'required': ['frequency'],
            },
            outputSchema: {
              'type': 'object',
              'properties': {
                'cents': {'type': 'number'},
              },
            },
            annotations: const McpToolAnnotations(
              readOnlyHint: true,
              idempotentHint: true,
            ),
            handler: (args) async {
              return McpToolResult.text(
                'Frequency analyzed',
                structuredContent: {'cents': 5.2, 'note': 'A4'},
              );
            },
          ),
        );

        // Initialize first
        await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 1,
            method: 'initialize',
            params: {'protocolVersion': '2025-03-26'},
          ),
        );
        await dispatcher.dispatch(
          const McpJsonRpcRequest(method: 'notifications/initialized'),
        );

        // Check tool descriptor has outputSchema and annotations
        final tools = registry.listTools();
        expect(tools.length, equals(1));
        expect(tools[0]['outputSchema'], isNotNull);
        final annotations = tools[0]['annotations'] as Map<String, dynamic>;
        expect(annotations['readOnlyHint'], isTrue);

        // Call tool successfully
        final callResp = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 2,
            method: 'tools/call',
            params: {
              'name': 'analyze_audio',
              'arguments': {'frequency': 440.0},
            },
          ),
        );

        expect(callResp, isNotNull);
        final structured =
            callResp!.result!['structuredContent'] as Map<String, dynamic>;
        expect(structured['cents'], equals(5.2));
        expect(callResp.result!['isError'], isFalse);
      },
    );

    test(
      '5. Validador de inputSchema (required, type, enum, minimum, maximum)',
      () async {
        registry.registerTool(
          McpToolDefinition(
            name: 'tune_instrument',
            description: 'Tunes instrument',
            inputSchema: {
              'type': 'object',
              'properties': {
                'instrument': {
                  'type': 'string',
                  'enum': ['guitar', 'violin'],
                },
                'targetHz': {
                  'type': 'number',
                  'minimum': 40.0,
                  'maximum': 1000.0,
                },
                'force': {'type': 'boolean'},
              },
              'required': ['instrument', 'targetHz'],
            },
            handler: (args) async => McpToolResult.text('Tuned'),
          ),
        );

        await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 1,
            method: 'initialize',
            params: {'protocolVersion': '2025-03-26'},
          ),
        );
        await dispatcher.dispatch(
          const McpJsonRpcRequest(method: 'notifications/initialized'),
        );

        // Missing required parameter
        var res = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 2,
            method: 'tools/call',
            params: {
              'name': 'tune_instrument',
              'arguments': {'instrument': 'guitar'},
            },
          ),
        );
        expect(res!.result!['isError'], isTrue);
        var content = res.result!['content'] as List<dynamic>;
        var firstItem = content[0] as Map<String, dynamic>;
        expect(firstItem['text'], contains('Missing required parameter'));

        // Invalid enum value
        res = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 3,
            method: 'tools/call',
            params: {
              'name': 'tune_instrument',
              'arguments': {'instrument': 'piano', 'targetHz': 440.0},
            },
          ),
        );
        expect(res!.result!['isError'], isTrue);
        content = res.result!['content'] as List<dynamic>;
        firstItem = content[0] as Map<String, dynamic>;
        expect(firstItem['text'], contains('invalid value'));

        // Out of minimum range
        res = await dispatcher.dispatch(
          const McpJsonRpcRequest(
            id: 4,
            method: 'tools/call',
            params: {
              'name': 'tune_instrument',
              'arguments': {'instrument': 'guitar', 'targetHz': 10.0},
            },
          ),
        );
        expect(res!.result!['isError'], isTrue);
        content = res.result!['content'] as List<dynamic>;
        firstItem = content[0] as Map<String, dynamic>;
        expect(firstItem['text'], contains('less than minimum'));
      },
    );

    test('6. Soporte de resource_link con mimeType para binarios', () {
      final resourceContent = McpResourceContent.resourceLink(
        uri: 'tunner://audio/sample.wav',
        mimeType: 'audio/wav',
      );

      expect(resourceContent.uri, equals('tunner://audio/sample.wav'));
      expect(resourceContent.mimeType, equals('audio/wav'));
      expect(resourceContent.text, isNull);
      expect(resourceContent.blob, isNull);

      final json = resourceContent.toJson();
      expect(json['uri'], equals('tunner://audio/sample.wav'));
      expect(json['mimeType'], equals('audio/wav'));
    });
  });
}
