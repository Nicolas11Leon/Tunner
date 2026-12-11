import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_error_codes.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

Uint8List _buildPcm16MonoWav({
  required List<double> samples,
  int sampleRate = 44100,
}) {
  final float32 = Float32List.fromList(
    samples.map((e) => e.toDouble()).toList(growable: false),
  );
  return CanonicalWavCodec.encodeInterleaved(
    samples: float32,
    sampleRate: sampleRate,
    numChannels: 1,
  );
}

Uint8List _buildSineWav({
  required double frequencyHz,
  double durationSeconds = 0.6,
  int sampleRate = 44100,
  double amplitude = 0.6,
}) {
  final count = (durationSeconds * sampleRate).round();
  final samples = List<double>.generate(
    count,
    (i) => math.sin(2.0 * math.pi * frequencyHz * (i / sampleRate)) * amplitude,
    growable: false,
  );
  return _buildPcm16MonoWav(samples: samples, sampleRate: sampleRate);
}

Uint8List _buildRhythmicToneWav({
  required double frequencyHz,
  double bpm = 124.0,
  double durationSeconds = 2.0,
  int sampleRate = 44100,
}) {
  final count = (durationSeconds * sampleRate).round();
  final beatSeconds = 60.0 / bpm;
  final samples = List<double>.generate(count, (i) {
    final t = i / sampleRate;
    final phase = (t % beatSeconds) / beatSeconds;
    final env = phase < 0.25 ? 1.0 : 0.25;
    final tone =
        math.sin(2.0 * math.pi * frequencyHz * t) +
        0.25 * math.sin(2.0 * math.pi * (frequencyHz * 2.0) * t);
    return (tone * 0.5 * env).clamp(-1.0, 1.0);
  }, growable: false);
  return _buildPcm16MonoWav(samples: samples, sampleRate: sampleRate);
}

