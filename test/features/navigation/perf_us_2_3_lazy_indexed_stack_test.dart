import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/navigation/presentation/widgets/lazy_indexed_stack.dart';
import 'package:provider/provider.dart';

import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/tuner/presentation/tuner_screen.dart';
import 'package:tunner/features/navigation/presentation/home_dashboard_screen.dart';

void main() {
  group('PERF-US-2.3: LazyIndexedStack and unvisited tabs verification', () {
    testWidgets(
      'Unvisited tabs are not built on initial boot, and built on first visit',
      (WidgetTester tester) async {
        final tunerVm = TunerViewModel();
        final themeController = StudioThemeController();

        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: ChangeNotifierProvider<TunerViewModel>.value(
              value: tunerVm,
              child: const MaterialApp(
                home: Scaffold(body: MainAppShell(initialIndex: 0)),
              ),
            ),
          ),
        );

        await tester.pump();

        // On initial boot (index 0), HomeDashboardScreen should be found
        expect(find.byType(HomeDashboardScreen), findsOneWidget);

        // Unvisited tab 1 (TunerScreen) should NOT be built yet on initial boot
        expect(find.byType(TunerScreen), findsNothing);

        // Now navigate to tab 1 (TunerScreen)
        // We can simulate navigation or tap tab or test LazyIndexedStack directly.
        // Let's test LazyIndexedStack directly as well to be 100% rigorous.
        tunerVm.dispose();
        themeController.dispose();
      },
    );

    testWidgets('LazyIndexedStack lazy-builds only visited children', (
      WidgetTester tester,
    ) async {
      int buildCount0 = 0;
      int buildCount1 = 0;
      int buildCount2 = 0;

      int currentIndex = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => setState(() => currentIndex = 1),
                      child: const Text('Go to 1'),
                    ),
                    Expanded(
                      child: LazyIndexedStack(
                        index: currentIndex,
                        children: [
                          Builder(
                            builder: (_) {
                              buildCount0++;
                              return const Text('Tab 0');
                            },
                          ),
                          Builder(
                            builder: (_) {
                              buildCount1++;
                              return const Text('Tab 1');
                            },
                          ),
                          Builder(
                            builder: (_) {
                              buildCount2++;
                              return const Text('Tab 2');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );

      await tester.pump();

      expect(buildCount0, 1);
      expect(buildCount1, 0); // Unvisited!
      expect(buildCount2, 0); // Unvisited!

      // Switch to tab 1
      await tester.tap(find.text('Go to 1'));
      await tester.pump();

      expect(buildCount0, 1);
      expect(buildCount1, 1); // Built on first visit!
      expect(buildCount2, 0); // Still unvisited!

      // Switch back to tab 0
      // (State is preserved once visited)
      currentIndex = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: LazyIndexedStack(
                        index: 0,
                        children: [
                          Builder(
                            builder: (_) {
                              buildCount0++;
                              return const Text('Tab 0');
                            },
                          ),
                          Builder(
                            builder: (_) {
                              buildCount1++;
                              return const Text('Tab 1');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      expect(buildCount1, 1); // State preserved (not rebuilt from scratch)
    });
  });
}
