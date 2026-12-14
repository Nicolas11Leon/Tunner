import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group('A2-US-4.2 Native Engine Artifacts & Static Guarantees', () {
    test(
      'native/engine sources, miniaudio.h and hook/build.dart are configured',
      () {
        expect(
          File('native/engine/tunner_audio_engine.h').existsSync(),
          isTrue,
        );
        expect(
          File('native/engine/tunner_audio_engine.c').existsSync(),
          isTrue,
        );
        expect(
          File('native/engine/third_party/miniaudio.h').existsSync(),
          isTrue,
        );

        final hookContent = File('hook/build.dart').readAsStringSync();
        expect(hookContent, contains('tunner_dsp'));
        expect(hookContent, contains('tunner_audio_engine'));
        expect(hookContent, contains('native/engine/tunner_audio_engine.c'));
        expect(
          hookContent,
          contains('native/engine/tunner_audio_engine_stream.c'),
        );
      },
    );

    test(
      'duplex callback delegates to the instrumented interleaved render path',
      () {
        final cSource = File(
          'native/engine/tunner_audio_engine_mix.c',
        ).readAsStringSync();

        final start = cSource.indexOf('void _tunner_ma_duplex_callback(');
        expect(start, greaterThanOrEqualTo(0));
        final end = cSource.indexOf('\n}', start);
        expect(end, greaterThan(start));
        expect(
          cSource.substring(start, end),
          contains('tunner_engine_render_block('),
        );
      },
    );
  });

  group('A2-US-4.2 Miniaudio Pull-Graph Engine FFI Verification', () {
    test(
      'initializes native engine via Native Assets and exposes shared meters',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
        addTearDown(engine.dispose);

        expect(engine.isNativeAvailable, isTrue);
        expect(engine.hasMiniaudio, isTrue);
        expect(engine.sharedMetersAddress.address, isNonZero);

        final initialAddr = engine.sharedMetersAddress.address;
        final left = Float32List(128);
        final right = Float32List(128);
        final rc = engine.renderBlock(leftOut: left, rightOut: right);
        expect(rc, equals(0));
        expect(engine.sharedMetersAddress.address, equals(initialAddr));

        final meters = engine.readMeters();
        expect(meters.processedFrames, equals(128));
        expect(meters.callbackCount, equals(1));
      },
    );

    test('exposes configured callback metrics without a physical device', () {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
      addTearDown(engine.dispose);

      final configured = engine.readLatencyMetrics();
      expect(configured, isNotNull);
      expect(configured!.configuredSampleRate, 48000);
      expect(configured.configuredBlockFrames, 128);
      expect(configured.hasPlaybackPeriod, isFalse);
      expect(configured.estimatedPeriodMs, closeTo(1000 * 128 / 48000, 1e-9));

      expect(engine.reconfigure(sampleRate: 44100, blockSize: 256), 0);
      final reconfigured = engine.readLatencyMetrics();
      expect(reconfigured!.configuredSampleRate, 44100);
      expect(reconfigured.configuredBlockFrames, 256);
      expect(reconfigured.hasPlaybackPeriod, isFalse);
    });

    test(
      'pull graph routes sources -> tracks -> buses -> master with dB gain and float headroom',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 512);
        addTearDown(engine.dispose);

        // Disable limiter to verify pure float headroom without tanh/clipping (SYN-12/SYN-13)
        expect(engine.setMasterLimiter(enabled: false), equals(0));
        expect(engine.setTrackRouteBus(0, 0), equals(0));
        expect(engine.setTrackRouteBus(1, 0), equals(0));
        // Constant DC 0.8 on both tracks with -0.0 dB gain and center pan (0.7071 each)
        // Sum on L/R per track = 0.8 * 0.70710678 = 0.565685, two tracks = 1.13137 (> 1.0 in float!)
        final dc = Float32List.fromList(List<double>.filled(512, 0.8));
        expect(engine.setTrackGainDb(0, 0.0, rampMs: 0.0), equals(0));
        expect(engine.setTrackGainDb(1, 0.0, rampMs: 0.0), equals(0));
        expect(engine.setTrackPan(0, 0.0, rampMs: 0.0), equals(0));
        expect(engine.setTrackPan(1, 0.0, rampMs: 0.0), equals(0));
        expect(engine.writeTrackPcm(0, dc, dc), equals(512));
        expect(engine.writeTrackPcm(1, dc, dc), equals(512));

        final left = Float32List(512);
        final right = Float32List(512);
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));

        final expectedSum = 2.0 * 0.8 * math.sqrt(0.5);
        expect(left[300], closeTo(expectedSum, 1e-4));
        expect(right[300], closeTo(expectedSum, 1e-4));
        expect(left[300], greaterThan(1.0));

        // Verify -6.0206 dB halves amplitude on single track
        expect(engine.setTrackMute(1, true), equals(0));
        expect(engine.setTrackGainDb(0, -6.0206, rampMs: 0.0), equals(0));
        expect(engine.writeTrackPcm(0, dc, dc), equals(512));
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
        expect(left[300], closeTo(0.5 * 0.8 * math.sqrt(0.5), 1e-4));
      },
    );

    test(
      'per-sample gain ramp eliminates zipper noise during abrupt dB change',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 512);
        addTearDown(engine.dispose);

        expect(engine.setMasterLimiter(enabled: false), equals(0));
        expect(
          engine.setTrackPan(0, -1.0, rampMs: 0.0),
          equals(0),
        ); // Hard left: panL = 1.0
        expect(engine.setTrackGainDb(0, -96.0, rampMs: 0.0), equals(0));

        final ones = Float32List.fromList(List<double>.filled(512, 1.0));
        expect(engine.writeTrackPcm(0, ones, ones), equals(512));

        final left = Float32List(512);
        final right = Float32List(512);
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
        expect(left[511], closeTo(0.0, 1e-6));

        // Ramp to 0.0 dB over 10 ms = 480 samples
        expect(engine.setTrackGainDb(0, 0.0, rampMs: 10.0), equals(0));
        expect(engine.writeTrackPcm(0, ones, ones), equals(512));
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));

        // Every sample step must be smooth (<= 1/480 + epsilon) and monotonic
        const maxExpectedStep = (1.0 / 480.0) + 1e-4;
        for (int i = 1; i < 480; i++) {
          final delta = left[i] - left[i - 1];
          expect(delta, greaterThanOrEqualTo(-1e-6));
          expect(delta, lessThanOrEqualTo(maxExpectedStep));
        }
        expect(left[0], lessThan(0.01));
        expect(left[240], closeTo(0.5, 0.02));
        expect(left[480], closeTo(1.0, 1e-4));
        expect(left[511], closeTo(1.0, 1e-4));
      },
    );

    test(
      'constant-power panning preserves L^2 + R^2 = 1.0 across pan positions',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 64);
        addTearDown(engine.dispose);

        expect(engine.setMasterLimiter(enabled: false), equals(0));
        final ones = Float32List.fromList(List<double>.filled(64, 1.0));
        final left = Float32List(64);
        final right = Float32List(64);

        for (final pan in [-1.0, -0.5, 0.0, 0.5, 1.0]) {
          expect(engine.setTrackPan(0, pan, rampMs: 0.0), equals(0));
          expect(engine.writeTrackPcm(0, ones, ones), equals(64));
          expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));

          final l = left[32];
          final r = right[32];
          final power = l * l + r * r;
          expect(
            power,
            closeTo(1.0, 1e-4),
            reason: 'Constant power failed for pan=$pan',
          );
        }

        // Hard right check
        expect(left[32], closeTo(0.0, 1e-5));
        expect(right[32], closeTo(1.0, 1e-5));
      },
    );

    test('supports aux sends, track mute/solo, and bus mute/solo routing', () {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 512);
      addTearDown(engine.dispose);

      expect(engine.setMasterLimiter(enabled: false), equals(0));
      final sigA = Float32List.fromList(List<double>.filled(512, 0.6));
      final sigB = Float32List.fromList(List<double>.filled(512, 0.4));

      // Track 0 -> Bus 0 + Aux Send to Bus 1 (-6.0206 dB = 0.5)
      expect(engine.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
      expect(engine.setTrackPan(1, -1.0, rampMs: 0.0), equals(0));
      expect(engine.setBusPan(0, -1.0, rampMs: 0.0), equals(0));
      expect(engine.setBusPan(1, -1.0, rampMs: 0.0), equals(0));
      expect(engine.setTrackRouteBus(0, 0), equals(0));
      expect(engine.setTrackSendDb(0, 1, -6.0206, rampMs: 0.0), equals(0));
      expect(engine.setTrackRouteBus(1, 0), equals(0));

      final left = Float32List(512);
      final right = Float32List(512);

      // Mute Bus 0 -> only Bus 1 aux send (0.6 * 0.5 = 0.3) reaches Master
      expect(engine.setBusMute(0, true), equals(0));
      expect(engine.writeTrackPcm(0, sigA, sigA), equals(512));
      expect(engine.writeTrackPcm(1, sigB, sigB), equals(512));
      expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
      expect(left[300], closeTo(0.3, 1e-3));

      // Unmute Bus 0 and solo Track 1 -> Track 0 silenced (including its send)
      expect(engine.setBusMute(0, false), equals(0));
      expect(engine.setTrackSolo(1, true), equals(0));
      expect(engine.writeTrackPcm(0, sigA, sigA), equals(512));
      expect(engine.writeTrackPcm(1, sigB, sigB), equals(512));
      expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
      expect(left[300], closeTo(0.4, 1e-3));

      // Bus solo: soloing Bus 1 silences Bus 0
      expect(engine.setTrackSolo(1, false), equals(0));
      expect(engine.setBusSolo(1, true), equals(0));
      expect(engine.writeTrackPcm(0, sigA, sigA), equals(512));
      expect(engine.writeTrackPcm(1, sigB, sigB), equals(512));
      expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
      expect(left[300], closeTo(0.3, 1e-3));
    });

    test(
      'master look-ahead limiter enforces brickwall ceiling and reports gain reduction',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 512);
        addTearDown(engine.dispose);

        const thresholdDb = -1.0;
        final ceiling = math.pow(10.0, thresholdDb / 20.0).toDouble();

        expect(
          engine.setMasterLimiter(
            enabled: true,
            thresholdDb: thresholdDb,
            releaseMs: 50.0,
          ),
          equals(0),
        );
        expect(engine.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
        expect(engine.setBusPan(0, -1.0, rampMs: 0.0), equals(0));

        // 1) Quiet signal below ceiling passes untouched (unity, 0 dB GR)
        final quiet = Float32List.fromList(List<double>.filled(512, 0.25));
        final left = Float32List(512);
        final right = Float32List(512);
        expect(engine.writeTrackPcm(0, quiet, quiet), equals(512));
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));
        expect(left[511], closeTo(0.25, 1e-4));
        expect(engine.readMeters().limiterGainReductionDb, closeTo(0.0, 1e-3));

        // 2) Hot +6 dBFS signal (2.0 linear) must be brickwall-limited <= ceiling
        final hot = Float32List.fromList(List<double>.filled(512, 2.0));
        expect(engine.writeTrackPcm(0, hot, hot), equals(512));
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));

        for (int i = 0; i < 512; i++) {
          expect(
            left[i].abs(),
            lessThanOrEqualTo(ceiling + 1e-4),
            reason: 'Sample $i exceeded look-ahead limiter ceiling',
          );
        }
        final meters = engine.readMeters();
        expect(meters.limiterGainReductionDb, lessThan(-1.0));
        expect(meters.masterPeakL, lessThanOrEqualTo(ceiling + 1e-4));
      },
    );

    test(
      'lock-free SPSC queue handles full capacity overflow gracefully and updates meters',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 64);
        addTearDown(engine.dispose);

        final capacity = engine.commandQueueCapacity;
        expect(capacity, greaterThanOrEqualTo(512));

        int accepted = 0;
        int rejected = 0;
        for (int i = 0; i < capacity + 10; i++) {
          final rc = engine.setTrackMute(0, false);
          if (rc == 0) {
            accepted++;
          } else {
            rejected++;
          }
        }
        expect(accepted, greaterThan(0));
        expect(rejected, greaterThan(0));

        final metersBeforeDrain = engine.readMeters();
        expect(metersBeforeDrain.commandQueueDropped, equals(rejected));

        final left = Float32List(64);
        final right = Float32List(64);
        expect(engine.renderBlock(leftOut: left, rightOut: right), equals(0));

        // After draining, queue accepts commands again
        expect(engine.setTrackMute(0, false), equals(0));
      },
    );

    test(
      'full-duplex capture ring and headless duplex start/stop behave safely',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
        addTearDown(engine.dispose);

        final capInL = Float32List.fromList(
          List<double>.generate(128, (i) => math.sin(2 * math.pi * i / 32.0)),
        );
        final capInR = Float32List.fromList(
          List<double>.generate(128, (i) => math.cos(2 * math.pi * i / 32.0)),
        );
        final outL = Float32List(128);
        final outR = Float32List(128);

        expect(
          engine.renderBlock(
            leftOut: outL,
            rightOut: outR,
            captureLeftIn: capInL,
            captureRightIn: capInR,
          ),
          equals(0),
        );

        final readL = Float32List(128);
        final readR = Float32List(128);
        final readCount = engine.readCapturePcm(readL, readR, 128);
        expect(readCount, equals(128));
        expect(readL[17], closeTo(capInL[17], 1e-5));
        expect(readR[17], closeTo(capInR[17], 1e-5));

        // In headless CI without audio hardware, startDuplex may return 0 or negative ma_result,
        // but must never crash and stopDuplex must remain safe.
        engine.startDuplex();
        engine.stopDuplex();
        expect(engine.isDuplexRunning, isFalse);
      },
    );

    test(
      'sine source, pan ramp smoothness, interleaved render and safe customLibraryPath',
      () {
        // Safe FFI loading: invalid/relative customLibraryPath must be rejected
        final badEngine = NativeAudioEngineFfi(
          customLibraryPath: 'relative/libtunner_audio_engine.so',
        );
        addTearDown(badEngine.dispose);
        expect(badEngine.isNativeAvailable, isFalse);

        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
        addTearDown(engine.dispose);

        expect(engine.setMasterLimiter(enabled: false), equals(0));
        expect(
          engine.setTrackSineSource(
            0,
            frequencyHz: 440.0,
            amplitude: 0.5,
            active: true,
          ),
          equals(0),
        );
        expect(engine.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
        // Smooth pan transition from -1.0 to +1.0 over 5 ms = 240 samples
        expect(engine.setTrackPan(0, 1.0, rampMs: 5.0), equals(0));

        final stereoOut = Float32List(256 * 2);
        expect(
          engine.renderBlockInterleaved(stereoOut: stereoOut, frameCount: 256),
          equals(0),
        );

        final meters = engine.readMeters();
        expect(meters.trackPeaks[0], greaterThan(0.1));
        expect(meters.busPeaks[0], greaterThan(0.1));
        expect(meters.masterRmsL, greaterThan(0.0));
        expect(meters.masterRmsR, greaterThan(0.0));
        // At sample 250 (after 240-sample pan ramp completes to +1.0), left is ~0 and right carries sine
        expect(stereoOut[250 * 2].abs(), lessThan(1e-4));
      },
    );

    test('AUDIO-US-1.3: paused track does not advance deck_play_pos', () {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
      addTearDown(engine.dispose);

      expect(engine.setMasterLimiter(enabled: false), equals(0));
      expect(engine.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
      final buf = Float32List.fromList(
        List<double>.generate(1000, (i) => (i + 1) / 1000.0),
      );
      expect(
        engine.loadTrackBuffer(0, buf, right: buf, loop: false),
        equals(0),
      );
      expect(
        engine.setTrackSourceType(0, TunnerSourceType.deckBuffer),
        equals(0),
      );

      expect(engine.setTrackPaused(0, true), equals(0));

      final left = Float32List(128);
      final right = Float32List(128);
      expect(
        engine.renderBlock(leftOut: left, rightOut: right, frameCount: 128),
        equals(0),
      );
      expect(left[0], closeTo(0.0, 1e-6));
      expect(left[127], closeTo(0.0, 1e-6));

      expect(engine.setTrackPaused(0, false), equals(0));
      expect(
        engine.renderBlock(leftOut: left, rightOut: right, frameCount: 128),
        equals(0),
      );
      expect(left[0], closeTo(0.001, 1e-5));
    });
  });
}
