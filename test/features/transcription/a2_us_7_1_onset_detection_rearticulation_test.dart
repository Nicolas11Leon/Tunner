import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/transcription/domain/audio_to_score_transcription_engine.dart';
import 'package:tunner/features/transcription/domain/live_transcription_engine.dart';
import 'package:tunner/features/transcription/domain/onset_detector.dart';
import 'package:tunner/features/tuner/domain/offline_pitch_contour_analyzer.dart';
import 'package:tunner/features/vocal_autotune/domain/vocal_score_converter.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/autotune_metronome_mcp_module.dart';
import 'package:tunner/mcp/modules/importers_omr_mcp_module.dart';
import 'package:tunner/mcp/protocol/mcp_dispatcher.dart';
import 'package:tunner/mcp/protocol/mcp_json_rpc_message.dart';
import 'package:tunner/mcp/protocol/mcp_registry.dart';

typedef _ToneSegment = ({
  double freqHz,
  double durationSec,
  double amplitude,
  bool applyAttackEnvelope,
});

/// Synthesizes a 16-bit mono PCM WAV buffer from a sequence of tone/silence segments.
Uint8List _synthesizeWav(
  List<_ToneSegment> segments, {
  int sampleRate = 44100,
}) {
  final sampleCounts = segments
      .map((s) => (s.durationSec * sampleRate).round())
      .toList();
  final totalSamples = sampleCounts.fold<int>(0, (a, b) => a + b);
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

  int offset = 0;
  double phase = 0.0;
  for (int segIdx = 0; segIdx < segments.length; segIdx++) {
    final seg = segments[segIdx];
    final count = sampleCounts[segIdx];
    final phaseInc = 2.0 * math.pi * seg.freqHz / sampleRate;
    final attackSamples = math.min(count ~/ 4, (0.010 * sampleRate).round());
    final releaseSamples = math.min(count ~/ 4, (0.015 * sampleRate).round());

    for (int i = 0; i < count; i++) {
      double env = 1.0;
      if (seg.applyAttackEnvelope) {
        if (i < attackSamples && attackSamples > 0) {
          env = i / attackSamples;
        } else if (i >= count - releaseSamples && releaseSamples > 0) {
          env = (count - i) / releaseSamples;
        }
      }
      final val = seg.freqHz > 0 ? math.sin(phase) * seg.amplitude * env : 0.0;
      phase += phaseInc;
      final pcm = (val * 32767.0).round().clamp(-32768, 32767);
      bytes.setInt16(44 + (offset + i) * 2, pcm, Endian.little);
    }
    offset += count;
  }

  return bytes.buffer.asUint8List();
}

List<String> _extractNoteNamesFromScoreMap(Map<String, dynamic> scoreMap) {
  final measures = (scoreMap['measures'] as List<dynamic>?) ?? const [];
  final names = <String>[];
  for (final m in measures) {
    final notes =
        ((m as Map<String, dynamic>)['notes'] as List<dynamic>?) ?? const [];
    for (final n in notes) {
      final noteMap = n as Map<String, dynamic>;
      if (noteMap['isRest'] != true) {
        names.add(noteMap['noteName'] as String);
      }
    }
  }
  return names;
}

