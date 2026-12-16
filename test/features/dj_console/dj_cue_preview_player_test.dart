import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/data/dj_cue_preview_player.dart';
import 'package:tunner/features/dj_console/domain/dj_cue_preview_port.dart';

class _FakeCueEngine implements IDjCuePreviewEngine {
  _FakeCueEngine({this.devices = const {'cue-device'}});

  final Set<String> devices;
  @override
  bool get isAvailable => true;
  @override
  bool hasMiniaudio = true;
  String? selectedDevice;
  int sampleFrames = 0;
  int stopCount = 0;
  int disposeCount = 0;
  bool started = false;

  @override
  Set<String> get playbackDeviceIds => devices;

  @override
  int selectOutputDevice(String deviceId) {
    selectedDevice = deviceId;
    return 0;
  }

  @override
  int playSample(Float32List samples, {required int sampleRate}) {
    sampleFrames = samples.length;
    return 0;
  }

  @override
  int startPlayback() {
    started = true;
    return 0;
  }

  @override
  void stopPlayback() => stopCount++;

  @override
  void dispose() => disposeCount++;
}

void main() {
  group('DjCuePreviewPlayer', () {
    test(
      'rejects missing cue output before creating a native engine',
      () async {
        var factoryCalls = 0;
        final player = DjCuePreviewPlayer(
          cueOutputDeviceId: () => null,
          engineFactory: ({required sampleRate}) {
            factoryCalls++;
            return _FakeCueEngine();
          },
        );

        final started = await player.previewCueTrack(
          Float32List(64),
          sampleRate: 48000,
        );

        expect(started, isFalse);
        expect(factoryCalls, 0);
      },
    );

    test(
      'routes to exact physical cue and bounds the sample to ten seconds',
      () async {
        final engine = _FakeCueEngine();
        final player = DjCuePreviewPlayer(
          cueOutputDeviceId: () => 'cue-device',
          engineFactory: ({required sampleRate}) => engine,
        );

        final started = await player.previewCueTrack(
          Float32List(30),
          sampleRate: 2,
        );

        expect(started, isTrue);
        expect(engine.selectedDevice, 'cue-device');
        expect(engine.sampleFrames, 20);
        expect(engine.started, isTrue);
        player.stopCuePreview();
        expect(engine.stopCount, 1);
        expect(engine.disposeCount, 1);
      },
    );

    test(
      'does not fall back when the selected cue device is disconnected',
      () async {
        final engine = _FakeCueEngine(devices: const {'master-device'});
        final player = DjCuePreviewPlayer(
          cueOutputDeviceId: () => 'cue-device',
          engineFactory: ({required sampleRate}) => engine,
        );

        final started = await player.previewCueTrack(
          Float32List(64),
          sampleRate: 48000,
        );

        expect(started, isFalse);
        expect(engine.started, isFalse);
        expect(engine.disposeCount, 1);
      },
    );

    test(
      'replaces the prior preview and releases it before starting another',
      () async {
        final engines = <_FakeCueEngine>[];
        final player = DjCuePreviewPlayer(
          cueOutputDeviceId: () => 'cue-device',
          engineFactory: ({required sampleRate}) {
            final engine = _FakeCueEngine();
            engines.add(engine);
            return engine;
          },
        );

        await player.previewCueTrack(Float32List(32), sampleRate: 48000);
        await player.previewCueTrack(Float32List(32), sampleRate: 48000);

        expect(engines, hasLength(2));
        expect(engines.first.stopCount, 1);
        expect(engines.first.disposeCount, 1);
        expect(engines.last.started, isTrue);
        player.stopCuePreview();
      },
    );

    test('rejects empty samples and invalid sample rates', () async {
      final engine = _FakeCueEngine();
      final player = DjCuePreviewPlayer(
        cueOutputDeviceId: () => 'cue-device',
        engineFactory: ({required sampleRate}) => engine,
      );

      expect(
        await player.previewCueTrack(Float32List(0), sampleRate: 48000),
        isFalse,
      );
      expect(
        await player.previewCueTrack(Float32List(8), sampleRate: 0),
        isFalse,
      );
      expect(engine.started, isFalse);
    });
  });
}
