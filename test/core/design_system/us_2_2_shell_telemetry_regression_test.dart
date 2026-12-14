import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';

void main() {
  group('A2-US-2.2 Shell Telemetry and Remove Updates Regression Tests', () {
    testWidgets(
      'Comprobar Actualizaciones is removed and not present in Tunner menu',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDesktopAppShell(
              appTitle: 'Tunner',
              appVersion: 'v1.0.0',
              currentBreadcrumb: 'tunner / Home',
              activeItemId: 'item_home',
              navigationSections: const [],
              activeView: const Center(child: Text('HOME VIEW')),
              onOpenSearch: () {},
              onOpenShortcuts: () {},
            ),
          ),
        );

        await tester.tap(find.text('Tunner'));
        await tester.pumpAndSettle();

        expect(find.text('Comprobar Actualizaciones'), findsNothing);
        expect(find.text('Acerca de Tunner'), findsOneWidget);
      },
    );

    testWidgets(
      'StudioDesktopAppShell reflects inactive engine state without fake active telemetry',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDesktopAppShell(
              appTitle: 'Tunner',
              appVersion: 'v1.0.0',
              currentBreadcrumb: 'tunner / Home',
              activeItemId: 'item_home',
              navigationSections: const [],
              activeView: const Center(child: Text('HOME VIEW')),
              onOpenSearch: () {},
              onOpenShortcuts: () {},
              isAudioEngineActive: false,
            ),
          ),
        );

        expect(find.text('MOTOR DSP EN ESPERA'), findsOneWidget);
        expect(find.text('MOTOR DESCONECTADO / SIN HARDWARE'), findsOneWidget);
        expect(find.text('MOTOR DSP EN LÍNEA'), findsNothing);
      },
    );

    testWidgets(
      'StudioDesktopAppShell displays real buffer latency label when active',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudioDesktopAppShell(
              appTitle: 'Tunner',
              appVersion: 'v1.0.0',
              currentBreadcrumb: 'tunner / Home',
              activeItemId: 'item_home',
              navigationSections: const [],
              activeView: const Center(child: Text('HOME VIEW')),
              onOpenSearch: () {},
              onOpenShortcuts: () {},
              isAudioEngineActive: true,
              bufferLatencyLabel:
                  'PERIODO PLAYBACK REPORTADO: 1024 frames • 44.1 kHz • 23.22 ms estimados',
            ),
          ),
        );

        expect(find.text('MOTOR DSP EN LÍNEA'), findsOneWidget);
        expect(
          find.text(
            'PERIODO PLAYBACK REPORTADO: 1024 frames • 44.1 kHz • 23.22 ms estimados',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
