import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/audio_onboarding/domain/audio_onboarding_store.dart';
import 'package:tunner/features/instrument/presentation/instrument_selector_modal.dart';
import 'package:tunner/features/navigation/presentation/modals/studio_settings_modal.dart';
import 'package:tunner/features/tuner/presentation/microphone_calibration_modal.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _FakeAudioOnboardingStore implements AudioOnboardingStore {
  @override
  Future<bool> isCompleted() async => true;

  @override
  Future<void> markCompleted() async {}
}

void main() {
  group('StudioSettingsModal (AUD-087 & AUD-088)', () {
    late StudioThemeController themeController;

    setUp(() {
      themeController = StudioThemeController();
    });

    tearDown(() {
      themeController.dispose();
    });

    Future<TunerViewModel> pumpHost(
      WidgetTester tester, {
      bool registerOnboardingStore = true,
      bool useDirectDialogWithoutParentContext = false,
    }) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vm = TunerViewModel();
      addTearDown(vm.dispose);

      Widget app = StudioThemeScope(
        controller: themeController,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  if (useDirectDialogWithoutParentContext) {
                    unawaited(
                      showDialog<void>(
                        context: ctx,
                        builder: (_) => StudioSettingsModal(viewModel: vm),
                      ),
                    );
                  } else {
                    StudioSettingsModal.show(ctx, vm);
                  }
                },
                child: const Text('Abrir Ajustes'),
              ),
            ),
          ),
        ),
      );

      if (registerOnboardingStore) {
        app = Provider<AudioOnboardingStore>.value(
          value: _FakeAudioOnboardingStore(),
          child: app,
        );
      }

      await tester.pumpWidget(app);
      await tester.tap(find.text('Abrir Ajustes'));
      await tester.pumpAndSettle();
      return vm;
    }

    testWidgets(
      'opens cleanly with non-nullable Provider<AudioOnboardingStore> registered',
      (tester) async {
        await pumpHost(tester, registerOnboardingStore: true);

        expect(tester.takeException(), isNull);
        expect(
          find.text('PREFERENCIAS Y CONFIGURACIÓN DEL ESTUDIO'),
          findsOneWidget,
        );
        expect(
          find.text('Abrir guía de configuración de audio'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'opens cleanly when AudioOnboardingStore provider is absent',
      (tester) async {
        await pumpHost(tester, registerOnboardingStore: false);

        expect(tester.takeException(), isNull);
        expect(
          find.text('PREFERENCIAS Y CONFIGURACIÓN DEL ESTUDIO'),
          findsOneWidget,
        );
        expect(
          find.text('Abrir guía de configuración de audio'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'opens MicrophoneCalibrationModal after closing StudioSettingsModal without deactivated context error',
      (tester) async {
        await pumpHost(tester, registerOnboardingStore: true);

        final micButton = find.text('Calibrar Micrófono');
        await tester.scrollUntilVisible(
          micButton,
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        await tester.tap(micButton);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text('PREFERENCIAS Y CONFIGURACIÓN DEL ESTUDIO'),
          findsNothing,
        );
        expect(find.byType(MicrophoneCalibrationModal), findsOneWidget);
        expect(find.text('Entrada y Rigurosidad Acústica'), findsOneWidget);
      },
    );

    testWidgets(
      'opens InstrumentSelectorModal after closing StudioSettingsModal without deactivated context error',
      (tester) async {
        await pumpHost(tester, registerOnboardingStore: true);

        final instrumentButton = find.text('Cambiar Instrumento');
        await tester.scrollUntilVisible(
          instrumentButton,
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        await tester.tap(instrumentButton);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text('PREFERENCIAS Y CONFIGURACIÓN DEL ESTUDIO'),
          findsNothing,
        );
        expect(find.byType(InstrumentSelectorModal), findsOneWidget);
        expect(
          find.byKey(const Key('instrument_selector_modal')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'falls back to navigator context when parentContext is omitted',
      (tester) async {
        await pumpHost(
          tester,
          registerOnboardingStore: true,
          useDirectDialogWithoutParentContext: true,
        );

        final instrumentButton = find.text('Cambiar Instrumento');
        await tester.scrollUntilVisible(
          instrumentButton,
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        await tester.tap(instrumentButton);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(InstrumentSelectorModal), findsOneWidget);
      },
    );
  });
}
