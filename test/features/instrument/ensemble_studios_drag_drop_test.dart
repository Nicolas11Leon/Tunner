import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/features/instrument/presentation/drums_garageband_studio_widget.dart';
import 'package:tunner/features/instrument/presentation/ensemble_studio_drop_helper.dart';
import 'package:tunner/features/instrument/presentation/garageband_multi_instrument_hub_widget.dart';
import 'package:tunner/features/instrument/presentation/guitar_garageband_studio_widget.dart';
import 'package:tunner/features/instrument/presentation/piano_garageband_studio_widget.dart';

Widget _wrapStudio({
  required Widget child,
  required StudioDragDropRouter router,
  required StudioDragSessionController sessionController,
}) {
  final themeController = StudioThemeController(
    initialTokens: StudioDesignTokens.studioOledMonochrome,
  );
  return MultiProvider(
    providers: [
      Provider<StudioDragDropRouter>.value(value: router),
      Provider<StudioDragSessionController>.value(value: sessionController),
    ],
    child: MaterialApp(
      home: StudioThemeScope(
        controller: themeController,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-7.2 10 Simulable GarageBand Studios Drag & Drop Tests', () {
    testWidgets(
      'String studio (Guitar) accepts scoreFile and audioFile backing track with BPM & meter sync',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        addTearDown(sessionController.dispose);

        EnsembleStudioDropState? lastState;

        await tester.pumpWidget(
          _wrapStudio(
            router: router,
            sessionController: sessionController,
            child: GuitarGarageBandStudioWidget(
              onWorkDropped: (state) => lastState = state,
            ),
          ),
        );
        await tester.pump();

        final targetId = EnsembleStudioDropHelper.targetIdFor('guitar');
        expect(router.hasTarget(targetId), isTrue);
        expect(
          router.descriptorFor(targetId)?.zone,
          StudioDropTargetZone.ensembleStudio,
        );

        final scorePayload = StudioDragPayload(
          id: 'score_bossa_1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Bossa Nova Study',
          musicalKey: 'G',
          bpm: 124,
          metadata: const <String, Object?>{
            'meter': '3/4',
            'chords': <String>['G', 'Em', 'Am', 'D'],
          },
        );

        final scoreResult = await router.dispatch(scorePayload, targetId);
        await tester.pump();

        expect(scoreResult.success, isTrue);
        expect(lastState, isNotNull);
        expect(lastState!.isBackingTrack, isFalse);
        expect(lastState!.bpm, 124.0);
        expect(lastState!.meter, '3/4');
        expect(lastState!.chords, <String>['G', 'Em', 'Am', 'D']);
        expect(
          find.byKey(const Key('ensemble_drop_banner_guitar')),
          findsOneWidget,
        );
        expect(find.textContaining('124 BPM · 3/4'), findsOneWidget);

        // Drop a WAV audio backing track
        final audioPayload = StudioDragPayload(
          id: 'audio_backing_1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Acoustic Groove.wav',
          filePath: '/audio/acoustic_groove.wav',
          bpm: 96,
          metadata: const <String, Object?>{'meter': '4/4'},
        );

        final audioResult = await router.dispatch(audioPayload, targetId);
        await tester.pump();

        expect(audioResult.success, isTrue);
        expect(lastState!.isBackingTrack, isTrue);
        expect(lastState!.backingTrackPath, '/audio/acoustic_groove.wav');
        expect(lastState!.bpm, 96.0);
        expect(
          find.textContaining('Backing Track: Acoustic Groove.wav · 96 BPM'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Keyboard studio (Piano) accepts alexandriaSong and compressed .mp3 backing track',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        addTearDown(sessionController.dispose);

        EnsembleStudioDropState? lastState;

        await tester.pumpWidget(
          _wrapStudio(
            router: router,
            sessionController: sessionController,
            child: PianoGarageBandStudioWidget(
              onWorkDropped: (state) => lastState = state,
            ),
          ),
        );
        await tester.pump();

        final targetId = EnsembleStudioDropHelper.targetIdFor('piano');
        expect(router.hasTarget(targetId), isTrue);

        final alexPayload = StudioDragPayload(
          id: 'alex_clair_de_lune',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Clair de Lune',
          musicalKey: 'D',
          bpm: 72,
          metadata: const <String, Object?>{'meter': '9/8'},
        );

        final res1 = await router.dispatch(alexPayload, targetId);
        await tester.pump();

        expect(res1.success, isTrue);
        expect(lastState!.title, 'Clair de Lune');
        expect(lastState!.bpm, 72.0);
        expect(lastState!.meter, '9/8');
        expect(
          find.byKey(const Key('ensemble_drop_banner_piano')),
          findsOneWidget,
        );

        final mp3Payload = StudioDragPayload(
          id: 'audio_piano_mp3',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Piano Accompaniment.mp3',
          filePath: '/audio/piano_accompaniment.mp3',
          bpm: 84,
        );

        final resolution = router.evaluate(mp3Payload, targetId);
        expect(resolution.requiresTranscode, isTrue);

        final res2 = await router.dispatch(mp3Payload, targetId);
        await tester.pump();

        expect(res2.success, isTrue);
        expect(lastState!.isBackingTrack, isTrue);
        expect(lastState!.bpm, 84.0);
      },
    );

    testWidgets(
      'Percussion studio (Drums) syncs arbitrary BPM from dropped score and backing track cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        addTearDown(sessionController.dispose);

        EnsembleStudioDropState? lastState;

        await tester.pumpWidget(
          _wrapStudio(
            router: router,
            sessionController: sessionController,
            child: DrumsGarageBandStudioWidget(
              onWorkDropped: (state) => lastState = state,
            ),
          ),
        );
        await tester.pump();

        final targetId = EnsembleStudioDropHelper.targetIdFor('drums');
        expect(router.hasTarget(targetId), isTrue);

        // Non-preset BPM (118) verifies dropdown dynamically includes dropped BPM
        final scorePayload = StudioDragPayload(
          id: 'score_funk_pocket',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Funk Pocket Groove',
          bpm: 118,
          metadata: const <String, Object?>{'meter': '4/4'},
        );

        final res1 = await router.dispatch(scorePayload, targetId);
        await tester.pump();

        expect(res1.success, isTrue);
        expect(lastState!.bpm, 118.0);
        expect(
          find.byKey(const Key('ensemble_drop_banner_drums')),
          findsOneWidget,
        );
        expect(find.text('118 BPM'), findsOneWidget);

        final audioPayload = StudioDragPayload(
          id: 'audio_click_128',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Session Backing.wav',
          filePath: '/audio/session_backing.wav',
          bpm: 128,
        );

        final res2 = await router.dispatch(audioPayload, targetId);
        await tester.pump();

        expect(res2.success, isTrue);
        expect(lastState!.isBackingTrack, isTrue);
        expect(lastState!.bpm, 128.0);
        expect(find.text('128 BPM'), findsOneWidget);
      },
    );

    testWidgets(
      'GarageBandMultiInstrumentHubWidget exposes working ensembleStudio drop target across all 10 studios',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        addTearDown(sessionController.dispose);

        final receivedStudioIds = <String>[];

        await tester.pumpWidget(
          _wrapStudio(
            router: router,
            sessionController: sessionController,
            child: GarageBandMultiInstrumentHubWidget(
              onWorkDropped: (state) => receivedStudioIds.add(state.studioId),
            ),
          ),
        );
        await tester.pump();

        expect(GarageBandMultiInstrumentHubWidget.studioTabs.length, 10);

        for (final tab in GarageBandMultiInstrumentHubWidget.studioTabs) {
          final chipFinder = find.byKey(Key('hub_tab_${tab.id}'));
          await tester.ensureVisible(chipFinder);
          await tester.tap(chipFinder);
          await tester.pumpAndSettle();

          final targetId = EnsembleStudioDropHelper.targetIdFor(tab.id);
          expect(
            router.hasTarget(targetId),
            isTrue,
            reason: 'Studio ${tab.id} must register $targetId',
          );

          final payload = StudioDragPayload(
            id: 'song_${tab.id}',
            kind: StudioDragPayloadKind.alexandriaSong,
            title: 'Obra para ${tab.label}',
            bpm: 108,
            musicalKey: 'Am',
            metadata: const <String, Object?>{'meter': '4/4'},
          );

          final res = await router.dispatch(payload, targetId);
          await tester.pump();

          expect(
            res.success,
            isTrue,
            reason: 'Drop should succeed on studio ${tab.id}',
          );
          expect(
            find.byKey(Key('ensemble_drop_banner_${tab.id}')),
            findsOneWidget,
          );
        }

        expect(receivedStudioIds.length, 10);
      },
    );
  });
}
