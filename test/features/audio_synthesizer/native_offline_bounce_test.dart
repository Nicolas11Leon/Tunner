import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_offline_audio_bounce_port.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/domain/native_offline_bounce_service.dart';

class _FakeRunningPort implements IOfflineAudioBouncePort {
  @override
  bool get isNativeAvailable => true;
  @override
  bool get isDuplexRunning => true;
  @override
  int get sampleRate => 48000;
  @override
  int get blockSize => 256;

  @override
  int bounceToWav({
    required String wavPath,
    required int totalFrames,
    int blockFrames = 0,
    int trackMask = 0,
    WavSampleFormat format = WavSampleFormat.ieeeFloat32,
  }) => 0;

  @override
  int renderOfflineBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    int? frameCount,
    int trackMask = 0,
  }) => 0;
}

void _setupGraph(NativeAudioEngineFfi engine) {
  expect(engine.setMasterLimiter(enabled: false), 0);
  expect(engine.setTrackSineSource(0, frequencyHz: 440.0, amplitude: 0.4), 0);
  expect(engine.setTrackSineSource(1, frequencyHz: 880.0, amplitude: 0.25), 0);
  expect(engine.setTrackEqBand(0, 0, gainLinear: 1.5), 0);
}

void main() {
  group('DSP-17 C11 Offline Bounce', () {
    test('master and stem offline block renders are deterministic', () {
      final engA = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 256,
        masterLimiterEnabled: false,
      );
      final engB = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 256,
        masterLimiterEnabled: false,
      );
      addTearDown(engA.dispose);
      addTearDown(engB.dispose);
      if (!engA.isNativeAvailable) return;

      _setupGraph(engA);
      _setupGraph(engB);

      final outAL = Float32List(1024);
      final outAR = Float32List(1024);
      final outBL = Float32List(1024);
      final outBR = Float32List(1024);

      expect(engA.renderOfflineBlock(leftOut: outAL, rightOut: outAR), 0);
      expect(engB.renderOfflineBlock(leftOut: outBL, rightOut: outBR), 0);

      for (var i = 0; i < 1024; i++) {
        expect(outAL[i], outBL[i]);
        expect(outAR[i], outBR[i]);
      }

      final stem0L = Float32List(512);
      final stem0R = Float32List(512);
      final stem1L = Float32List(512);
      final stem1R = Float32List(512);
      expect(
        engA.renderOfflineBlock(
          leftOut: stem0L,
          rightOut: stem0R,
          trackMask: 1,
        ),
        0,
      );
      expect(
        engA.renderOfflineBlock(
          leftOut: stem1L,
          rightOut: stem1R,
          trackMask: 2,
        ),
        0,
      );

      var diffEnergy = 0.0;
      for (var i = 0; i < 512; i++) {
        final d = stem0L[i] - stem1L[i];
        diffEnergy += d * d;
      }
      expect(diffEnergy, greaterThan(0.1));
    });

    test(
      'bounces master and stem WAV faster than real-time with valid RIFF',
      () {
        final eng = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 256,
          masterLimiterEnabled: false,
        );
        addTearDown(eng.dispose);
        if (!eng.isNativeAvailable) return;

        _setupGraph(eng);
        final service = NativeOfflineBounceService(eng);
        final tempDir = Directory.systemTemp.createTempSync('tunner_bounce_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final masterPath = '${tempDir.path}/master.wav';
        final masterResult = service.bounceMasterToWav(
          wavPath: masterPath,
          duration: const Duration(seconds: 2),
          format: WavSampleFormat.ieeeFloat32,
        );
        expect(masterResult.success, isTrue);
        expect(masterResult.totalFrames, 96000);
        expect(masterResult.realtimeSpeedup, greaterThan(2.0));

        final decodedMaster = OfflineWavDecoder.decode(
          File(masterPath).readAsBytesSync(),
        );
        expect(decodedMaster.sampleRate, 48000);
        expect(decodedMaster.channels, 2);
        expect(decodedMaster.frameCount, 96000);
        expect(
          decodedMaster.channelSamples.first.fold<double>(
            0.0,
            (double a, double b) => math.max(a, b.abs()),
          ),
          greaterThan(0.1),
        );

        final stemPath = '${tempDir.path}/stem1.wav';
        final stemResult = service.bounceTrackStemToWav(
          wavPath: stemPath,
          trackIndex: 1,
          duration: const Duration(milliseconds: 500),
          format: WavSampleFormat.pcm16,
        );
        expect(stemResult.success, isTrue);
        final decodedStem = OfflineWavDecoder.decode(
          File(stemPath).readAsBytesSync(),
        );
        expect(decodedStem.sampleRate, 48000);
        expect(decodedStem.frameCount, 24000);
      },
    );

    test('rejects offline bounce when RT playback is active', () {
      final service = NativeOfflineBounceService(_FakeRunningPort());
      final left = Float32List(64);
      final right = Float32List(64);
      expect(service.renderBlock(leftOut: left, rightOut: right), -4);
      final res = service.bounceMasterToWav(
        wavPath: '/tmp/unused.wav',
        duration: const Duration(milliseconds: 100),
      );
      expect(res.success, isFalse);
      expect(res.errorCode, -4);
    });
  });
}
