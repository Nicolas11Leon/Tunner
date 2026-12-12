import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/domain/gain_ramp_preferences.dart';
import 'package:tunner/core/audio/domain/i_native_audio_engine_port.dart';
import 'package:tunner/core/audio/infrastructure/memory_audio_hardware_persistence_service.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_hardware_persistence_service.dart';
import 'package:tunner/core/audio/presentation/panels/gain_ramp_control.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

class _Native extends Fake implements INativeAudioEnginePort {
  int last = 0;
  int status = 0;
  @override
  bool get isNativeAvailable => true;
  @override
  int setGainRampMs(int milliseconds) {
    if (status == 0) last = milliseconds;
    return status;
  }

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName == #listPlaybackDevices) {
      return AudioDeviceMatrixEntity.defaultConfiguration().availableOutputs;
    }
    return 0;
  }
}

StudioAudioDeviceMatrixService _matrix(
  _Native native, [
  MemoryAudioHardwarePersistenceService? store,
]) => StudioAudioDeviceMatrixService(
  nativeAudioEngine: native,
  outputEngine: MemoryStudioAudioEngine(),
  inputEngine: MemoryStudioAudioInputEngine(),
  persistenceService: store,
);

void main() {
  test('los perfiles antiguos e inválidos recuperan 5 ms', () {
    expect(AudioDeviceMatrixEntity.fromJson({}).gainRampMs, 5);
    for (final value in [null, true, '80', 0, 101, 5.5]) {
      final ramp = GainRampPreferences.fromJson({
        'profile': 'p',
        'durations': {'p': value},
      });
      expect(ramp.milliseconds, 5);
    }
    expect(
      () => const GainRampPreferences().withDuration(0),
      throwsArgumentError,
    );
  });

  test('guardar en orden y volver a abrir conserva cada perfil', () async {
    final dir = await Directory.systemTemp.createTemp('tunner_ramps');
    addTearDown(() => dir.delete(recursive: true));
    final store = StudioAudioHardwarePersistenceService(
      rootDirectoryProvider: () async => dir,
    );
    final seed = AudioDeviceMatrixEntity.defaultConfiguration();
    final first = seed.gainRamp.select('ensayo').withDuration(12);
    final second = first.select('directo').withDuration(2);
    await Future.wait([
      store.saveMatrix(seed.copyWith(gainRamp: first)),
      store.saveMatrix(seed.copyWith(gainRamp: second)),
    ]);
    final saved = await StudioAudioHardwarePersistenceService(
      rootDirectoryProvider: () async => dir,
    ).loadMatrix();
    expect(saved.gainRampMs, 2);
    expect(saved.gainRamp.select('ensayo').milliseconds, 12);
  });

  test(
    'alterna perfiles, restaura una sesión y conserva estado si la cola rechaza',
    () async {
      final store = MemoryAudioHardwarePersistenceService();
      final native = _Native();
      final service = _matrix(native, store);
      addTearDown(service.dispose);
      await Future<void>.delayed(Duration.zero);
      final a = AudioProfilePresetEntity.builtInPresets.first;
      final b = AudioProfilePresetEntity.builtInPresets.last;
      await service.applyAudioProfilePreset(a);
      await service.setGainRampMs(100);
      await service.applyAudioProfilePreset(b);
      expect(native.last, 5);
      await service.setGainRampMs(1);
      await service.applyAudioProfilePreset(a);
      expect(native.last, 100);
      native.status = -2;
      await expectLater(service.setGainRampMs(9), throwsStateError);
      expect(service.matrix.gainRampMs, 100);
      final freshNative = _Native();
      final fresh = _matrix(freshNative, store);
      addTearDown(fresh.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(freshNative.last, 100);
      expect(fresh.matrix.gainRamp.select(b.id).milliseconds, 1);
    },
  );

  testWidgets('el control avanzado entrega la selección al motor y al perfil', (
    tester,
  ) async {
    final native = _Native();
    final service = _matrix(native);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GainRampControl(matrixService: service, milliseconds: 5),
        ),
      ),
    );
    final slider = tester.widget<Slider>(
      find.byKey(const Key('gain_ramp_duration')),
    );
    expect(slider.divisions, 99);
    slider.onChanged!(33);
    slider.onChangeEnd!(33);
    await tester.pump();
    expect(native.last, 33);
    expect(service.matrix.gainRampMs, 33);
  });

  test('cada motor aplica su duración a las muestras de un mute estéreo', () {
    final engines = <int, NativeAudioEngineFfi>{};
    for (final ms in [1, 20]) {
      final engine = NativeAudioEngineFfi(
        blockSize: 256,
        masterLimiterEnabled: false,
      );
      addTearDown(engine.dispose);
      engines[ms] = engine;
      expect(engine.setMasterLimiter(enabled: false), 0);
      expect(engine.setGainRampMs(ms), 0);
      expect(engine.setGainRampMs(0), -1);
      // Drena el comando en ambas instancias antes de medir cualquiera.
      expect(
        engine.renderBlock(
          leftOut: Float32List(256),
          rightOut: Float32List(256),
        ),
        0,
      );
    }
    for (final entry in engines.entries) {
      final engine = entry.value;
      final ms = entry.key;
      final dc = Float32List.fromList(List.filled(256, .5));
      final left = Float32List(256);
      final right = Float32List(256);
      void render() {
        expect(engine.writeTrackPcm(0, dc, dc), 256);
        expect(engine.renderBlock(leftOut: left, rightOut: right), 0);
      }

      render();
      final amplitude = left.last;
      expect(amplitude, greaterThan(.1));
      expect(engine.setMasterMute(true), 0);
      render();
      final frame = ms == 1 ? 23 : 239;
      final expected = amplitude * (1 - (frame + 1) / (48 * ms));
      expect(left[frame], closeTo(expected, 0.0002));
      expect(right[frame], closeTo(expected, 0.0002));
      engine.dispose();
      expect(engine.setGainRampMs(5), -1);
    }
  });
}