void main() {
  group('A2-US-7.1: Onset Detection, Re-articulation, and Unified Pipeline', () {
    const double c4Hz = 261.63;
    const double d4Hz = 293.66;
    const double e4Hz = 329.63;
    const double f4Hz = 349.23;

    test(
      'Repeated C4 notes with energy-drop re-articulation (no silence) must NOT merge into 1 note',
      () {
        // Three C4 notes of 320ms each separated by a 45ms energy-drop dip (amplitude 0.12)
        // without dropping to 0.0 silence.
        final wavBytes = _synthesizeWav([
          (
            freqHz: c4Hz,
            durationSec: 0.32,
            amplitude: 0.85,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.045,
            amplitude: 0.10,
            applyAttackEnvelope: false,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.32,
            amplitude: 0.85,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.045,
            amplitude: 0.10,
            applyAttackEnvelope: false,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.32,
            amplitude: 0.85,
            applyAttackEnvelope: true,
          ),
        ]);

        const engine = AudioToScoreTranscriptionEngine();
        final score = engine.transcribeAudioFile(
          audioBytes: wavBytes,
          title: 'Repeated C4 Energy Drop',
          bpm: 120,
        );

        final pitchedNotes = score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();

        expect(
          pitchedNotes.length,
          equals(3),
          reason:
              'Three re-articulated C4 notes must not merge into ${pitchedNotes.length} note(s)',
        );
        expect(pitchedNotes.every((n) => n.noteName == 'Do4'), isTrue);
      },
    );

    test(
      'Repeated C4 notes separated by brief 50ms silence must NOT merge in either engine',
      () {
        final wavBytes = _synthesizeWav([
          (
            freqHz: c4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: 0.0,
            durationSec: 0.05,
            amplitude: 0.0,
            applyAttackEnvelope: false,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: 0.0,
            durationSec: 0.05,
            amplitude: 0.0,
            applyAttackEnvelope: false,
          ),
          (
            freqHz: c4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
        ]);

        const engine = AudioToScoreTranscriptionEngine();
        final score = engine.transcribeAudioFile(
          audioBytes: wavBytes,
          title: 'Repeated C4 Short Gap',
          bpm: 120,
        );
        final engineNotes = score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();
        expect(engineNotes.length, equals(3));

        const converter = VocalScoreConverter();
        final contour = const OfflinePitchContourAnalyzer().analyzeWavBytes(
          wavBytes,
        );
        final vocalResult = converter.convertTrackToScore(
          pitchTrack: contour.samples,
          title: 'Repeated C4 Vocal',
          bpm: 120,
        );
        final vocalNotes = vocalResult.package.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();
        expect(vocalNotes.length, equals(3));
      },
    );

    test(
      'Short audible notes (~75ms) are NOT lost in AudioToScoreTranscriptionEngine',
      () {
        // At 120 BPM, 1 sub-tick = 125ms. Previously < 0.75 * 125ms (93.75ms) was dropped/merged.
        final wavBytes = _synthesizeWav([
          (
            freqHz: c4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: d4Hz,
            durationSec: 0.075,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: e4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
          (
            freqHz: f4Hz,
            durationSec: 0.30,
            amplitude: 0.8,
            applyAttackEnvelope: true,
          ),
        ]);

        const engine = AudioToScoreTranscriptionEngine();
        final score = engine.transcribeAudioFile(
          audioBytes: wavBytes,
          title: 'Short Note Preservation',
          bpm: 120,
        );

        final noteNames = score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .map((n) => n.noteName)
            .toList();

        expect(noteNames, equals(['Do4', 'Re4', 'Mi4', 'Fa4']));
      },
    );

    test(
      'MCP parity: tunner_transcribe_wav and tunner_vocal_wav_to_score produce identical note sequences',
      () async {
        final tempWorkspace = await Directory.systemTemp.createTemp(
          'tunner_a2_us_7_1_',
        );
        try {
          final facade = TunnerHeadlessFacade.create(
            workspaceDirectory: tempWorkspace,
            logger: const NoOpStudioLogger(),
          );
          final registry = McpRegistry();
          registry.registerModule(ImportersOmrMcpModule(facade: facade));
          registry.registerModule(AutotuneMetronomeMcpModule(facade));
          final dispatcher = McpDispatcher(
            registry: registry,
            logger: const NoOpStudioLogger(),
          );
          await dispatcher.dispatch(
            const McpJsonRpcRequest(id: 0, method: 'initialize', params: {}),
          );

          final wavBytes = _synthesizeWav([
            (
              freqHz: c4Hz,
              durationSec: 0.30,
              amplitude: 0.8,
              applyAttackEnvelope: true,
            ),
            (
              freqHz: c4Hz,
              durationSec: 0.045,
              amplitude: 0.10,
              applyAttackEnvelope: false,
            ),
            (
              freqHz: c4Hz,
              durationSec: 0.30,
              amplitude: 0.8,
              applyAttackEnvelope: true,
            ),
            (
              freqHz: e4Hz,
              durationSec: 0.30,
              amplitude: 0.8,
              applyAttackEnvelope: true,
            ),
            (
              freqHz: f4Hz,
              durationSec: 0.075,
              amplitude: 0.8,
              applyAttackEnvelope: true,
            ),
          ]);
          final wavFile = File('${tempWorkspace.path}/rearticulated.wav');
          await wavFile.writeAsBytes(wavBytes, flush: true);

          Future<Map<String, dynamic>> callTool(
            String name,
            Map<String, dynamic> args,
          ) async {
            final resp = await dispatcher.dispatch(
              McpJsonRpcRequest(
                id: 1,
                method: 'tools/call',
                params: {'name': name, 'arguments': args},
              ),
            );
            expect(resp?.error, isNull);
            expect(resp?.result?['isError'], isFalse);
            return (resp!.result!['structuredData'] as Map<String, dynamic>?) ??
                const {};
          }

          final transcribeRes = await callTool('tunner_transcribe_wav', {
            'filePath': 'rearticulated.wav',
            'bpm': 120,
            'loadAsActive': false,
          });
          final vocalRes = await callTool('tunner_vocal_wav_to_score', {
            'inputWavPath': 'rearticulated.wav',
            'bpm': 120,
            'setAsActiveScore': false,
          });

          final transcribeNotes = _extractNoteNamesFromScoreMap(
            transcribeRes['score'] as Map<String, dynamic>,
          );
          final vocalNotes = _extractNoteNamesFromScoreMap(
            vocalRes['score'] as Map<String, dynamic>,
          );

          expect(transcribeNotes, equals(['Do4', 'Do4', 'Mi4', 'Fa4']));
          expect(vocalNotes, equals(transcribeNotes));
        } finally {
          if (await tempWorkspace.exists()) {
            await tempWorkspace.delete(recursive: true);
          }
        }
      },
    );

    test(
      'OnsetDetector detects both spectral flux attacks and energy-drop re-articulations',
      () {
        const sr = 44100;
        final totalSamples = (0.9 * sr).round();
        final samples = Float64List(totalSamples);
        double phase = 0.0;
        for (int i = 0; i < totalSamples; i++) {
          final double t = i / sr;
          // 0.0-0.3s: C4 @ 0.8; 0.3-0.36s: energy drop @ 0.10; 0.36-0.9s: C4 @ 0.8
          final double amp = (t >= 0.30 && t < 0.36) ? 0.10 : 0.80;
          samples[i] = math.sin(phase) * amp;
          phase += 2.0 * math.pi * c4Hz / sr;
        }

        final result = const OnsetDetector().detectFromSamples(
          samples,
          sampleRate: sr,
        );

        expect(result.onsetTimesMs.length, greaterThanOrEqualTo(2));
        // Second onset should be around the re-attack at ~360ms
        expect(
          result.onsetTimesMs.any((t) => t >= 330 && t <= 420),
          isTrue,
          reason:
              'Expected re-articulation onset near 360ms, got ${result.onsetTimesMs}',
        );
      },
    );

    test(
      'LiveTranscriptionEngine splits repeated C4 notes on energyRms drop or explicit isOnset',
      () {
        final engine = LiveTranscriptionEngine(
          minFramesForOnset: 2,
          defaultFrameDurationMs: 20.0,
        );
        final seed = SongPackage(
          id: 'live_reart',
          title: 'Live Rearticulation',
          composer: 'Test',
          genre: MusicGenre.contemporary,
          difficulty: SongDifficulty.beginner,
          defaultBpm: 120,
          tracks: const [],
          score: HierarchicalScore(
            title: 'Live Rearticulation',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: [HierarchicalNote.rest(startTick: 0, durationTicks: 16)],
              ),
            ],
          ),
        );

        engine.start(initialPackage: seed, bpm: 120);

        // First C4: 10 frames (200ms) at high energy
        for (int i = 0; i < 10; i++) {
          engine.processPitchFrame(
            frequencyHz: c4Hz,
            clarity: 0.95,
            noteName: 'Do4',
            frameDurationMs: 20.0,
            energyRms: 0.6,
          );
        }
        // Energy drop dip (2 frames)
        for (int i = 0; i < 2; i++) {
          engine.processPitchFrame(
            frequencyHz: c4Hz,
            clarity: 0.90,
            noteName: 'Do4',
            frameDurationMs: 20.0,
            energyRms: 0.1,
          );
        }
        // Second C4: 10 frames (200ms) re-attacking at high energy
        for (int i = 0; i < 10; i++) {
          engine.processPitchFrame(
            frequencyHz: c4Hz,
            clarity: 0.95,
            noteName: 'Do4',
            frameDurationMs: 20.0,
            energyRms: 0.6,
          );
        }

        final result = engine.stop()!;
        final pitched = result.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();

        expect(pitched.length, equals(2));
        expect(pitched.every((n) => n.noteName == 'Do4'), isTrue);
      },
    );
  });
}
