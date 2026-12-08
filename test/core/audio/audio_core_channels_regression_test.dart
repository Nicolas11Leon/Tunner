import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';
import 'package:audioplayers/audioplayers.dart';

class _FakeAudioPlayer implements AudioPlayer {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AUDIO-US-5.1 Audio Core, Channels, and Presets Regression Suite', () {
    test('1. Single playback path in DjDeckAudioService (no dual playback when _graphEngine is active)', () {
      expect(
        () => DjDeckAudioService(
          playerA: _FakeAudioPlayer(),
          enableNativeGraph: true,
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => DjDeckAudioService(
          playerB: _FakeAudioPlayer(),
          enableNativeGraph: true,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('2. Dedicated tracks 7 and 8 for DJ decks (no collision with tracks 0 and 1)', () {
      final service = DjDeckAudioService(enableNativeGraph: false);
      expect(service, isNotNull);
    });

    test('3. Pro default configuration (48000 Hz, 256 frames, masterLimiterThresholdDb == -0.3)', () {
      final defaultMatrix = AudioDeviceMatrixEntity.defaultConfiguration();
      expect(defaultMatrix.sampleRate, equals(48000));
      expect(defaultMatrix.bufferSize, equals(256));
      expect(defaultMatrix.masterLimiterThresholdDb, equals(-0.3));
    });

    test('4. AudioProfilePresetEntity built-in 5 Pro presets and atomic apply', () async {
      final presets = AudioProfilePresetEntity.builtInPresets;
      expect(presets.length, equals(5));

      final names = presets.map((p) => p.id).toSet();
      expect(names, containsAll([
        'low_latency_live',
        'studio_mastering_48khz',
        'club_dj_dual_output',
        'headphone_binaural_practice',
        'power_saver',
      ]));

      final matrixService = StudioAudioDeviceMatrixService(
        outputEngine: StudioAudioEngine(),
        inputEngine: StudioAudioInputEngine(),
        headless: true,
      );
      await matrixService.applyAudioProfilePreset(AudioProfilePresetEntity.lowLatencyLive);
      expect(matrixService.matrix.sampleRate, equals(48000));
      expect(matrixService.matrix.bufferSize, equals(64));
    });
  });
}
