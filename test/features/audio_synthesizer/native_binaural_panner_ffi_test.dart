import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_channel_defaults.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group('Native per-track binaural panner FFI', () {
    test('keeps the Dart command id synchronized with the C ABI', () {
      final header = File(
        'native/engine/tunner_audio_engine.h',
      ).readAsStringSync();
      expect(TunnerEngineCommandType.setTrackBinauralPanner, 34);
      expect(header, contains('TUNNER_CMD_SET_TRACK_BINAURAL_PANNER = 34'));
    });

    test('logical practice channels map to their native panner tracks', () {
      final channels = {
        'instrument_note': NativeAudioEngineFfi.trackPcmClips,
        'practice_take': NativeAudioEngineFfi.trackPracticeTake,
      };
      for (final entry in channels.entries) {
        final engine = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 128,
          masterLimiterEnabled: false,
        );
        addTearDown(engine.dispose);

        expect(
          engine.setChannelBinauralPanner(
            entry.key,
            enabled: true,
            azimuthDegrees: 90.0,
            rampMs: 0.0,
          ),
          0,
        );
        expect(
          NativeAudioChannelDefaults.resolveTrackIndex(
            entry.key,
            engine.maxTracks,
          ),
          entry.value,
        );
        final signal = Float32List(4096)..fillRange(0, 4096, 0.1);
        if (entry.key == 'instrument_note') {
          expect(
            engine.playPcmClip(
              left: signal,
              sourceSampleRate: 48000,
              trackIndex: entry.value,
            ),
            greaterThanOrEqualTo(0),
          );
        } else {
          expect(engine.writeTrackPcm(entry.value, signal, signal), 4096);
        }
        var leftPeak = 0.0;
        var rightPeak = 0.0;
        for (var block = 0; block < 32; block++) {
          final left = Float32List(128);
          final right = Float32List(128);
          expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
          leftPeak = math.max(
            leftPeak,
            left.map((v) => v.abs()).reduce(math.max),
          );
          rightPeak = math.max(
            rightPeak,
            right.map((v) => v.abs()).reduce(math.max),
          );
        }
        expect(leftPeak, greaterThan(0));
        expect(rightPeak, greaterThan(leftPeak));
        expect(
          engine.setChannelBinauralPanner(
            'dj_deck_a',
            enabled: true,
            azimuthDegrees: 90.0,
          ),
          -1,
        );
      }
    });

    test(
      'places a positive azimuth on the right at supported sample rates',
      () {
        for (final sampleRate in [44100, 48000]) {
          final engine = NativeAudioEngineFfi(
            sampleRate: sampleRate,
            blockSize: 128,
            masterLimiterEnabled: false,
          );
          addTearDown(engine.dispose);

          expect(engine.setMasterLimiter(enabled: false), 0);
          expect(
            engine.setTrackBinauralPanner(
              0,
              enabled: true,
              azimuthDegrees: 90.0,
              rampMs: 0.0,
            ),
            0,
          );
          final impulse = Float32List(128)..[0] = 1.0;
          expect(engine.writeTrackPcm(0, impulse, impulse), 128);

          final left = Float32List(128);
          final right = Float32List(128);
          expect(engine.renderBlock(leftOut: left, rightOut: right), 0);

          final delayMs = (0.0875 / 343.0) * (math.pi / 2.0 + 1.0) * 1000.0;
          final expectedDelaySamples = delayMs * sampleRate / 1000.0;
          final leftPeak = _peakIndex(left);
          expect(right[0], greaterThan(left[0]));
          expect(
            (leftPeak - expectedDelaySamples).abs(),
            lessThanOrEqualTo(1.0),
          );
        }
      },
    );

    test('mirrors the delayed ear for negative azimuth', () {
      final engine = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 128,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);

      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: -90.0,
          rampMs: 0.0,
        ),
        0,
      );
      final impulse = Float32List(128)..[0] = 1.0;
      expect(engine.writeTrackPcm(0, impulse, impulse), 128);

      final left = Float32List(128);
      final right = Float32List(128);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);

      final rightPeak = _peakIndex(right);
      expect(left[0], greaterThan(right[0]));
      expect(rightPeak, inInclusiveRange(30, 33));
    });

    test('keeps the rear median plane symmetric', () {
      final engine = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 128,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);
      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: 180.0,
          rampMs: 0.0,
        ),
        0,
      );
      final impulse = Float32List(128)..[0] = 1.0;
      expect(engine.writeTrackPcm(0, impulse, impulse), 128);
      final left = Float32List(128);
      final right = Float32List(128);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
      for (var i = 0; i < left.length; i++) {
        expect(left[i], closeTo(right[i], 1e-6));
      }
    });

    test('applies stronger contralateral attenuation at high frequencies', () {
      double renderContralateralRatio(double frequencyHz) {
        final engine = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 512,
          masterLimiterEnabled: false,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), 0);
        expect(engine.setTrackEqBypass(0, true, rampMs: 0.0), 0);
        expect(
          engine.setTrackBinauralPanner(
            0,
            enabled: true,
            azimuthDegrees: 90.0,
            rampMs: 0.0,
          ),
          0,
        );
        final pcm = Float32List.fromList(
          List<double>.generate(
            512,
            (i) => math.sin(2.0 * math.pi * frequencyHz * i / 48000.0),
          ),
        );
        expect(engine.writeTrackPcm(0, pcm, pcm), 512);
        final left = Float32List(512);
        final right = Float32List(512);
        expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
        final leftRms = _rms(left, from: 64);
        final rightRms = _rms(right, from: 64);
        return leftRms / rightRms;
      }

      final lowFrequencyRatio = renderContralateralRatio(200.0);
      final highFrequencyRatio = renderContralateralRatio(12000.0);
      expect(highFrequencyRatio, lessThan(lowFrequencyRatio * 0.25));
    });

    test('smoothly ramps a live azimuth change', () {
      final engine = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 512,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);
      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: 90.0,
          rampMs: 0.0,
        ),
        0,
      );
      final ones = Float32List(512)..fillRange(0, 512, 1.0);
      final left = Float32List(512);
      final right = Float32List(512);
      expect(engine.writeTrackPcm(0, ones, ones), 512);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);

      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: -90.0,
          rampMs: 5.0,
        ),
        0,
      );
      expect(engine.writeTrackPcm(0, ones, ones), 512);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);

      for (var i = 1; i < left.length; i++) {
        expect((left[i] - left[i - 1]).abs(), lessThan(0.01));
        expect((right[i] - right[i - 1]).abs(), lessThan(0.01));
      }
    });

    test('sanitizes non-finite PCM and recovers on the following block', () {
      final engine = NativeAudioEngineFfi(
        sampleRate: 48000,
        blockSize: 128,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);
      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: 90.0,
          rampMs: 0.0,
        ),
        0,
      );
      final invalid = Float32List(128);
      invalid[0] = double.nan;
      invalid[1] = double.infinity;
      expect(engine.writeTrackPcm(0, invalid, invalid), 128);
      final left = Float32List(128);
      final right = Float32List(128);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
      expect(left.every((sample) => sample.isFinite), isTrue);
      expect(right.every((sample) => sample.isFinite), isTrue);

      final ones = Float32List(128)..fillRange(0, 128, 1.0);
      expect(engine.writeTrackPcm(0, ones, ones), 128);
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
      expect(left.every((sample) => sample.isFinite), isTrue);
      expect(right.every((sample) => sample.isFinite), isTrue);
      expect(left.last, greaterThan(0.01));
      expect(right.last, greaterThan(0.01));
    });

    test('bypass preserves the existing stereo route exactly', () {
      Float32List render({required bool enqueueBypass}) {
        final engine = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 128,
          masterLimiterEnabled: false,
        );
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), 0);
        if (enqueueBypass) {
          expect(
            engine.setTrackBinauralPanner(
              0,
              enabled: false,
              azimuthDegrees: 120.0,
              rampMs: 0.0,
            ),
            0,
          );
        }
        final leftIn = Float32List.fromList(
          List<double>.generate(128, (i) => math.sin(i * 0.07)),
        );
        final rightIn = Float32List.fromList(
          List<double>.generate(128, (i) => math.cos(i * 0.11)),
        );
        expect(engine.writeTrackPcm(0, leftIn, rightIn), 128);
        final leftOut = Float32List(128);
        final rightOut = Float32List(128);
        expect(engine.renderBlock(leftOut: leftOut, rightOut: rightOut), 0);
        return Float32List.fromList([...leftOut, ...rightOut]);
      }

      expect(
        render(enqueueBypass: true),
        orderedEquals(render(enqueueBypass: false)),
      );
    });

    test('rejects invalid track, non-finite azimuth and unbounded ramp', () {
      final engine = NativeAudioEngineFfi(masterLimiterEnabled: false);
      addTearDown(engine.dispose);

      expect(
        engine.setTrackBinauralPanner(-1, enabled: true, azimuthDegrees: 90.0),
        -1,
      );
      expect(
        engine.setTrackBinauralPanner(
          kTunnerEngineMaxTracks,
          enabled: true,
          azimuthDegrees: 90.0,
        ),
        -1,
      );
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: double.nan,
        ),
        -1,
      );
      expect(
        engine.setTrackBinauralPanner(
          0,
          enabled: true,
          azimuthDegrees: 90.0,
          rampMs: 1001.0,
        ),
        -1,
      );
    });
  });
}

int _peakIndex(Float32List samples) {
  var peakIndex = 0;
  var peak = 0.0;
  for (var index = 0; index < samples.length; index++) {
    final magnitude = samples[index].abs();
    if (magnitude > peak) {
      peak = magnitude;
      peakIndex = index;
    }
  }
  return peakIndex;
}

double _rms(Float32List samples, {int from = 0}) {
  var sumSquares = 0.0;
  for (var index = from; index < samples.length; index++) {
    sumSquares += samples[index] * samples[index];
  }
  return math.sqrt(sumSquares / (samples.length - from));
}
