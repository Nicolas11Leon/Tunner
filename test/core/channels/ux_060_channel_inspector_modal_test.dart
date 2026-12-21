import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/channels/data/studio_patchbay_routing_service.dart';
import 'package:tunner/core/channels/domain/studio_modular_plug.dart';
import 'package:tunner/core/channels/domain/studio_plug_type.dart';
import 'package:tunner/core/channels/presentation/studio_channel_modals.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpInspectorModal(
    WidgetTester tester, {
    required StudioPatchbayRoutingService routingService,
    String channelId = 'canal_a',
    StudioDesignTokens tokens = StudioDesignTokens.studioOledMonochrome,
    Future<void> Function(BuildContext ctx)? openAction,
  }) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final themeController = StudioThemeController(initialTokens: tokens);
    addTearDown(themeController.dispose);

    final targetChannel = routingService.channels.firstWhere(
      (c) => c.id == channelId,
    );

    await tester.pumpWidget(
      StudioThemeScope(
        controller: themeController,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  key: const Key('open_inspector_trigger'),
                  onPressed: () {
                    if (openAction != null) {
                      unawaited(openAction(ctx));
                    } else {
                      unawaited(
                        StudioChannelInspectorModal.show(
                          ctx,
                          routingService: routingService,
                          channel: targetChannel,
                        ),
                      );
                    }
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_inspector_trigger')));
    await tester.pumpAndSettle();
  }

  group('UX-060 (#1340): Reactive Channel Inspector Modal', () {
    testWidgets(
      'Renders Inspector de Canal and Cerrar without misleading Cancelar contract',
      (tester) async {
        final service = StudioPatchbayRoutingService.isolated();
        service.resetToDefaults();
        addTearDown(service.dispose);

        await pumpInspectorModal(tester, routingService: service);

        expect(find.text('Inspector de Canal'), findsOneWidget);
        expect(find.text('RENOMBRAR CANAL'), findsNothing);
        expect(find.text('Cerrar'), findsOneWidget);
        expect(find.text('Cancelar'), findsNothing);
        expect(find.text('Guardar Nombre'), findsNothing);

        // Adjust mute & gain live, then close via Cerrar
        await tester.tap(find.byKey(const Key('channel_inspector_mute_btn')));
        await tester.pumpAndSettle();
        expect(
          service.channels.firstWhere((c) => c.id == 'canal_a').isMuted,
          isTrue,
        );

        await tester.tap(find.byKey(const Key('channel_inspector_close_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        // Live mutation persists honestly because Cerrar does not claim to revert
        expect(
          service.channels.firstWhere((c) => c.id == 'canal_a').isMuted,
          isTrue,
        );
      },
    );

    testWidgets(
      'Does not hijack focus on open and toggles inline name editor cleanly',
      (tester) async {
        final service = StudioPatchbayRoutingService.isolated();
        service.resetToDefaults();
        addTearDown(service.dispose);

        await pumpInspectorModal(tester, routingService: service);

        // No TextField is rendered or focused when opening the inspector
        expect(find.byType(TextField), findsNothing);
        expect(
          find.byKey(const Key('channel_inspector_name_field')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('channel_inspector_name_text')),
          findsOneWidget,
        );
        expect(
          FocusManager.instance.primaryFocus?.context?.widget is EditableText,
          isFalse,
        );

        // Toggle inline rename editor on
        await tester.tap(
          find.byKey(const Key('channel_inspector_edit_name_btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('channel_inspector_name_field')),
          findsOneWidget,
        );
        final nameField = tester.widget<TextField>(
          find.byKey(const Key('channel_inspector_name_field')),
        );
        expect(nameField.focusNode?.hasFocus, isTrue);
        // Discarding edit leaves live audio state and channel name unchanged
        await tester.enterText(
          find.byKey(const Key('channel_inspector_name_field')),
          'Nombre Temporal',
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const Key('channel_inspector_cancel_name_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsNothing);
        expect(
          service.channels.firstWhere((c) => c.id == 'canal_a').name,
          'Canal A (Melodía & Score)',
        );

        // Re-open inline editor, save new name, and verify modal stays open
        await tester.tap(
          find.byKey(const Key('channel_inspector_edit_name_btn')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('channel_inspector_name_field')),
          'Sintetizador Lead',
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const Key('channel_inspector_save_name_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Sintetizador Lead'), findsOneWidget);
        expect(
          service.channels.firstWhere((c) => c.id == 'canal_a').name,
          'Sintetizador Lead',
        );
      },
    );

    testWidgets(
      'Reactively updates mute, gain, plugs, transport, and name on external routingService changes',
      (tester) async {
        final service = StudioPatchbayRoutingService.isolated(headless: true);
        service.resetToDefaults();
        service.registerPlug(
          const StudioModularPlug(
            id: 'plug_synth_out',
            label: 'SYNTH OUT',
            toolId: 'synth',
            type: StudioPlugType.audioOutput,
          ),
        );
        addTearDown(service.dispose);

        await pumpInspectorModal(tester, routingService: service);

        expect(find.text('ACTIVO'), findsOneWidget);
        expect(find.text('PLAY BUS'), findsOneWidget);
        expect(find.text('FADER DE CANAL (100%)'), findsOneWidget);
        expect(
          find.text('CONEXIONES PATCHBAY EN ESTE CANAL (0 activas):'),
          findsOneWidget,
        );

        // External mute
        service.toggleChannelMute('canal_a');
        await tester.pump();
        expect(find.text('MUTEADO'), findsOneWidget);

        // External gain change
        service.setChannelGain('canal_a', 1.5);
        await tester.pump();
        expect(find.text('FADER DE CANAL (150%)'), findsOneWidget);

        // External plug connection
        service.connectPlugToChannel('plug_synth_out', 'canal_a');
        await tester.pump();
        expect(
          find.text('CONEXIONES PATCHBAY EN ESTE CANAL (1 activas):'),
          findsOneWidget,
        );

        // Internal plug disconnection via FilterChip
        await tester.tap(
          find.byKey(const Key('channel_inspector_plug_chip_plug_synth_out')),
        );
        await tester.pump();
        expect(
          find.text('CONEXIONES PATCHBAY EN ESTE CANAL (0 activas):'),
          findsOneWidget,
        );
        expect(service.plugs['plug_synth_out']!.isConnected, isFalse);

        // External play bus & BPM/Key update
        service.publishChannelParameters(
          'canal_a',
          isPlaying: true,
          bpm: 132.0,
          key: '9A',
        );
        await tester.pump();
        expect(find.text('STOP BUS'), findsOneWidget);
        expect(find.textContaining('132.0 BPM • 9A'), findsOneWidget);

        // External rename
        service.renameChannel('canal_a', 'Canal A Remoto');
        await tester.pump();
        expect(find.text('Canal A Remoto'), findsOneWidget);
      },
    );

    testWidgets(
      'Preserves backward-compatible StudioRenameChannelModal.show and helper entrypoints',
      (tester) async {
        final service = StudioPatchbayRoutingService.isolated();
        service.resetToDefaults();
        addTearDown(service.dispose);

        final channel = service.channels.first;

        await pumpInspectorModal(
          tester,
          routingService: service,
          openAction: (ctx) => StudioRenameChannelModal.show(
            ctx,
            routingService: service,
            channel: channel,
          ),
        );

        expect(find.byType(StudioRenameChannelModal), findsOneWidget);
        expect(find.text('Inspector de Canal'), findsOneWidget);
        await tester.tap(find.byKey(const Key('channel_inspector_close_btn')));
        await tester.pumpAndSettle();

        await pumpInspectorModal(
          tester,
          routingService: service,
          openAction: (ctx) => showStudioRenameChannelModal(
            ctx,
            routingService: service,
            channel: channel,
          ),
        );
        expect(find.text('Inspector de Canal'), findsOneWidget);
      },
    );

    testWidgets('Renders cleanly under light and dark StudioDesignTokens', (
      tester,
    ) async {
      for (final tokens in [
        StudioDesignTokens.studioLight,
        StudioDesignTokens.studioDark,
        StudioDesignTokens.studioOledMonochrome,
      ]) {
        final service = StudioPatchbayRoutingService.isolated();
        service.resetToDefaults();

        await pumpInspectorModal(
          tester,
          routingService: service,
          tokens: tokens,
        );

        final dialog = tester.widget<Dialog>(find.byType(Dialog));
        expect(dialog.backgroundColor, equals(tokens.panelBackground));
        expect(find.text('Inspector de Canal'), findsOneWidget);
        expect(find.text('Cerrar'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('channel_inspector_close_btn')));
        await tester.pumpAndSettle();
        service.dispose();
      }
    });
  });
}