void main() {
  late Directory tempWorkspace;
  late TunnerHeadlessFacade facade;
  late McpRegistry registry;
  late McpDispatcher dispatcher;
  int reqId = 1;

  Future<McpJsonRpcResponse> callToolRaw(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    final resp = await dispatcher.dispatch(
      McpJsonRpcRequest(
        id: reqId++,
        method: 'tools/call',
        params: {'name': name, 'arguments': arguments},
      ),
    );
    expect(resp, isNotNull);
    return resp!;
  }

  setUp(() async {
    tempWorkspace = await Directory.systemTemp.createTemp('tunner_us_2_5_');
    facade = TunnerHeadlessFacade.create(
      workspaceDirectory: tempWorkspace,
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
    await dispatcher.dispatch(
      const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
    );
  });

  tearDown(() async {
    facade.dispose();
    if (await tempWorkspace.exists()) {
      await tempWorkspace.delete(recursive: true);
    }
  });

  group('MCP-15: Sin datos fabricados ni dispositivos o archivos ficticios', () {
    test(
      'tunner_audio_select_device rechaza dispositivos inexistentes con isError: true y acepta validos',
      () async {
        final badIn = await callToolRaw('tunner_audio_select_device', {
          'direction': 'input',
          'deviceId': 'nonexistent_mic_999',
        });
        expect(badIn.error, isNull);
        expect(badIn.result!['isError'], isTrue);
        expect(
          facade.root.audioMatrixService.matrix.activeInputDevice.id,
          isNot('nonexistent_mic_999'),
        );

        final badOut = await callToolRaw('tunner_audio_select_device', {
          'direction': 'output',
          'deviceId': 'nonexistent_dac_999',
        });
        expect(badOut.error, isNull);
        expect(badOut.result!['isError'], isTrue);
        expect(
          facade.root.audioMatrixService.matrix.activeOutputDevice.id,
          isNot('nonexistent_dac_999'),
        );

        final goodIn = await callToolRaw('tunner_audio_select_device', {
          'direction': 'input',
          'deviceId': 'mock_scarlett_usb',
        });
        expect(goodIn.error, isNull);
        expect(goodIn.result!['isError'], isFalse);

        final goodOut = await callToolRaw('tunner_audio_select_device', {
          'direction': 'output',
          'deviceId': 'external_dac_usb',
        });
        expect(goodOut.error, isNull);
        expect(goodOut.result!['isError'], isFalse);
      },
    );

    test(
      'StudioAudioDeviceMatrixService rechaza dispositivos inexistentes directamente',
      () async {
        final service = StudioAudioDeviceMatrixService(
          outputEngine: MemoryStudioAudioEngine(),
          inputEngine: MemoryStudioAudioInputEngine(),
          headless: true,
        );
        addTearDown(service.dispose);

        await expectLater(
          service.selectInputDevice('ghost_input'),
          throwsArgumentError,
        );
        await expectLater(
          service.selectOutputDevice('ghost_output'),
          throwsArgumentError,
        );
      },
    );

    test(
      'tunner_audio_master_capture devuelve isError: true en headless sin reportar archivo inexistente',
      () async {
        final startResp = await callToolRaw('tunner_audio_master_capture', {
          'action': 'start',
          'destinationPath': 'recordings/phantom.wav',
        });
        expect(startResp.error, isNull);
        expect(startResp.result!['isError'], isTrue);
        expect(
          facade.root.audioMatrixService.matrix.isMasterRecording,
          isFalse,
        );
        expect(startResp.result.toString(), isNot(contains('filePath')));
        expect(
          File('${tempWorkspace.path}/recordings/phantom.wav').existsSync(),
          isFalse,
        );

        final stopResp = await callToolRaw('tunner_audio_master_capture', {
          'action': 'stop',
        });
        expect(stopResp.error, isNull);
        expect(stopResp.result!['isError'], isTrue);

        // Traversal debe seguir devolviendo securityViolation (-32002).
        final traversalResp = await callToolRaw('tunner_audio_master_capture', {
          'action': 'start',
          'destinationPath': '../outside_capture.wav',
        });
        expect(traversalResp.error?.code, McpErrorCodes.securityViolation);
      },
    );

    test(
      'tunner_export_pedagogical_report_pdf rechaza exportar sin sesion o evaluacion real',
      () async {
        final resp = await callToolRaw('tunner_export_pedagogical_report_pdf', {
          'outputPath': 'reports/fabricated_sample.pdf',
        });
        expect(resp.error, isNull);
        expect(resp.result!['isError'], isTrue);
        expect(
          File(
            '${tempWorkspace.path}/reports/fabricated_sample.pdf',
          ).existsSync(),
          isFalse,
        );
      },
    );

    test(
      'tunner_dj_analyze_track no inventa 120 bpm ni Abm ante silencio; devuelve indeterminate: true',
      () async {
        final silentSamples = List<double>.filled(44100 * 2, 0.0);
        final silentWav = _buildPcm16MonoWav(samples: silentSamples);
        final silentFile = File('${tempWorkspace.path}/silence.wav');
        await silentFile.writeAsBytes(silentWav, flush: true);

        final resp = await callToolRaw('tunner_dj_analyze_track', {
          'file_path': 'silence.wav',
        });
        expect(resp.error, isNull);
        expect(resp.result!['isError'], isFalse);

        final data = resp.result!['structuredData'] as Map<String, dynamic>;
        expect(data['indeterminate'], isTrue);
        expect(data['bpm'], isNull);
        expect(data['camelotKey'], isNull);
        expect(data['musicalKey'], isNull);

        // Con audio ritmico y tonal real si reporta datos determinados.
        final realWav = _buildRhythmicToneWav(frequencyHz: 440.0, bpm: 124.0);
        final realFile = File('${tempWorkspace.path}/real_track.wav');
        await realFile.writeAsBytes(realWav, flush: true);

        final realResp = await callToolRaw('tunner_dj_analyze_track', {
          'file_path': 'real_track.wav',
        });
        expect(realResp.error, isNull);
        expect(realResp.result!['isError'], isFalse);
        final realData =
            realResp.result!['structuredData'] as Map<String, dynamic>;
        expect(realData['indeterminate'], isFalse);
        expect((realData['bpm'] as num).toDouble(), greaterThan(0));
        expect(realData['camelotKey'], isA<String>());
      },
    );
  });

  group('MCP-18: Validacion estricta RIFF/fmt/data en tunner_transcribe_wav', () {
    test(
      'WAV truncado, corrupto o de puro silencio devuelve isError: true y nunca hasResult: true con 0 notas',
      () async {
        // 1. WAV con cabecera valida declarando 1 segundo pero truncado a 100 bytes.
        final fullWav = _buildSineWav(frequencyHz: 440.0, durationSeconds: 1.0);
        final truncatedWav = fullWav.sublist(0, 100);

        final truncResp = await callToolRaw('tunner_transcribe_wav', {
          'audioBase64': base64Encode(truncatedWav),
          'title': 'Truncated WAV',
        });
        expect(truncResp.error, isNull);
        expect(truncResp.result!['isError'], isTrue);
        expect(truncResp.result!['structuredData'], isNull);

        // 2. Buffer sin cabecera RIFF/WAVE.
        final garbageResp = await callToolRaw('tunner_transcribe_wav', {
          'audioBase64': base64Encode(Uint8List(128)),
        });
        expect(garbageResp.error, isNull);
        expect(garbageResp.result!['isError'], isTrue);

        // 3. WAV valido estructuralmente pero 100% silencio (0 notas transcritas).
        final zeroWav = _buildPcm16MonoWav(
          samples: List<double>.filled(44100, 0.0),
        );
        final zeroResp = await callToolRaw('tunner_transcribe_wav', {
          'audioBase64': base64Encode(zeroWav),
        });
        expect(zeroResp.error, isNull);
        expect(zeroResp.result!['isError'], isTrue);
        final zeroData =
            zeroResp.result!['structuredData'] as Map<String, dynamic>?;
        expect(zeroData?['hasResult'], isNot(true));

        // 4. WAV valido con nota real 440 Hz si transcribe con exito.
        final validResp = await callToolRaw('tunner_transcribe_wav', {
          'audioBase64': base64Encode(fullWav),
          'title': 'Valid A4',
        });
        expect(validResp.error, isNull);
        expect(validResp.result!['isError'], isFalse);
        final validData =
            validResp.result!['structuredData'] as Map<String, dynamic>;
        expect(validData['hasResult'], isTrue);
        expect((validData['totalNotes'] as int), greaterThanOrEqualTo(1));
      },
    );
  });

  group('MCP-27: Validacion estricta de frecuencia, temperamentos y fracciones DSL', () {
    test(
      'tunner_frequency_to_note y tunner_analyze_harmonics_wav rechazan 1e308 Hz y rango fuera de [27.5, 4186.01]',
      () async {
        for (final badFreq in <double>[
          1e308,
          double.infinity,
          double.nan,
          0.0,
          -440.0,
          27.4,
          4186.02,
        ]) {
          final resp = await callToolRaw('tunner_frequency_to_note', {
            'frequencyHz': badFreq,
          });
          expect(
            resp.error?.code == McpErrorCodes.invalidParams ||
                resp.result?['isError'] == true,
            isTrue,
            reason:
                'Expected invalidParams or isError=true for frequencyHz=$badFreq',
          );
        }

        // Fronteras validas A0 (27.5 Hz) y C8 (~4186.01 Hz).
        final a0Resp = await callToolRaw('tunner_frequency_to_note', {
          'frequencyHz': 27.5,
        });
        expect(a0Resp.error, isNull);
        expect(a0Resp.result!['isError'], isFalse);

        final c8Resp = await callToolRaw('tunner_frequency_to_note', {
          'frequencyHz': 4186.0,
        });
        expect(c8Resp.error, isNull);
        expect(c8Resp.result!['isError'], isFalse);

        // fundamentalHz fuera de rango en tunner_analyze_harmonics_wav.
        final sineWav = _buildSineWav(frequencyHz: 440.0);
        final wavFile = File('${tempWorkspace.path}/harm_test.wav');
        await wavFile.writeAsBytes(sineWav, flush: true);

        final badHarm = await callToolRaw('tunner_analyze_harmonics_wav', {
          'wavFilePath': 'harm_test.wav',
          'fundamentalHz': 1e308,
        });
        expect(
          badHarm.error?.code == McpErrorCodes.invalidParams ||
              badHarm.result?['isError'] == true,
          isTrue,
        );
      },
    );

    test(
      'tuner_acoustic rechaza temperamento inexistente en lugar de caer a equal',
      () async {
        final freqResp = await callToolRaw('tunner_frequency_to_note', {
          'frequencyHz': 440.0,
          'temperamentId': 'temperamento_inexistente',
        });
        expect(freqResp.error?.code, McpErrorCodes.invalidParams);

        final tableResp = await callToolRaw('tunner_temperament_table', {
          'temperamentId': 'temperamento_inexistente',
        });
        expect(tableResp.error?.code, McpErrorCodes.invalidParams);

        final sineWav = _buildSineWav(frequencyHz: 440.0);
        final wavFile = File('${tempWorkspace.path}/temp_test.wav');
        await wavFile.writeAsBytes(sineWav, flush: true);

        final detectResp = await callToolRaw('tunner_detect_pitch_wav', {
          'wavFilePath': 'temp_test.wav',
          'temperamentId': 'temperamento_inexistente',
        });
        expect(detectResp.error?.code, McpErrorCodes.invalidParams);
      },
    );

    test(
      'dsl_terminal rechaza fracciones invalidas como 1/0 en pitch_math, validate y execute',
      () async {
        for (final badFrac in <String>['1/0', '0/4', '-1/4', 'abc', '1/0/2']) {
          final mathResp = await callToolRaw('tunner_dsl_pitch_math', {
            'fraction': badFrac,
            'bpm': 120.0,
          });
          expect(
            mathResp.error?.code,
            McpErrorCodes.invalidParams,
            reason: 'Expected invalidParams for fraction="$badFrac"',
          );
        }

        final badRefResp = await callToolRaw('tunner_dsl_pitch_math', {
          'pitch': 'A4',
          'referencePitchHz': 1e308,
        });
        expect(
          badRefResp.error?.code == McpErrorCodes.invalidParams ||
              badRefResp.result?['isError'] == true,
          isTrue,
        );

        final badPitchResp = await callToolRaw('tunner_dsl_pitch_math', {
          'pitch': 'NOT_A_PITCH',
        });
        expect(
          badPitchResp.error?.code == McpErrorCodes.invalidParams ||
              badPitchResp.result?['isError'] == true,
          isTrue,
        );

        // Validacion y ejecucion de script con 1/0 deben fallar explicitamente.
        final valResp = await callToolRaw('tunner_dsl_validate', {
          'sourceCode': 'tempo 120;\nnote C4 1/0;\n',
        });
        expect(valResp.error, isNull);
        expect((valResp.result!['structuredData'] as Map)['isValid'], isFalse);

        final execResp = await callToolRaw('tunner_dsl_execute', {
          'sourceCode': 'tempo 120;\nnote C4 1/0;\n',
          'dryRun': true,
        });
        expect(execResp.error?.code, McpErrorCodes.dslExecutionError);
      },
    );
  });
}
