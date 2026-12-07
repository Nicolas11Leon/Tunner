import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/features/acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import 'package:tunner/features/drone/presentation/harmonic_drone_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_screen.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

void main() {
  group('DND-US-6.1 Tuning Preset (.tpreset) Drop Tests (#520)', () {
    Widget buildHarness({
      required TunerViewModel viewModel,
      required StudioDragDropRouter router,
      required StudioDragSessionController sessionController,
      required StudioDragPayload dragPayload,
      required Widget target,
    }) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<TunerViewModel>.value(value: viewModel),
          Provider<StudioDragDropRouter>.value(value: router),
          Provider<StudioDragSessionController>.value(value: sessionController),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: 60,
                  child: Center(
                    child: StudioDraggableCard(
                      key: const Key('test_tpreset_source'),
                      payload: dragPayload,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(dragPayload.title),
                      ),
                    ),
                  ),
                ),
                Expanded(child: target),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets(
      'dropping a .tpreset onto TunerScreen applies referenceHz and temperament',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel();
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        final payload = StudioDragPayload(
          id: 'preset_432_pyth',
          kind: StudioDragPayloadKind.tuningPreset,
          title: 'Barroco_432.tpreset',
          extension: 'tpreset',
          referenceHz: 432.0,
          metadata: const <String, Object?>{'temperamentId': 'pythagorean'},
        );

        await tester.pumpWidget(
          buildHarness(
            viewModel: vm,
            router: router,
            sessionController: session,
            dragPayload: payload,
            target: const TunerScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(vm.referencePitch, 440.0);
        expect(vm.selectedTemperament.id, 'equal');

        final source = find.byKey(const Key('test_tpreset_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_tuner_reference'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(vm.referencePitch, closeTo(432.0, 0.01));
        expect(vm.selectedTemperament.id, 'pythagorean');
      },
    );

    testWidgets(
      'dropping a .tpreset onto HarmonicDroneModal applies referenceHz, temperament, and drone root',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel();
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        final payload = StudioDragPayload(
          id: 'preset_415_just',
          kind: StudioDragPayloadKind.tuningPreset,
          title: 'Renacimiento_415.tpreset',
          extension: 'tpreset',
          referenceHz: 415.0,
          musicalKey: 'D',
          metadata: const <String, Object?>{'temperamentId': 'just_intonation'},
        );

        await tester.pumpWidget(
          buildHarness(
            viewModel: vm,
            router: router,
            sessionController: session,
            dragPayload: payload,
            target: const HarmonicDroneModal(),
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_tpreset_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_harmonic_drone'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(vm.referencePitch, closeTo(415.0, 0.01));
        expect(vm.selectedTemperament.id, 'just_intonation');
        expect(vm.temperamentRootKey, 2); // D
        expect(vm.droneConfig.rootNoteIndex, 2);
      },
    );

    testWidgets(
      'dropping a JSON .tpreset onto HarmonicSpectrogramModal (Acoustic Lab) applies referenceHz and temperament',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel();
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        final jsonBytes = Uint8List.fromList(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'referencePitch': 442.0,
              'temperamentId': 'pythagorean',
            }),
          ),
        );

        final payload = StudioDragPayload(
          id: 'preset_442_json',
          kind: StudioDragPayloadKind.tuningPreset,
          title: 'Orquesta_442.tpreset',
          extension: 'tpreset',
          bytes: jsonBytes,
        );

        await tester.pumpWidget(
          buildHarness(
            viewModel: vm,
            router: router,
            sessionController: session,
            dragPayload: payload,
            target: const HarmonicSpectrogramModal(),
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_tpreset_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_acoustic_lab'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(vm.referencePitch, closeTo(442.0, 0.01));
        expect(vm.selectedTemperament.id, 'pythagorean');
      },
    );
  });
}
