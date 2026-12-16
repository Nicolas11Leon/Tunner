import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group('Native sidechain ducking FFI', () {
    test('keeps command ids and parameter limits synchronized with C', () {
      final header = File(
        'native/engine/tunner_audio_engine.h',
      ).readAsStringSync();
      expect(TunnerEngineCommandType.setTrackSidechainRoute, 35);
      expect(TunnerEngineCommandType.setTrackSidechainDynamics, 36);
      expect(TunnerEngineCommandType.setTrackSidechainTimes, 37);
      expect(header, contains('TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE = 35'));
      expect(header, contains('TUNNER_CMD_SET_TRACK_SIDECHAIN_DYNAMICS = 36'));
      expect(header, contains('TUNNER_CMD_SET_TRACK_SIDECHAIN_TIMES = 37'));
      expect(TunnerSidechainControlRange.minThresholdDb, -60.0);
      expect(TunnerSidechainControlRange.maxRatio, 20.0);
      expect(TunnerSidechainControlRange.minAttackMs, 0.1);
      expect(TunnerSidechainControlRange.maxReleaseMs, 2000.0);
    });

    test('ducks a target with a later key track and releases after bypass', () {
      final engine = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 256,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);

      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(engine.setTrackRouteBus(1, 1), 0);
      expect(engine.setBusMute(1, true), 0);
      final target = Float32List(256)..fillRange(0, 256, 0.5);
      final key = Float32List(256)..fillRange(0, 256, 1.0);
      final left = Float32List(256);
      final right = Float32List(256);

      double renderRms(int blocks) {
        var sumSquares = 0.0;
        var count = 0;
        for (var i = 0; i < blocks; i++) {
          expect(engine.writeTrackPcm(0, target, target), 256);
          expect(engine.writeTrackPcm(1, key, key), 256);
          expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
          for (final sample in left) {
            sumSquares += sample * sample;
            count++;
          }
        }
        return math.sqrt(sumSquares / count);
      }

      final baseline = renderRms(12);
      expect(
        engine.setTrackSidechainDynamics(0, thresholdDb: -18, ratio: 4),
        0,
      );
      expect(engine.setTrackSidechainTimes(0, attackMs: 10, releaseMs: 180), 0);
      expect(engine.setTrackSidechainRoute(0, 1, enabled: true), 0);
      renderRms(32);
      final ducked = renderRms(12);
      expect(ducked, lessThan(baseline * 0.5));

      expect(engine.setTrackSidechainRoute(0, 1, enabled: false), 0);
      renderRms(80);
      final released = renderRms(12);
      // The PCM target is a constant 0.5 signal, whose RMS is 0.5 / sqrt(2).
      // This avoids depending on phase interaction in the pre-bypass baseline.
      expect(released, closeTo(0.5 / math.sqrt(2), 0.01));
    });

    test('rejects invalid control ranges before enqueueing commands', () {
      final engine = NativeAudioEngineFfi();
      addTearDown(engine.dispose);
      expect(engine.setTrackSidechainRoute(0, 0, enabled: true), -1);
      expect(engine.setTrackSidechainRoute(0, 16, enabled: true), -1);
      expect(
        engine.setTrackSidechainDynamics(0, thresholdDb: -18, ratio: 21),
        -1,
      );
      expect(engine.setTrackSidechainTimes(0, attackMs: 0, releaseMs: 100), -1);
    });
  });
}
