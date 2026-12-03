import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

class _FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _FakePathProviderPlatform(this.tempDir);

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationSupportPath() async => tempDir.path;

  @override
  Future<String?> getLibraryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;

  @override
  Future<String?> getApplicationCachePath() async => tempDir.path;

  @override
  Future<String?> getDownloadsPath() async => tempDir.path;

  @override
  Future<List<String>?> getExternalCachePaths() async => [tempDir.path];

  @override
  Future<String?> getExternalStoragePath() async => tempDir.path;

  @override
  Future<List<String>?> getExternalStoragePaths({dynamic type}) async => [
    tempDir.path,
  ];
}

Uint8List _synthesizeWav({
  required List<
    ({double freqHz, double durationSec, double amplitude, double noiseAmp})
  >
  events,
  int sampleRate = 44100,
}) {
  final counts = events
      .map((e) => (e.durationSec * sampleRate).round())
      .toList();
  final totalSamples = counts.fold<int>(0, (a, b) => a + b);
  final dataSize = totalSamples * 2;
  final bytes = ByteData(44 + dataSize);

  void writeAscii(int offset, String s) {
    for (int i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);

  final rng = math.Random(42);
  int offset = 0;
  double phase = 0.0;
  for (int idx = 0; idx < events.length; idx++) {
    final ev = events[idx];
    final count = counts[idx];
    final phaseInc = 2.0 * math.pi * ev.freqHz / sampleRate;
    for (int i = 0; i < count; i++) {
      // Gentle envelope at boundaries to avoid clicks
      double env = 1.0;
      const rampSamples = 220;
      if (i < rampSamples) {
        env = i / rampSamples;
      } else if (i > count - rampSamples) {
        env = (count - i) / rampSamples;
      }
      final tone = ev.freqHz > 0 ? math.sin(phase) * ev.amplitude * env : 0.0;
      final noise = ev.noiseAmp > 0
          ? (rng.nextDouble() * 2.0 - 1.0) * ev.noiseAmp
          : 0.0;
      final sample = (tone + noise).clamp(-1.0, 1.0);
      phase += phaseInc;
      bytes.setInt16(
        44 + (offset + i) * 2,
        (sample * 32767.0).round().clamp(-32768, 32767),
        Endian.little,
      );
    }
    offset += count;
  }

  return bytes.buffer.asUint8List();
}

Map<String, dynamic> _decodeToolJson(McpJsonRpcResponse resp) {
  final content = resp.result!['content'] as List<dynamic>;
  final first = content.first as Map<String, dynamic>;
  return jsonDecode(first['text'] as String) as Map<String, dynamic>;
}

void main() {
  group('A2-US-7.4 (#371): Tempo, Key, Per-Note Confidence & MCP Tool', () {
    test(
      'estimates tempo (estimatedBpm) and key (estimatedKey) automatically when bpm is omitted',
      () {
        // C major arpeggio / melody at 90 BPM (each quarter note = 0.6667 s)
        // C4 (261.63), E4 (329.63), G4 (392.00), C5 (523.25), G4, E4, C4
        const beatSec = 60.0 / 90.0;
        final wavBytes = _synthesizeWav(
          events: [
            (
              freqHz: 261.63,
              durationSec: beatSec * 0.85,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 329.63,
              durationSec: beatSec * 0.85,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 392.00,
              durationSec: beatSec * 0.85,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 523.25,
              durationSec: beatSec * 0.85,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 392.00,
              durationSec: beatSec * 0.85,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 261.63,
              durationSec: beatSec * 1.5,
              amplitude: 0.75,
              noiseAmp: 0.0,
            ),
          ],
        );

        const pipeline = UnifiedTranscriptionPipeline();
        final result = pipeline.transcribeWavBytes(
          wavBytes: wavBytes,
          mode: TranscriptionSourceMode.voice,
        );

        expect(result.estimatedBpm, inInclusiveRange(82, 98));
        expect(result.score.baseBpm, equals(result.estimatedBpm));
        expect(result.estimatedKey, equals('C major'));
        expect(result.summary, isNotEmpty);
      },
    );

    test(
      'computes per-note confidence (0..1) and flags uncertainSpans for noisy/detuned notes',
      () {
        // Note 1: clean A4 (440 Hz, 400 ms)
        // Note 2: heavily detuned & noisy (~453 Hz, +50 cents, noiseAmp 0.08, 180 ms)
        // Note 3: clean C5 (523.25 Hz, 400 ms)
        final wavBytes = _synthesizeWav(
          events: const [
            (freqHz: 440.0, durationSec: 0.40, amplitude: 0.75, noiseAmp: 0.0),
            (freqHz: 0.0, durationSec: 0.10, amplitude: 0.0, noiseAmp: 0.0),
            (freqHz: 453.0, durationSec: 0.18, amplitude: 0.40, noiseAmp: 0.08),
            (freqHz: 0.0, durationSec: 0.10, amplitude: 0.0, noiseAmp: 0.0),
            (freqHz: 523.25, durationSec: 0.40, amplitude: 0.75, noiseAmp: 0.0),
          ],
        );

        const pipeline = UnifiedTranscriptionPipeline();
        final result = pipeline.transcribeWavBytes(
          wavBytes: wavBytes,
          bpm: 120,
          mode: TranscriptionSourceMode.instrument,
        );

        final pitched = result.segments.where((s) => s.isPitched).toList();
        expect(pitched.length, greaterThanOrEqualTo(3));
        for (final seg in pitched) {
          expect(seg.confidence, inInclusiveRange(0.0, 1.0));
        }

        expect(result.averageConfidence, inInclusiveRange(0.0, 1.0));
        expect(result.uncertainSpans, isNotEmpty);
        expect(pitched.first.confidence, greaterThan(0.75));
      },
    );

    test(
      'supports TranscriptionSourceMode profiles (voice, hum, whistle, instrument) uniformly',
      () {
        // High whistle tone ~1568 Hz (G6)
        final whistleWav = _synthesizeWav(
          events: const [
            (
              freqHz: 1567.98,
              durationSec: 0.45,
              amplitude: 0.65,
              noiseAmp: 0.0,
            ),
            (freqHz: 0.0, durationSec: 0.05, amplitude: 0.0, noiseAmp: 0.0),
            (
              freqHz: 1760.00,
              durationSec: 0.45,
              amplitude: 0.65,
              noiseAmp: 0.0,
            ),
          ],
        );

        const pipeline = UnifiedTranscriptionPipeline();
        final whistleResult = pipeline.transcribeWavBytes(
          wavBytes: whistleWav,
          mode: TranscriptionSourceMode.whistle,
        );
        expect(whistleResult.mode, equals(TranscriptionSourceMode.whistle));
        expect(whistleResult.totalNotes, greaterThanOrEqualTo(2));

        // Hum mode rejects whistle-band frequencies (> 800 Hz)
        final humRejected = pipeline.transcribeWavBytes(
          wavBytes: whistleWav,
          mode: TranscriptionSourceMode.hum,
        );
        expect(humRejected.totalNotes, equals(0));
      },
    );

    test(
      'MCP tunner_transcribe_audio is available in both default and composition toolsets and loads ScoreSession',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_7_4_mcp_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir);

        final facade = TunnerHeadlessFacade.create(
          workspaceDirectory: tempDir,
          logger: const NoOpStudioLogger(),
        );
        addTearDown(facade.dispose);

        // Verify in both 'all' and 'composition' toolsets
        for (final toolset in ['all', 'composition']) {
          final registry = TunnerMcpBootstrap.createRegistry(
            facade: facade,
            headlessOnly: true,
            toolset: toolset,
          );
          final dispatcher = McpDispatcher(
            registry: registry,
            logger: const NoOpStudioLogger(),
          );
          await dispatcher.dispatch(
            const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
          );

          final listResp = await dispatcher.dispatch(
            const McpJsonRpcRequest(id: 1, method: 'tools/list'),
          );
          final tools = (listResp!.result!['tools'] as List)
              .cast<Map<String, dynamic>>();
          final toolNames = tools.map((t) => t['name'] as String).toSet();
          expect(
            toolNames,
            contains('tunner_transcribe_audio'),
            reason: 'tunner_transcribe_audio missing in toolset=$toolset',
          );
        }

        // Call tunner_transcribe_audio with wavBase64 in composition toolset
        final registry = TunnerMcpBootstrap.createRegistry(
          facade: facade,
          headlessOnly: true,
          toolset: 'composition',
        );
        final dispatcher = McpDispatcher(
          registry: registry,
          logger: const NoOpStudioLogger(),
        );
        await dispatcher.dispatch(
          const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
        );

        const beatSec = 60.0 / 100.0;
        final wavBytes = _synthesizeWav(
          events: [
            (
              freqHz: 220.0,
              durationSec: beatSec * 0.85,
              amplitude: 0.7,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 261.63,
              durationSec: beatSec * 0.85,
              amplitude: 0.7,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 329.63,
              durationSec: beatSec * 0.85,
              amplitude: 0.7,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 0.0,
              durationSec: beatSec * 0.15,
              amplitude: 0.0,
              noiseAmp: 0.0,
            ),
            (
              freqHz: 440.0,
              durationSec: beatSec * 0.85,
              amplitude: 0.7,
              noiseAmp: 0.0,
            ),
          ],
        );

        final callResp = await dispatcher.dispatch(
          McpJsonRpcRequest(
            id: 2,
            method: 'tools/call',
            params: {
              'name': 'tunner_transcribe_audio',
              'arguments': {
                'wavBase64': base64Encode(wavBytes),
                'mode': 'hum',
                'a4ReferenceHz': 440.0,
                'timeSignature': '4/4',
              },
            },
          ),
        );

        expect(callResp!.error, isNull);
        expect(callResp.result!['isError'], isNot(true));

        final payload = _decodeToolJson(callResp);
        expect(payload['estimatedBpm'], inInclusiveRange(90, 110));
        expect(payload['estimatedKey'], equals('A minor'));
        expect(payload['totalNotes'], greaterThanOrEqualTo(4));
        expect(payload['averageConfidence'], inInclusiveRange(0.0, 1.0));
        expect(payload['notes'], isA<List<dynamic>>());
        expect(payload['uncertainSpans'], isA<List<dynamic>>());
        expect(payload['score'], isA<Map<String, dynamic>>());
        expect(facade.activeScore, isNotNull);
      },
    );
  });
}
