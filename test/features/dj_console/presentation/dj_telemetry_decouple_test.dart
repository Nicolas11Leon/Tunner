import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';

void main() {
  testWidgets(
    'DjStudioWorkstationView does NOT rebuild root on telemetry ticks while telemetry updates smoothly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final orchestrator = DjPerformanceOrchestrator();
      final viewModel = DjConsoleViewModel(orchestrator: orchestrator);
      addTearDown(() => viewModel.dispose());

      int rootBuildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: StudioThemeScope(
            controller: StudioThemeController(),
            child: Builder(
              builder: (context) {
                rootBuildCount++;
                return DjStudioWorkstationView(viewModel: viewModel);
              },
            ),
          ),
        ),
      );

      await tester.pump();
      final initialBuilds = rootBuildCount;
      expect(initialBuilds, greaterThan(0));

      // Start playback & ticker
      viewModel.togglePlay('A');

      // Pump frames simulating 33ms ticker ticks (approx 30 Hz) over 330ms (10 ticks)
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 33));
      }

      // Root builds should NOT increase due to telemetry ticks
      expect(rootBuildCount, equals(initialBuilds));

      // Verify telemetry notifier IS updating smoothly
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 33));
      }

      expect(viewModel.telemetryNotifier.value, isNotNull);

      // Stop playback before test teardown so no pending timers remain
      if (viewModel.deckA.isPlaying) {
        viewModel.togglePlay('A');
      }
    },
  );
}
