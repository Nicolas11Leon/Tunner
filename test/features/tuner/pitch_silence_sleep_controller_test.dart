import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/features/tuner/data/pitch_silence_sleep_controller.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

Uint8List _toneBlock(int startSample) {
  const sampleRate = 44100;
  final bytes = Uint8List(1024 * 2);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < 1024; i++) {
    final value =
        (0.6 *
                math.sin(2 * math.pi * 440 * (startSample + i) / sampleRate) *
                32767)
            .round();
    data.setInt16(i * 2, value, Endian.little);
  }
  return bytes;
}

AudioPcmFrame _frame({required double rmsDb, int samples = 10, int rate = 10}) {
  return AudioPcmFrame(
    samples: Float32List(samples),
    rawBytes: Uint8List(samples * 2),
    sampleRate: rate,
    channels: 1,
    timestampMicros: 0,
    rmsDb: rmsDb,
    peakDb: rmsDb,
  );
}

void main() {
  group('PitchSilenceSleepController', () {
    late PitchSilenceSleepController controller;
    late ReceivePort commands;
    final received = <Object?>[];
    late StreamSubscription<dynamic> subscription;

    setUp(() {
      controller = PitchSilenceSleepController();
      commands = ReceivePort();
      received.clear();
      subscription = commands.listen(received.add);
    });

    tearDown(() async {
      await subscription.cancel();
      commands.close();
    });

    test(
      'sends one sleep command after two seconds of quiet samples',
      () async {
        expect(
          controller.dispatch(_frame(rmsDb: -100), commands.sendPort),
          isTrue,
        );
        expect(
          controller.dispatch(_frame(rmsDb: -100), commands.sendPort),
          isFalse,
        );
        expect(
          controller.dispatch(_frame(rmsDb: -100), commands.sendPort),
          isFalse,
        );
        await Future<void>.delayed(Duration.zero);

        expect(received, [PitchSilenceSleepController.sleepCommand]);
      },
    );

    test(
      'active signal wakes immediately and begins a fresh silence interval',
      () async {
        controller.dispatch(_frame(rmsDb: -100), commands.sendPort);
        controller.dispatch(_frame(rmsDb: -100), commands.sendPort);
        expect(
          controller.dispatch(_frame(rmsDb: -20), commands.sendPort),
          isTrue,
        );
        expect(
          controller.dispatch(_frame(rmsDb: -100), commands.sendPort),
          isTrue,
        );
        expect(
          controller.dispatch(_frame(rmsDb: -100), commands.sendPort),
          isFalse,
        );
        await Future<void>.delayed(Duration.zero);

        expect(received, [
          PitchSilenceSleepController.sleepCommand,
          PitchSilenceSleepController.sleepCommand,
        ]);
      },
    );

    test('accounts for microphone calibration gain before sleeping', () {
      expect(
        controller.dispatch(
          _frame(rmsDb: -50),
          commands.sendPort,
          digitalGain: 2,
        ),
        isTrue,
      );
    });

    test(
      'worker sleep command clears history without reallocating buffers',
      () {
        final pipeline = PitchAnalysisPipeline();
        for (var block = 0; block < 16; block++) {
          pipeline.processPcm16(_toneBlock(block * 1024));
        }
        final slidingBuffer = pipeline.slidingBufferIdentity;

        expect(
          PitchSilenceSleepController.handleWorkerMessage(
            PitchSilenceSleepController.sleepCommand,
            pipeline,
          ),
          isTrue,
        );
        expect(
          identical(pipeline.slidingBufferIdentity, slidingBuffer),
          isTrue,
        );
        expect(
          pipeline.processPcm16(_toneBlock(16 * 1024))?.confirmedPitchHz,
          isNull,
        );
      },
    );

    test('unknown worker control messages do not reset analysis', () {
      final pipeline = PitchAnalysisPipeline();
      for (var block = 0; block < 16; block++) {
        pipeline.processPcm16(_toneBlock(block * 1024));
      }

      expect(
        PitchSilenceSleepController.handleWorkerMessage('other', pipeline),
        isFalse,
      );
      expect(
        pipeline.processPcm16(_toneBlock(16 * 1024))?.confirmedPitchHz,
        isNotNull,
      );
    });
  });
}
