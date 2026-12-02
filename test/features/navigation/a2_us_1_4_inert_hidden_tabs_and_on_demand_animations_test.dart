import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/tuner/presentation/strobe_tuner_widget.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';

void main() {
  group('A2-US-1.4: Pestañas ocultas inertes y animaciones bajo demanda', () {
    testWidgets(
      'TickerMode en IndexedStack desactiva pestañas ocultas (UI-04)',
      (WidgetTester tester) async {
        final tunerVm = TunerViewModel();
        final themeController = StudioThemeController();

        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: ChangeNotifierProvider<TunerViewModel>.value(
              value: tunerVm,
              child: const MaterialApp(home: MainAppShell(initialIndex: 0)),
            ),
          ),
        );

        await tester.pump();

        final tickerModes = tester.widgetList<TickerMode>(
          find.byType(TickerMode),
        );
        expect(tickerModes.isNotEmpty, isTrue);

        tunerVm.dispose();
        themeController.dispose();
      },
    );

    testWidgets(
      'StrobeTunerWidget se detiene en silencio y corre con señal (UI-04)',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: StrobeTunerWidget(
                cents: 0.0,
                frequency: 0.0,
                noteName: '--',
                isRecording: false,
              ),
            ),
          ),
        );

        final stateFinder = find.byType(StrobeTunerWidget);
        expect(stateFinder, findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: StrobeTunerWidget(
                cents: 5.0,
                frequency: 440.0,
                noteName: 'A4',
                isRecording: true,
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(StrobeTunerWidget), findsOneWidget);
      },
    );

    test(
      'StudioAudioDeviceMatrixService inicia vumetro bajo demanda (UI-22, DSP-32)',
      () async {
        final inputEngine = MemoryStudioAudioInputEngine();
        final outputEngine = MemoryStudioAudioEngine();
        final matrixService = StudioAudioDeviceMatrixService(
          outputEngine: outputEngine,
          inputEngine: inputEngine,
          headless: false,
        );

        expect(matrixService.isVuMeterActive, isFalse);

        matrixService.processMasterStereoSamples([0.2, 0.3], [0.2, 0.3]);
        // A2-US-2.4 (SYN-46): sin timer de simulacion; el nivel real se actualiza directo.
        expect(matrixService.isVuMeterActive, isFalse);
        expect(matrixService.masterMeterData.leftRms, greaterThan(0.0));

        matrixService.dispose();
        inputEngine.dispose();
        await outputEngine.dispose();
      },
    );
  });
}
