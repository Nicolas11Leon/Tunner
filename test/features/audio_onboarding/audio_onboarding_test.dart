import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_device_matrix_service.dart';
import 'package:tunner/features/audio_onboarding/data/local_audio_onboarding_store.dart';
import 'package:tunner/features/audio_onboarding/domain/audio_onboarding_store.dart';
import 'package:tunner/features/audio_onboarding/presentation/audio_onboarding.dart';

class _Store implements AudioOnboardingStore {
  bool completed = false;
  bool fail = false;
  @override
  Future<bool> isCompleted() async => completed;
  @override
  Future<void> markCompleted() async {
    if (fail) throw StateError('storage');
    completed = true;
  }
}

class _Matrix implements IStudioAudioDeviceMatrixService {
  @override
  AudioDeviceMatrixEntity matrix =
      AudioDeviceMatrixEntity.defaultConfiguration();
  String? input;
  String? output;
  String? profile;
  @override
  void addListener(void Function() listener) {}
  @override
  void removeListener(void Function() listener) {}
  @override
  Future<void> selectInputDevice(String id) async {
    input = id;
  }

  @override
  Future<void> selectOutputDevice(String id) async {
    output = id;
  }

  @override
  Future<void> applyAudioProfilePreset(AudioProfilePresetEntity preset) async {
    profile = preset.id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('completion survives a new local store', () async {
    final dir = await Directory.systemTemp.createTemp('tunner-onboarding-');
    addTearDown(() => dir.delete(recursive: true));
    final store = LocalAudioOnboardingStore(directoryProvider: () async => dir);
    expect(await store.isCompleted(), isFalse);
    await store.markCompleted();
    expect(
      await LocalAudioOnboardingStore(
        directoryProvider: () async => dir,
      ).isCompleted(),
      isTrue,
    );
  });

  Future<void> mount(WidgetTester tester, _Store store, _Matrix matrix) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AudioOnboardingStore>.value(value: store),
          Provider<IStudioAudioDeviceMatrixService>.value(value: matrix),
        ],
        child: MaterialApp(
          home: AudioOnboardingHost(
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => AudioOnboardingDialog.show(context),
                  child: const Text('Reabrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('guides through three steps and applies the selected profile', (
    tester,
  ) async {
    final store = _Store();
    final matrix = _Matrix();
    await mount(tester, store, matrix);
    expect(find.text('Entrada de audio'), findsOneWidget);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Salida de audio'), findsOneWidget);
    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actual'));
    await tester.pumpAndSettle();
    final preset = AudioProfilePresetEntity.builtInPresets.first;
    await tester.tap(find.text(preset.name).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    expect(store.completed, isTrue);
    expect(matrix.profile, preset.id);
    expect(find.text('Entrada de audio'), findsNothing);
  });

  testWidgets('selects real devices and allows retry after a save error', (
    tester,
  ) async {
    final store = _Store()..fail = true;
    final matrix = _Matrix();
    const mic = AudioDeviceEntity(id: 'usb', label: 'USB microphone');
    matrix.matrix = matrix.matrix.copyWith(availableInputs: [mic]);
    await mount(tester, store, matrix);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USB microphone').last);
    await tester.pumpAndSettle();
    expect(matrix.input, 'usb');
    await tester.tap(find.text('Omitir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo'), findsOneWidget);
    store.fail = false;
    await tester.tap(find.text('Omitir'));
    await tester.pumpAndSettle();
    expect(store.completed, isTrue);
  });

  testWidgets('completed guide stays closed and can be reopened', (
    tester,
  ) async {
    final store = _Store()..completed = true;
    await mount(tester, store, _Matrix());
    expect(find.text('Entrada de audio'), findsNothing);
    await tester.tap(find.text('Reabrir'));
    await tester.pumpAndSettle();
    expect(find.text('Entrada de audio'), findsOneWidget);
  });

  testWidgets(
    'allows exiting onboarding dialog when storage fails persistently (TF-AU01)',
    (tester) async {
      final store = _Store()..fail = true;
      await mount(tester, store, _Matrix());

      await tester.tap(find.text('Omitir'));
      await tester.pumpAndSettle();

      expect(find.textContaining('No se pudo'), findsOneWidget);
      final continueBtn = find.byKey(
        const Key('audio_onboarding_continue_without_saving_btn'),
      );
      expect(continueBtn, findsOneWidget);

      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      expect(find.text('Entrada de audio'), findsNothing);
      expect(store.completed, isFalse);
    },
  );
}
