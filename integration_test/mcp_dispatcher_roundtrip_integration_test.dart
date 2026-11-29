// Prueba headless del dispatcher/bootstrap MCP.
//
// Instancia `TunnerHeadlessFacade`, registra las primitivas de servidor y los
// 17 módulos de dominio mediante `TunnerMcpBootstrap`, lista las herramientas
// y ejecuta la herramienta simple `tunner_server_health`, verificando la
// respuesta JSON-RPC 2.0 (encode -> decode).
//
// No usa widgets ni micrófono; se ejecuta con:
//   flutter test integration_test/mcp_dispatcher_roundtrip_integration_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  late Directory tempWorkspace;
  late TunnerHeadlessFacade facade;

  setUp(() {
    tempWorkspace = Directory.systemTemp.createTempSync('tunner_mcp_dispatch_');
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: tempWorkspace,
      logger: const NoOpStudioLogger(),
    );
  });

  tearDown(() {
    facade.dispose();
    if (tempWorkspace.existsSync()) {
      tempWorkspace.deleteSync(recursive: true);
    }
  });

  test(
    'bootstrap registra módulos, lista herramientas y ejecuta '
    'tunner_server_health vía JSON-RPC',
    () async {
      final registry = TunnerMcpBootstrap.createRegistry(
        facade: facade,
        headlessOnly: true,
      );
      final dispatcher = McpDispatcher(
        registry: registry,
        logger: const NoOpStudioLogger(),
      );

      // Registro de los 17 módulos de dominio sin colisiones.
      expect(
        registry.registeredModules.length,
        TunnerMcpBootstrap.expectedModuleCount,
      );
      expect(registry.hasTool('tunner_server_health'), isTrue);

      // Handshake initialize.
      final initResp = await dispatcher.dispatch(
        const McpJsonRpcRequest(
          id: 1,
          method: 'initialize',
          params: {
            'protocolVersion': '2024-11-05',
            'clientInfo': {'name': 'integration-test', 'version': '1.0.0'},
          },
        ),
      );
      expect(initResp, isNotNull);
      expect(initResp!.isError, isFalse);
      expect(initResp.result!['protocolVersion'], '2024-11-05');

      // tools/list.
      final listResp = await dispatcher.dispatch(
        const McpJsonRpcRequest(id: 2, method: 'tools/list'),
      );
      expect(listResp, isNotNull);
      expect(listResp!.isError, isFalse);
      final tools = listResp.result!['tools'] as List<dynamic>;
      expect(tools, isNotEmpty);
      final toolNames = tools
          .map((tool) => (tool as Map<String, dynamic>)['name'])
          .toSet();
      expect(toolNames, contains('tunner_server_health'));

      // tools/call con tunner_server_health (sin argumentos).
      final callResp = await dispatcher.dispatch(
        const McpJsonRpcRequest(
          id: 3,
          method: 'tools/call',
          params: {'name': 'tunner_server_health', 'arguments': <String, dynamic>{}},
        ),
      );
      expect(callResp, isNotNull);
      expect(callResp!.isError, isFalse);
      expect(callResp.result!['isError'], isFalse);
      final structured =
          callResp.result!['structuredData'] as Map<String, dynamic>;
      expect(structured['status'], 'ready');
      expect(structured['headlessOnly'], isTrue);

      // Verificación del wire format JSON-RPC 2.0 (encode -> decode).
      const codec = McpJsonRpcCodec();
      final encoded = codec.encode(callResp);
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      expect(decoded['jsonrpc'], '2.0');
      expect(decoded['id'], 3);
      expect(decoded.containsKey('error'), isFalse);
      final wireResult = decoded['result'] as Map<String, dynamic>;
      expect(wireResult['isError'], isFalse);
      expect(
        (wireResult['structuredData'] as Map<String, dynamic>)['status'],
        'ready',
      );
    },
  );
}
