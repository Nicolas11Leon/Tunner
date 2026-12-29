import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group('NativeAudioEngineFfi PCM public boundaries', () {
    late NativeAudioEngineFfi engine;

    setUp(() {
      engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
    });

    tearDown(() => engine.dispose());

    test('rejects invalid track, stream, loop and empty-file arguments', () {
      expect(engine.setSplitCue(enabled: true, trackMask: -1), -1);
      expect(engine.setSplitCue(enabled: true, trackMask: 1 << 16), -1);
      expect(engine.startFileStream(-1, 'missing.wav'), -1);
      expect(engine.startFileStream(0, ''), -1);
      expect(engine.stopFileStream(-1), -1);
      expect(engine.fileStreamState(-1), 3);
      expect(engine.seekFileStream(-1, 0), -1);
      expect(engine.setTrackLoopRegion(-1, 0, 10, true), -1);
      expect(engine.setTrackLoopRegion(0, -1, 10, true), -1);
      expect(engine.setTrackLoopRegion(0, 10, 9, true), -1);
      expect(engine.setTrackLoopRegion(0, 10, 10, true), -1);
      expect(engine.setFileStreamLoop(-1, true), -1);
      expect(engine.analyzeFileTempo(''), isNull);
      expect(engine.loadTrackBuffer(-1, Float32List(4)), -1);
      expect(engine.loadTrackBuffer(0, Float32List(0)), -1);
      expect(engine.seekTrack(-1, 0), -1);
      expect(engine.sincResampleMono(Float32List(0), rateRatio: 1), isEmpty);
      expect(engine.wsolaStretchMono(Float32List(0), tempoRatio: 1), isEmpty);
      expect(engine.fftConvolveMono(Float32List(0), Float32List(4)), isEmpty);
      expect(engine.fftConvolveMono(Float32List(4), Float32List(0)), isEmpty);
      expect(engine.writeTrackPcm(-1, Float32List(4), Float32List(4)), -1);
      expect(engine.writeTrackPcm(0, Float32List(0), Float32List(4)), 0);
      expect(engine.readCapturePcm(Float32List(4), Float32List(4), 0), -1);
      expect(engine.readCapturePcm(Float32List(0), Float32List(4), 4), 0);
    });

    test('bounds capture and render buffers without accessing hardware', () {
      expect(
        engine.readMasterCapturePcm(Float32List(4), Float32List(4), -1),
        -1,
      );
      expect(engine.readMasterCapturePcm(Float32List(0), Float32List(4), 4), 0);
      expect(
        engine.renderBlock(leftOut: Float32List(0), rightOut: Float32List(0)),
        -1,
      );
      expect(
        engine.renderBlock(
          leftOut: Float32List(2),
          rightOut: Float32List(4),
          frameCount: 4,
        ),
        -1,
      );
      expect(
        engine.renderBlockInterleaved(stereoOut: Float32List(4), frameCount: 3),
        -1,
      );

      final captureLeft = Float32List(8);
      final captureRight = Float32List(4);
      final outputLeft = Float32List(8);
      final outputRight = Float32List(8);
      expect(
        engine.renderBlock(
          leftOut: outputLeft,
          rightOut: outputRight,
          captureLeftIn: captureLeft,
          captureRightIn: captureRight,
          frameCount: 8,
        ),
        0,
      );
      expect(
        engine.renderBlockInterleaved(
          stereoOut: Float32List(16),
          captureIn: Float32List(4),
          frameCount: 8,
        ),
        0,
      );
      expect(engine.readMeters().processedFrames, greaterThanOrEqualTo(0));
    });

    test('rejects a second renderer while the device renders the graph', () {
      if (!engine.isNativeAvailable || !engine.hasMiniaudio) return;
      final left = Float32List(128)..fillRange(0, 128, 0.5);
      final right = Float32List(128)..fillRange(0, 128, 0.5);
      final stereo = Float32List(256)..fillRange(0, 256, 0.5);
      // Sin tarjeta de sonido, miniaudio abre su dispositivo nulo.
      if (engine.startPlayback() != 0) {
        markTestSkipped('No playback device available');
        return;
      }

      expect(engine.renderBlock(leftOut: left, rightOut: right), -4);
      expect(
        engine.renderBlockInterleaved(stereoOut: stereo, frameCount: 128),
        -4,
      );
      expect([...left, ...right, ...stereo], everyElement(0.5));

      engine.stopDuplex();
      expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
      expect(
        engine.renderBlockInterleaved(stereoOut: stereo, frameCount: 128),
        0,
      );
    });

    test('file decoder and stream errors return safe results', () {
      expect(engine.decodeAudioMemory(Uint8List(0)), isNull);
      expect(engine.decodeAudioFile(''), isNull);
      if (!engine.isNativeAvailable || !engine.hasMiniaudio) return;

      expect(engine.startFileStream(0, '/missing/tunner-boundary.wav'), 0);
      expect(engine.analyzeFileTempo('/missing/tunner-boundary.wav'), isNull);
      expect(engine.decodeAudioMemory(Uint8List.fromList([0, 1, 2])), isNull);
      expect(engine.decodeAudioFile('/missing/tunner-boundary.wav'), isNull);
    });
  });
}
