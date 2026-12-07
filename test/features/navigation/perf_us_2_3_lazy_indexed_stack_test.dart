import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/navigation/presentation/widgets/lazy_indexed_stack.dart';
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
      int mountCount0 = 0;
      int mountCount1 = 0;
      int mountCount2 = 0;
      int disposeCount0 = 0;
      int disposeCount1 = 0;
      int disposeCount2 = 0;

      late void Function(int) selectTab;

      await tester.pumpWidget(
        MaterialApp(
          home: _LazyTabHost(
            onReady: (fn) => selectTab = fn,
            children: [
              _LifecycleProbeTab(
                label: 'Tab 0',
                onMount: () => mountCount0++,
                onDispose: () => disposeCount0++,
              ),
              _LifecycleProbeTab(
                label: 'Tab 1',
                onMount: () => mountCount1++,
                onDispose: () => disposeCount1++,
              ),
              _LifecycleProbeTab(
                label: 'Tab 2',
                onMount: () => mountCount2++,
                onDispose: () => disposeCount2++,
              ),
            ],
          ),
        ),
      );

      await tester.pump();

      expect(mountCount0, 1);
      expect(mountCount1, 0);
      expect(mountCount2, 0);

      // Switch to tab 1
      selectTab(1);
      await tester.pump();

      expect(mountCount0, 1);
      expect(mountCount1, 1);
      expect(mountCount2, 0);
      expect(disposeCount0, 0);

      // Switch back to tab 0: tab 1 state is preserved (not disposed or re-mounted)
      selectTab(0);
      await tester.pump();

      expect(mountCount0, 1);
      expect(mountCount1, 1);
      expect(mountCount2, 0);
      expect(disposeCount1, 0);
      expect(disposeCount2, 0);
    });
  });
}

class _LazyTabHost extends StatefulWidget {
  final List<Widget> children;
  final void Function(void Function(int)) onReady;

  const _LazyTabHost({required this.children, required this.onReady});

  @override
  State<_LazyTabHost> createState() => _LazyTabHostState();
}

class _LazyTabHostState extends State<_LazyTabHost> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.onReady((next) => setState(() => _index = next));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LazyIndexedStack(index: _index, children: widget.children),
    );
  }
}

class _LifecycleProbeTab extends StatefulWidget {
  final String label;
  final VoidCallback onMount;
  final VoidCallback onDispose;

  const _LifecycleProbeTab({
    required this.label,
    required this.onMount,
    required this.onDispose,
  });

  @override
  State<_LifecycleProbeTab> createState() => _LifecycleProbeTabState();
}

class _LifecycleProbeTabState extends State<_LifecycleProbeTab> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}
