// ignore_for_file: deprecated_member_use_from_same_package
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/synth_drone_mcp_module.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';

import '../../helpers/synthetic_sf2_builder.dart';

/// Servicio real con contadores: la ruta sincrona falla la prueba.
class _CountingSoundFontService extends SoundFontSynthesizerService {
  int syncLoadCalls = 0;
  int asyncLoadCalls = 0;

  @override
  void loadSoundFontFromBytes(Uint8List sf2Bytes) {
    syncLoadCalls++;
    throw StateError('El modulo MCP no debe usar la ruta sincrona.');
  }

  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) {
    asyncLoadCalls++;
    return super.loadSoundFontFromBytesAsync(sf2Bytes);
  }
}

void main() {
  late Directory workspace;
  late TunnerHeadlessFacade facade;
  late McpDispatcher dispatcher;
  late _CountingSoundFontService service;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('tunner_b4_sf2_');
    facade = TunnerHeadlessFacade.create(workspaceDirectory: workspace);
    service = _CountingSoundFontService();
    final registry = McpRegistry()
      ..registerModule(SynthDroneMcpModule(facade, soundFontService: service));
    dispatcher = McpDispatcher(registry: registry);
    await dispatcher.dispatch(
      const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
    );
  });

  tearDown(() async {
    facade.dispose();
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
  });

  Future<McpJsonRpcResponse> loadBank(String relativePath) async {
    final response = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: 1,
        method: 'tools/call',
        params: <String, dynamic>{
          'name': 'tunner_sf2_load_bank',
          'arguments': <String, dynamic>{'sf2FilePath': relativePath},
        },
      ),
    );
    return response!;
  }

  test(
    'tunner_sf2_load_bank parsea el banco por la ruta asincrona (Isolate)',
    () async {
      final samples = Int16List(200000);
      for (int i = 0; i < samples.length; i++) {
        samples[i] = (i * 131) % 65536 - 32768;
      }
      final sf2 = buildSyntheticSf2Bytes(
        bankName: 'Banco MCP B4',
        presetName: 'Arpa B4',
        patch: 46,
        samples: samples,
      );
      await File('${workspace.path}/banco_b4.sf2').writeAsBytes(sf2);

      final response = await loadBank('banco_b4.sf2');

      expect(response.error, isNull);
      final data = response.result!['structuredData'] as Map<String, dynamic>;
      expect(data['soundFontName'], 'Banco MCP B4');
      expect(data['activePatch'], 46);
      expect(service.asyncLoadCalls, 1);
      expect(service.syncLoadCalls, 0);
    },
  );

  test(
    'un .sf2 corrupto se reporta como error acustico y conserva el banco',
    () async {
      await File(
        '${workspace.path}/roto.sf2',
      ).writeAsBytes(Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]));
      final bankBefore = service.activeSoundFont;

      final response = await loadBank('roto.sf2');

      final result = response.result;
      final failed = response.error != null || result?['isError'] == true;
      expect(failed, isTrue);
      expect(service.asyncLoadCalls, 1);
      expect(service.syncLoadCalls, 0);
      expect(identical(service.activeSoundFont, bankBefore), isTrue);
    },
  );
}
