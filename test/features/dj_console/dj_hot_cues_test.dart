import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/data/local_dj_hot_cue_store.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_hot_cue_bank.dart';
import 'package:tunner/features/dj_console/domain/dj_keymap_profile_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_context.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_hot_cue_controller.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_hot_cue_pad_grid.dart';

class _DelayedStore implements IDjHotCueStore {
  final requests = <String, Completer<DjHotCueBank?>>{};
  final saves = <String, DjHotCueBank>{};
  @override
  Future<DjHotCueBank?> load(String path) =>
      (requests[path] = Completer<DjHotCueBank?>()).future;
  @override
  Future<void> save(String path, DjHotCueBank bank) async {
    saves[path] = bank;
  }
}

void main() {
  test('eight actions set and jump independently on both decks', () {
    final orchestrator = DjPerformanceOrchestrator();
    for (var slot = 1; slot <= 8; slot++) {
      orchestrator.executeAction(DjHotCueActions.deckA[slot - 1]);
      orchestrator.executeAction(DjHotCueActions.deckB[slot - 1]);
    }
    expect(orchestrator.deckA.hotCues.length, 8);
    expect(orchestrator.deckB.hotCues.length, 8);
    orchestrator.executeAction(DjAction.deckANudgeForward);
    orchestrator.executeAction(DjAction.deckAHotCue8);
    expect(orchestrator.deckA.currentPositionMs, 0);
    expect(orchestrator.deckA.isPlaying, isTrue);
    orchestrator.setHotCueStyle(
      'A',
      8,
      const DjHotCueStyle(label: 'Drop', color: 0xff123456),
    );
    expect(orchestrator.deckA.hotCueStyles[8]?.label, 'Drop');
    expect(orchestrator.deckB.hotCueStyles, isEmpty);
    orchestrator.clearHotCue('A', 8);
    expect(orchestrator.deckA.hotCues.containsKey(8), isFalse);
    expect(orchestrator.deckA.hotCueStyles.containsKey(8), isFalse);
    orchestrator.triggerHotCue('A', 0);
    orchestrator.triggerHotCue('A', 9);
    expect(orchestrator.deckA.hotCues.length, 7);
  });

  test('default shortcuts resolve the additional cue actions', () {
    final profile = DjKeymapProfileEntity.defaultErgonomic();
    expect(profile.resolveAction('r'), DjAction.deckAHotCue5);
    expect(profile.resolveAction('f'), DjAction.deckAHotCue8);
    expect(profile.resolveAction('p'), DjAction.deckBHotCue5);
    expect(profile.resolveAction(';'), DjAction.deckBHotCue8);
  });

  test('bank round trip validates corrupt entries and defaults', () {
    final bank = DjHotCueBank(
      positions: {1: 123, 8: 456},
      styles: {8: const DjHotCueStyle(label: 'Drop', color: 0xff123456)},
    );
    final decoded = DjHotCueBank.fromJson(
      jsonDecode(jsonEncode(bank.toJson())),
    );
    expect(decoded.positions, bank.positions);
    expect(decoded.styles[8]?.label, 'Drop');
    expect(decoded.styles[8]?.color, 0xff123456);
    final invalid = DjHotCueBank.fromJson({
      'version': 1,
      'cues': {
        '0': {'positionMs': 5},
        '9': {'positionMs': 5},
        '2': {'positionMs': -1},
        '3': {'positionMs': 10, 'color': -1},
      },
    });
    expect(invalid.positions, {3: 10});
    expect(invalid.styles[3]?.label, 'Cue 3');
    expect(DjHotCueBank.fromJson(null).positions, isEmpty);
  });

  test('local store preserves concurrent saves and empty banks', () async {
    final directory = await Directory.systemTemp.createTemp('tunner_hot_cues_');
    addTearDown(() => directory.delete(recursive: true));
    final store = LocalDjHotCueStore(directoryProvider: () async => directory);
    await Future.wait([
      store.save('/a.wav', DjHotCueBank(positions: {1: 10})),
      store.save('/b.wav', DjHotCueBank(positions: {8: 80})),
    ]);
    expect((await store.load('/a.wav'))?.positions, {1: 10});
    expect((await store.load('/b.wav'))?.positions, {8: 80});
    await store.save('/a.wav', DjHotCueBank());
    expect((await store.load('/a.wav'))?.positions, isEmpty);
    expect(await store.load('/missing.wav'), isNull);
  });

  test('restoration preserves edits and ignores a replaced track', () async {
    final store = _DelayedStore();
    final ctx = DjVmContext(hotCueStore: store);
    final controller = DjVmHotCueController(ctx);
    ctx.orchestrator.loadTrack(
      'A',
      title: 'A',
      artist: '',
      bpm: 120,
      durationMs: 1000,
      audioPath: '/a.wav',
    );
    final restore = controller.restore('A');
    ctx.orchestrator.triggerHotCue('A', 2);
    controller.persist('A', 2);
    store.requests['/a.wav']!.complete(
      DjHotCueBank(positions: {1: 100, 2: 200}),
    );
    await restore;
    expect(ctx.deckA.hotCues, {1: 100, 2: 0});
    expect(store.saves['/a.wav']?.positions, {1: 100, 2: 0});

    ctx.orchestrator.loadTrack(
      'A',
      title: 'B',
      artist: '',
      bpm: 120,
      durationMs: 1000,
      audioPath: '/b.wav',
    );
    final stale = controller.restore('A');
    ctx.orchestrator.loadTrack(
      'A',
      title: 'C',
      artist: '',
      bpm: 120,
      durationMs: 1000,
      audioPath: '/c.wav',
    );
    final current = controller.restore('A');
    store.requests['/b.wav']!.complete(DjHotCueBank(positions: {1: 500}));
    store.requests['/c.wav']!.complete(DjHotCueBank(positions: {3: 300}));
    await Future.wait([stale, current]);
    expect(ctx.deckA.hotCues, {3: 300});
    ctx.isDisposed = true;
    ctx.telemetryNotifier.dispose();
  });

  testWidgets('pads expose eight slots and edit labels and colors', (
    tester,
  ) async {
    final triggered = <int>[];
    DjHotCueStyle? edited;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DjHotCuePadGrid(
            deckId: 'B',
            deck: const DjDeckEntity(deckId: 'B', hotCues: {8: 123}),
            accentColor: Colors.cyan,
            onTriggerHotCue: triggered.add,
            onClearHotCue: (_) {},
            onEditHotCue: (slot, style) {
              expect(slot, 8);
              edited = style;
            },
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      expect(find.byKey(Key('deck_B_hotcue_$i')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('deck_B_hotcue_7')));
    expect(triggered, [8]);
    await tester.tap(find.byTooltip('Editar etiquetas y colores'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cue 8'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Drop');
    await tester.tap(find.byTooltip('Color ffef5350'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(edited?.label, 'Drop');
    expect(edited?.color, 0xffef5350);
  });

  testWidgets(
    'DjHotCuePadGrid tooltip clarifies Slip Mode hold behavior vs delete (TF-DJ03)',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DjHotCuePadGrid(
              deckId: 'A',
              deck: const DjDeckEntity(
                deckId: 'A',
                isSlipModeActive: true,
                hotCues: {1: 1000},
              ),
              accentColor: Colors.cyan,
              onTriggerHotCue: (_) {},
              onClearHotCue: (_) {},
              onBeginHotCueHold: (_) {},
              onEndHotCueHold: (_) {},
            ),
          ),
        ),
      );

      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip).first);
      expect(tooltip.message, contains('Slip'));
      expect(tooltip.message, isNot(endsWith('mantener para borrar')));
    },
  );
}
