import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_channel_fx_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_beat_fx_panel.dart';

void main() {
  group('DjChannelFxEntity Beat FX Domain', () {
    test('Supports all 5 Beat FX algorithms and rhythmic divisions', () {
      expect(
        DjBeatFxType.values.map((e) => e.name),
        containsAll(['echo', 'flanger', 'phaser', 'gater', 'vinylBrake']),
      );
      expect(
        DjBeatFxDivision.values.map((e) => e.label),
        containsAll([
          '1/8',
          '1/4',
          '1/2T',
          '1/4.',
          '1/2',
          '1/2.',
          '1',
          '2',
          '4',
        ]),
      );
    });

    test('Calculates exact BPM-synced period, samples, and LFO Hz', () {
      const fx = DjChannelFxEntity(
        beatFxType: DjBeatFxType.flanger,
        beatFxDivision: DjBeatFxDivision.halfBeat,
      );
      expect(fx.calculateBeatFxPeriodMs(bpm: 120.0), closeTo(250.0, 0.01));
      expect(fx.calculateBeatFxSamples(bpm: 120.0, sampleRate: 48000), 12000);
      expect(fx.calculateBeatFxLfoHz(bpm: 120.0), closeTo(4.0, 0.001));
    });

    test('Clamps beatFxDryWet and beatFxParam to [0.0, 1.0]', () {
      final fx = const DjChannelFxEntity().copyWith(
        beatFxDryWet: 1.5,
        beatFxParam: -0.4,
      );
      expect(fx.beatFxDryWet, 1.0);
      expect(fx.beatFxParam, 0.0);
    });
  });

  group('DjConsoleViewModel Beat FX Sync', () {
    late MemoryDjDeckAudioPlayer player;
    late DjConsoleViewModel vm;

    setUp(() {
      player = MemoryDjDeckAudioPlayer();
      vm = DjConsoleViewModel(
        orchestrator: DjPerformanceOrchestrator(),
        deckAudioPlayer: player,
      );
    });

    tearDown(() => vm.dispose());

    test('Forwards Beat FX state and BPM changes to IDjDeckAudioGraphFx', () {
      vm.toggleBeatFx('A');
      vm.setBeatFxType('A', DjBeatFxType.phaser);
      vm.setBeatFxDivision('A', DjBeatFxDivision.oneBeat);
      vm.setBeatFxParams('A', dryWet: 0.75, param: 0.60);

      expect(vm.fxA.isBeatFxActive, isTrue);
      expect(vm.fxA.beatFxType, DjBeatFxType.phaser);
      expect(vm.fxA.beatFxDivision, DjBeatFxDivision.oneBeat);
      expect(player.beatFxActiveA, isTrue);
      expect(player.beatFxTypeA, DjBeatFxType.phaser);
      expect(player.beatFxFactorA, 1.0);
      expect(player.beatFxDryWetA, closeTo(0.75, 0.001));
      expect(player.beatFxParamA, closeTo(0.60, 0.001));

      vm.syncDeckToBpm('A', 132.0);
      expect(player.beatFxBpmA, closeTo(132.0, 0.5));
    });
  });

  group('DjBeatFxPanel Widget', () {
    testWidgets('Renders all 5 effects, divisions, and toggles state', (
      tester,
    ) async {
      final player = MemoryDjDeckAudioPlayer();
      final vm = DjConsoleViewModel(
        orchestrator: DjPerformanceOrchestrator(),
        deckAudioPlayer: player,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: vm,
              builder: (context, _) => DjBeatFxPanel(
                deckId: 'A',
                vm: vm,
                accentColor: Colors.cyanAccent,
              ),
            ),
          ),
        ),
      );

      expect(find.text('BEAT FX'), findsOneWidget);
      expect(find.text('ECHO'), findsOneWidget);
      expect(find.text('FLANGER'), findsOneWidget);
      expect(find.text('PHASER'), findsOneWidget);
      expect(find.text('GATER'), findsOneWidget);
      expect(find.text('VINYL BRAKE'), findsOneWidget);

      await tester.tap(find.byKey(const Key('deck_A_beat_fx_toggle')));
      await tester.pumpAndSettle();
      expect(vm.fxA.isBeatFxActive, isTrue);

      await tester.tap(find.byKey(const Key('deck_A_beat_fx_type_vinylBrake')));
      await tester.pumpAndSettle();
      expect(vm.fxA.beatFxType, DjBeatFxType.vinylBrake);
      expect(player.beatFxTypeA, DjBeatFxType.vinylBrake);
    });
  });
}
