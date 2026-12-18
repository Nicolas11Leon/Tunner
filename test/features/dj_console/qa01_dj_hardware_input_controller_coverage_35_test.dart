import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/data/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_keymap_profile_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_loop_region_port.dart';
import 'package:tunner/features/dj_console/domain/dj_skin_zone_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_smart_automix_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_stem_isolation_entity.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QA-01 DJ hardware input controller coverage', () {
    late MemoryDjDeckAudioPlayer player;
    late MemoryAudioSynthesizerService synthesizer;
    late DjConsoleViewModel viewModel;

    setUp(() {
      player = MemoryDjDeckAudioPlayer();
      synthesizer = MemoryAudioSynthesizerService();
      viewModel = DjConsoleViewModel(
        deckAudioPlayer: player,
        audioSynthesizer: synthesizer,
      );
    });

    tearDown(() => viewModel.dispose());

    test('hardware toggles, skin selection and stem actions delegate', () {
      expect(viewModel.showKeyBadges, isTrue);
      viewModel.toggleShowKeyBadges(false);
      expect(viewModel.showKeyBadges, isFalse);
      viewModel.toggleShowKeyBadges();
      expect(viewModel.showKeyBadges, isTrue);

      viewModel.toggleHardwareView();
      viewModel.toggleProWorkstation();
      expect(viewModel.isHardwareViewActive, isTrue);
      expect(viewModel.isProWorkstationActive, isTrue);
      viewModel.selectSkin('unknown-skin');
      expect(viewModel.activeSkin, isNotNull);

      viewModel.setStemGain('A', DjStemType.bass, 0.4);
      viewModel.toggleStem('A', DjStemType.bass);
      viewModel.applyStemPreset('A', 'instrumental');
      expect(viewModel.deckA.stems.bassGain, closeTo(0.4, 0.001));
    });

    test('learn mode captures input and binds selected zone action', () {
      const zone = DjSkinZoneEntity(
        id: 'play-a',
        label: 'Play A',
        controlType: DjControlType.button,
        action: DjAction.deckAPlayPause,
        normalizedX: 0.1,
        normalizedY: 0.1,
        normalizedWidth: 0.2,
        normalizedHeight: 0.2,
      );
      viewModel.selectZoneForMapping(zone);
      viewModel.toggleLearnMode();

      final handled = viewModel.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.keyP,
          logicalKey: LogicalKeyboardKey.keyP,
          timeStamp: Duration.zero,
        ),
      );

      expect(handled, isTrue);
      expect(viewModel.lastCapturedInputToken, 'P');
      expect(viewModel.deckA.isPlaying, isFalse);
      viewModel.toggleLearnMode();
      expect(viewModel.selectedZoneForMapping, isNull);
      expect(viewModel.lastCapturedInputToken, isNull);
    });

    test(
      'non-down keys are ignored and unknown down keys reach input service',
      () {
        final keyUp = viewModel.handleKeyEvent(
          const KeyUpEvent(
            physicalKey: PhysicalKeyboardKey.f12,
            logicalKey: LogicalKeyboardKey.f12,
            timeStamp: Duration.zero,
          ),
        );
        expect(keyUp, isFalse);

        final unknown = viewModel.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.f12,
            logicalKey: LogicalKeyboardKey.f12,
            timeStamp: Duration.zero,
          ),
        );
        expect(unknown, isFalse);
        expect(viewModel.deckA.isPlaying, isFalse);

        viewModel.injectGamepadInput('unmapped-button');
        viewModel.injectGamepadInput('unmapped-button', isDown: false);
      },
    );

    testWidgets('editable text focus prevents hardware shortcut dispatch', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TextField(autofocus: true))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pump();
      final handled = viewModel.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.keyW,
          logicalKey: LogicalKeyboardKey.keyW,
          timeStamp: Duration.zero,
        ),
      );

      expect(handled, isFalse);
      expect(viewModel.deckA.isPlaying, isFalse);
    });

    test(
      'keymap profile is applied and a mapped key dispatches its action',
      () {
        viewModel.setKeymapProfile(
          const DjKeymapProfileEntity(
            id: 'qa-profile',
            name: 'QA profile',
            keyBindings: {'X': DjAction.deckBPlayPause},
          ),
        );
        final handled = viewModel.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.keyX,
            logicalKey: LogicalKeyboardKey.keyX,
            timeStamp: Duration.zero,
          ),
        );
        expect(handled, isTrue);
        expect(viewModel.deckB.isPlaying, isTrue);
        expect(player.isPlayingB, isTrue);
      },
    );

    test(
      'loop roll rejects missing duration, ignores duplicate and restores state',
      () {
        viewModel.orchestrator.loadTrack(
          'A',
          title: 'Empty loop roll',
          artist: 'QA',
          bpm: 120,
          durationMs: 0,
        );
        viewModel.beginLoopRoll('A');
        expect(viewModel.isLoopRollActive('A'), isFalse);

        viewModel.orchestrator.loadTrack(
          'A',
          title: 'Loop roll',
          artist: 'QA',
          bpm: 120,
          durationMs: 120000,
        );
        viewModel.beginLoopRoll('A');
        expect(viewModel.isLoopRollActive('A'), isTrue);
        viewModel.beginLoopRoll('A');
        viewModel.scratchDeck('A', 0.25);
        viewModel.endLoopRoll('A');
        expect(viewModel.isLoopRollActive('A'), isFalse);
        viewModel.endLoopRoll('A');
        expect(viewModel.isLoopRollActive('A'), isFalse);
      },
    );

    test('external sampler buffer is stored and sent to synthesizer', () {
      final samples = Float32List.fromList([0.0, 0.25, -0.25, 0.0]);
      viewModel.triggerSamplerBuffer(samples, sampleRate: 48000);

      expect(viewModel.lastSamplerBuffer, same(samples));
      expect(synthesizer.playedPcmWavs, hasLength(1));
      expect(synthesizer.playedPcmWavs.single.wavBytes, isNotEmpty);
      expect(synthesizer.playedPcmWavs.single.volume, closeTo(0.85, 0.001));
    });

    test(
      'automix, cue monitor and showcase lifecycle delegate and clean up',
      () {
        viewModel.startSmartAutomix(
          AutomixDirection.deckAToDeckB,
          durationBars: 4,
        );
        viewModel.cancelSmartAutomix();

        viewModel.toggleCueMonitor('B');
        expect(viewModel.cueMonitor.cueDeckB, isTrue);
        viewModel.toggleSplitCue();
        expect(viewModel.cueMonitor.isSplitCueActive, isTrue);

        viewModel.runShowcaseRoutine();
        expect(viewModel.isShowcaseRunning, isTrue);
        viewModel.runShowcaseRoutine();
        expect(viewModel.isShowcaseRunning, isFalse);
        viewModel.runShowcaseRoutine();
        viewModel.cancelShowcaseRoutine();
        expect(viewModel.showcaseStep, 0);
      },
    );

    test('cue and quantized loop actions synchronize deck B transport', () {
      viewModel.seekDeck('B', 900);
      viewModel.executeAction(DjAction.deckBCue);
      expect(
        player.positionB,
        Duration(milliseconds: viewModel.deckB.cuePositionMs),
      );

      viewModel.executeAction(DjAction.deckBLoopToggle);
      expect(viewModel.deckB.isLoopActive, isTrue);

      viewModel.executeAction(DjAction.deckBBeatJumpBack);
      expect(
        player.positionB,
        Duration(milliseconds: viewModel.deckB.currentPositionMs),
      );
      viewModel.executeAction(DjAction.deckBHotCue1);
      expect(viewModel.deckB.hotCues, contains(1));
    });

    test(
      'loop toggle shortcut clears loop region on audio engine for both decks (TF-DJ01)',
      () {
        final spyPlayer = _LoopRegionSpyPlayer();
        final vm = DjConsoleViewModel(
          deckAudioPlayer: spyPlayer,
          audioSynthesizer: synthesizer,
        );
        addTearDown(vm.dispose);

        for (final entry in [
          ('A', DjAction.deckALoopToggle),
          ('B', DjAction.deckBLoopToggle),
        ]) {
          final deckId = entry.$1;
          final action = entry.$2;
          vm.toggleLoop(deckId);
          expect(spyPlayer.calls.last.deckId, deckId);
          expect(spyPlayer.calls.last.startMs, isNotNull);
          expect(spyPlayer.calls.last.endMs, isNotNull);

          vm.executeAction(action);
          final deck = deckId == 'A' ? vm.deckA : vm.deckB;
          expect(deck.isLoopActive, isFalse);
          expect(spyPlayer.calls.last, (
            deckId: deckId,
            startMs: null,
            endMs: null,
          ));
        }
      },
    );
  });
}

class _LoopRegionSpyPlayer extends MemoryDjDeckAudioPlayer
    implements IDjLoopRegionPlayer {
  final List<({String deckId, int? startMs, double? endMs})> calls = [];

  @override
  bool setDeckLoopRegion(String deckId, int? startMs, double? endMs) {
    calls.add((deckId: deckId, startMs: startMs, endMs: endMs));
    return true;
  }
}
