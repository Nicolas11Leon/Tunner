import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/features/modular_rack/presentation/rack_unit_card.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/practice_recorder/data/audio_playback_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/pcm_wav_synthesizer.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

void main() {
  group(
    'A2-US-1.14 (Issue #323): DJ Lifecycle and Injected Dependencies Tests',
    () {
      late Directory tempDir;

      setUp(() async {
        tempDir = await Directory.systemTemp.createTemp(
          'tunner_dj_lifecycle_test_',
        );
      });

      tearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      test(
        'SYN-23: DjConsoleViewModel created via StudioCompositionRoot uses real injected services',
        () async {
          final root = StudioCompositionRoot.create(
            rootDirectoryProvider: () async => tempDir,
            disablePlatformPlugins: true,
          );
          addTearDown(root.dispose);

          final djVm = root.createDjConsoleViewModel();
          addTearDown(djVm.dispose);

          expect(djVm, isNotNull);
          expect(djVm.isTickerActive, isFalse);
        },
      );

      test('SYN-39: cerrar DjConsoleViewModel o TunerViewModel no detiene el '
          'dron del sintetizador compartido del root', () async {
        final root = StudioCompositionRoot.create(
          rootDirectoryProvider: () async => tempDir,
          disablePlatformPlugins: true,
        );
        addTearDown(root.dispose);

        final synth = root.audioSynthesizerService;
        final droneChannel = root.audioEngine.getChannel('harmonic_drone');
        final tunerVm = root.createTunerViewModel(seedDefaults: false);
        final djVm = root.createDjConsoleViewModel();

        expect(djVm.ownsSynthesizer, isFalse);
        expect(tunerVm.ownsSynthesizer, isFalse);
        expect(identical(djVm.audioSynthesizer, synth), isTrue);

        await synth.startDroneLoop(
          PcmWavSynthesizer.generateMetronomeClickWav(isDownbeat: true),
        );
        expect(synth.isDroneLoopPlaying, isTrue);
        expect(droneChannel.isPlaying, isTrue);

        djVm.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(synth.isDroneLoopPlaying, isTrue);
        expect(droneChannel.isPlaying, isTrue);

        tunerVm.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(synth.isDroneLoopPlaying, isTrue);
        expect(droneChannel.isPlaying, isTrue);
      });

      test(
        'SYN-39b: con ownsSynthesizer true el ViewModel si libera el sintetizador',
        () async {
          final synth = AudioSynthesizerService(disablePlatformPlugin: true);
          await synth.startDroneLoop(
            PcmWavSynthesizer.generateMetronomeClickWav(isDownbeat: true),
          );
          expect(synth.isDroneLoopPlaying, isTrue);

          final djVm = DjConsoleViewModel(
            audioSynthesizer: synth,
            ownsSynthesizer: true,
          );
          expect(djVm.ownsSynthesizer, isTrue);
          djVm.dispose();

          expect(synth.isDroneLoopPlaying, isFalse);
        },
      );

      test(
        'SYN-54: ownsEngine es false con motor inyectado y true solo cuando el '
        'servicio crea su propio motor',
        () {
          final injectedEngine = StudioAudioEngine.isolated();
          final injected = AudioPlaybackService(
            audioEngine: injectedEngine,
            disablePlatformPlugin: true,
          );
          addTearDown(injected.dispose);
          expect(injected.ownsEngine, isFalse);
          expect(injected.audioEngine, same(injectedEngine));

          final selfOwned = AudioPlaybackService(disablePlatformPlugin: true);
          addTearDown(selfOwned.dispose);
          expect(selfOwned.ownsEngine, isTrue);

          final injectedSynth = AudioSynthesizerService(
            audioEngine: injectedEngine,
          );
          addTearDown(injectedSynth.dispose);
          expect(injectedSynth.ownsEngine, isFalse);

          final selfOwnedSynth = AudioSynthesizerService(
            disablePlatformPlugin: true,
          );
          addTearDown(selfOwnedSynth.dispose);
          expect(selfOwnedSynth.ownsEngine, isTrue);
        },
      );

      testWidgets(
        'ARCH-06 & SYN-23: RackUnitCard renders correctly without overflow',
        (tester) async {
          final root = StudioCompositionRoot.create(
            rootDirectoryProvider: () async => tempDir,
            disablePlatformPlugins: true,
          );
          addTearDown(() {
            root.dispose();
          });

          final tunerVm = root.createTunerViewModel(seedDefaults: false);
          addTearDown(tunerVm.dispose);

          final modularRackVm = root.createModularRackViewModel();
          addTearDown(() {
            modularRackVm.dispose();
          });

          final module = RackModuleEntity(
            moduleId: 'dj_unit_1',
            title: 'DJ Studio',
            moduleType: RackModuleType.djConsole,
            viewMode: ModuleViewMode.expanded,
            orderIndex: 0,
            isPoweredOn: true,
          );

          tester.view.physicalSize = const Size(1200, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              home: MultiProvider(
                providers: [
                  Provider<StudioCompositionRoot>.value(value: root),
                  ChangeNotifierProvider<TunerViewModel>.value(value: tunerVm),
                  ChangeNotifierProvider<ModularRackViewModel>.value(
                    value: modularRackVm,
                  ),
                ],
                child: Scaffold(
                  body: SizedBox(
                    width: 1000,
                    child: RackUnitCard(
                      module: module,
                      viewModel: modularRackVm,
                      index: 0,
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pump();
          expect(find.text('DJ STUDIO'), findsOneWidget);
          expect(
            find.byKey(const Key('rack_dj_open_modal_btn')),
            findsOneWidget,
          );

          root.dispose();
        },
      );
    },
  );
}
