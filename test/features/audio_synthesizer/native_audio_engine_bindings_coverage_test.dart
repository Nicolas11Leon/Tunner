import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

String _nativeEngineLibraryPath() {
  final manifest = File(
    'build/native_assets/${Platform.operatingSystem}/native_assets.json',
  );
  expect(
    manifest.existsSync(),
    isTrue,
    reason: 'Native Assets manifest missing',
  );

  final decoded =
      jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>;
  final platforms = decoded['native-assets'] as Map<String, dynamic>;
  final assets = platforms.values
      .cast<Map<String, dynamic>>()
      .expand((platformAssets) => platformAssets.entries)
      .where(
        (entry) => entry.key.endsWith(
          'features/audio_synthesizer/data/native_audio_engine_ffi.dart',
        ),
      )
      .toList();

  expect(assets, hasLength(1));
  final descriptor = assets.single.value as List<dynamic>;
  expect(descriptor.first, 'absolute');
  final path = descriptor[1] as String;
  expect(
    File(path).existsSync(),
    isTrue,
    reason: 'Native engine asset missing',
  );
  return path;
}

void main() {
  group('NativeAudioEngineBindings coverage', () {
    test('loads the real Native Asset from its explicit absolute path', () {
      final path = _nativeEngineLibraryPath();
      final engine = NativeAudioEngineFfi(
        customLibraryPath: path,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);

      expect(engine.isNativeAvailable, isTrue);
      expect(engine.customLibraryPath, path);
      expect(engine.customDynamicLibrary, isNotNull);
      expect(engine.nativeEnginePointer.address, isNonZero);
      expect(engine.maxTracks, greaterThan(0));
      expect(engine.maxBuses, greaterThan(0));
      expect(engine.hasMiniaudio, isTrue);
      expect(engine.commandQueueCapacity, greaterThan(0));
      expect(engine.lookaheadSamples, greaterThanOrEqualTo(0));
      expect(engine.freeverbCombCount, greaterThan(0));
      expect(engine.freeverbAllPassCount, greaterThan(0));
      expect(engine.isDuplexRunning, isFalse);
      expect(engine.sharedMetersAddress, isNot(nullptr));
      expect(engine.sequencerPointer, isNot(nullptr));
      expect(engine.setTrackLoop(0, true), 0);
      expect(engine.getTrackLoop(0), isFalse);
      expect(engine.setTrackLoop(0, false), 0);
      expect(engine.getTrackLoop(0), isFalse);
      expect(engine.selectOutputDevice('default_output'), 0);
      expect(engine.selectCueOutputDevice('cue_headphones'), 0);
      expect(engine.setTrackSourceType(0, 1), 0);
      expect(engine.listPlaybackDevices(), isNotEmpty);
      expect(engine.listCaptureDevices(), isNotEmpty);
      expect(engine.getSelectedInputDevice(), 'default');
      expect(engine.selectInputDevice('default'), 0);
      expect(engine.selectInputDevice('__missing_input_663__'), lessThan(0));
      expect(engine.getSelectedInputDevice(), 'default');

      engine.dispose();
      engine.dispose();
      expect(engine.isNativeAvailable, isFalse);
      expect(engine.nativeEnginePointer, nullptr);
      expect(engine.lookaheadSamples, 0);
      expect(engine.getTrackLoop(0), isFalse);
      expect(engine.selectInputDevice('default'), -1);
      expect(engine.getSelectedInputDevice(), 'default');
    });

    test(
      'invalid explicit paths fall back without touching native pointers',
      () {
        for (final path in ['', Directory.current.path]) {
          final engine = NativeAudioEngineFfi(
            customLibraryPath: path,
            masterLimiterEnabled: false,
          );
          addTearDown(engine.dispose);

          expect(engine.isNativeAvailable, isFalse);
          expect(engine.customLibraryPath, isNull);
          expect(engine.customDynamicLibrary, isNull);
          expect(engine.nativeEnginePointer, nullptr);
          expect(engine.commandQueueCapacity, 0);
          expect(engine.lookaheadSamples, 0);
          expect(engine.freeverbCombCount, 0);
          expect(engine.freeverbAllPassCount, 0);
          expect(engine.getTrackLoop(0), isFalse);
          expect(engine.setTrackLoop(-1, true), -1);
          expect(engine.sharedMetersAddress, nullptr);
          expect(engine.sequencerPointer, nullptr);
          expect(engine.reconfigure(sampleRate: 44100, blockSize: 128), -1);
          expect(engine.selectOutputDevice('missing'), -1);
          expect(engine.selectInputDevice('missing'), -1);
          expect(engine.getSelectedInputDevice(), 'default');
          expect(engine.selectCueOutputDevice('missing'), -1);
          expect(engine.setTrackSourceType(0, 1), -1);
          expect(
            engine.listPlaybackDevices().map((device) => device.id),
            containsAll(['default_output', 'cue_headphones']),
          );
          expect(
            engine.listCaptureDevices().map((device) => device.id),
            contains('default'),
          );
        }
      },
    );
  });
}
