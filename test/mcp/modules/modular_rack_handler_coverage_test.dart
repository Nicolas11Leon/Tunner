import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/modular_rack_mcp_module.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';

void main() {
  late Directory workspace;
  late TunnerHeadlessFacade facade;
  late McpDispatcher dispatcher;
  var requestId = 0;

  setUp(() async {
    workspace = Directory.systemTemp.createTempSync('rack_handlers_coverage_');
    facade = TunnerHeadlessFacade.create(workspaceDirectory: workspace);
    final registry = McpRegistry()
      ..registerModule(ModularRackMcpModule(facade));
    dispatcher = McpDispatcher(registry: registry);
    await dispatcher.dispatch(
      const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
    );
  });

  tearDown(() {
    facade.dispose();
    if (workspace.existsSync()) workspace.deleteSync(recursive: true);
  });

  Future<McpJsonRpcResponse> callRaw(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    final response = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: ++requestId,
        method: 'tools/call',
        params: {'name': name, 'arguments': arguments},
      ),
    );
    return response!;
  }

  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    final response = await callRaw(name, arguments);
    expect(response.isError, isFalse, reason: response.error?.message);
    return response.result!['structuredData'] as Map<String, dynamic>;
  }

  void expectToolError(McpJsonRpcResponse response) {
    expect(
      response.isError || response.result?['isError'] == true,
      isTrue,
      reason: response.error?.message,
    );
  }

  Future<void> addSource() async {
    await call('tunner_rack_add_module', {
      'module_type': 'vocal_autotune',
      'custom_id': 'coverage_source',
    });
  }

  group('Modular Rack handler errors', () {
    test('rejects malformed module and missing lifecycle targets', () async {
      final unknownType = await callRaw('tunner_rack_add_module', {
        'module_type': 'not_a_module',
      });
      expectToolError(unknownType);

      final blankId = await callRaw('tunner_rack_remove_module', {
        'module_id': '  ',
      });
      expectToolError(blankId);

      final missingModule = await callRaw('tunner_rack_set_module_power', {
        'module_id': 'absent',
        'is_powered_on': true,
      });
      expectToolError(missingModule);

      final missingPreset = await callRaw('tunner_rack_load_preset', {
        'preset_name': 'does_not_exist',
      });
      expectToolError(missingPreset);
    });

    test(
      'distinguishes missing destinations, ports, and connections',
      () async {
        await addSource();
        final incomplete = await callRaw('tunner_rack_patch_ports', {
          'source_module_id': 'coverage_source',
          'source_port_id': 'tuned_out',
        });
        expectToolError(incomplete);

        final sourceMissing = await callRaw('tunner_rack_patch_ports', {
          'source_module_id': 'coverage_source',
          'source_port_id': 'missing_port',
          'dest_module_id': 'coverage_source',
          'dest_port_id': 'vocal_in',
        });
        expectToolError(sourceMissing);

        final connectionMissing = await callRaw(
          'tunner_rack_update_connection',
          {'connection_id': 'absent'},
        );
        expectToolError(connectionMissing);

        final unpatchMissing = await callRaw('tunner_rack_unpatch', {
          'connection_id': 'absent',
        });
        expectToolError(unpatchMissing);
      },
    );
  });

  group('Modular Rack signal handlers', () {
    test(
      'injects each supported event and reports defaults and broadcast',
      () async {
        await addSource();
        const source = {
          'source_module_id': 'coverage_source',
          'source_port_id': 'tuned_out',
        };
        final events = <(String, Map<String, dynamic>)>[
          (
            'temporal_clock',
            {'bpm': 121, 'tick_index': 3, 'is_downbeat': false},
          ),
          ('pitch_events', {'frequency_hz': 442, 'note_name': 'A4'}),
          ('tuning_calibration', {'reference_a4_hz': 442}),
          ('transport_control', {'command': 'stop'}),
          (
            'audio_pcm',
            {
              'samples': [0, 0.5, -0.5],
              'sample_rate': 48000,
            },
          ),
        ];

        for (final (type, payload) in events) {
          final result = await call('tunner_rack_inject_signal', {
            ...source,
            'signal_type': type,
            'payload': payload,
          });
          expect(result['dispatched'], isTrue, reason: type);
          expect(result['signalType'], isNotEmpty, reason: type);
          expect(result['broadcast'], isFalse, reason: type);
        }

        final broadcast = await call('tunner_rack_inject_signal', {
          ...source,
          'signal_type': 'temporal_clock',
          'broadcast': true,
          'payload': <String, dynamic>{},
        });
        expect(broadcast['broadcast'], isTrue);
        expect(broadcast['dispatched'], isTrue);
      },
    );

    test(
      'rejects an unknown event, invalid payload, and missing source',
      () async {
        await addSource();
        final unknown = await callRaw('tunner_rack_inject_signal', {
          'source_module_id': 'coverage_source',
          'source_port_id': 'tuned_out',
          'signal_type': 'unknown',
          'payload': <String, dynamic>{},
        });
        expectToolError(unknown);

        final badPayload = await callRaw('tunner_rack_inject_signal', {
          'source_module_id': 'coverage_source',
          'source_port_id': 'tuned_out',
          'signal_type': 'audio_pcm',
          'payload': [1, 2, 3],
        });
        expectToolError(badPayload);

        final missingSource = await callRaw('tunner_rack_inject_signal', {
          'source_module_id': 'missing',
          'source_port_id': 'out',
          'signal_type': 'audio_pcm',
          'payload': <String, dynamic>{},
        });
        expectToolError(missingSource);
      },
    );
  });

  group('Modular Rack topology handlers', () {
    test(
      'exports inline and to a file, then restores inline and from file',
      () async {
        await addSource();
        final inline = await call('tunner_rack_export_topology', {});
        expect(inline['modulesCount'], 1);
        expect(inline['topology'], isA<Map<String, dynamic>>());

        final exported = await call('tunner_rack_export_topology', {
          'output_path': 'nested/rack.json',
        });
        final output = File(exported['outputPath'] as String);
        expect(output.existsSync(), isTrue);
        expect(exported['bytesWritten'], greaterThan(0));

        final restoredInline = await call('tunner_rack_restore_topology', {
          'topology': inline['topology'],
        });
        expect(restoredInline['restored'], isTrue);
        expect(restoredInline['modulesCount'], 1);

        final restoredFile = await call('tunner_rack_restore_topology', {
          'file_path': 'nested/rack.json',
        });
        expect(restoredFile['restored'], isTrue);
        expect(restoredFile['modulesCount'], 1);
      },
    );

    test(
      'reports missing, malformed, non-object, and absent topology input',
      () async {
        final absent = await callRaw('tunner_rack_restore_topology', {});
        expectToolError(absent);

        final missingFile = await callRaw('tunner_rack_restore_topology', {
          'file_path': 'missing.json',
        });
        expectToolError(missingFile);

        File('${workspace.path}/broken.json').writeAsStringSync('{broken');
        final malformed = await callRaw('tunner_rack_restore_topology', {
          'file_path': 'broken.json',
        });
        expectToolError(malformed);

        File('${workspace.path}/array.json').writeAsStringSync(jsonEncode([1]));
        final nonObject = await callRaw('tunner_rack_restore_topology', {
          'file_path': 'array.json',
        });
        expectToolError(nonObject);
      },
    );
  });
}
