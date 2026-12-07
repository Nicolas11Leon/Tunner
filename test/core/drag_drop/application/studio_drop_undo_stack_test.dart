import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/i_studio_listenable.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';

void main() {
  StudioDropUndoEntry buildEntry({
    required String id,
    String description = 'Cargado en Deck A',
    String targetId = 'dj_deck_a',
    DateTime? timestamp,
    FutureOr<void> Function()? onUndo,
    FutureOr<void> Function()? onRedo,
  }) {
    return StudioDropUndoEntry(
      id: id,
      description: description,
      targetId: targetId,
      timestamp: timestamp,
      onUndo: onUndo ?? () {},
      onRedo: onRedo ?? () {},
    );
  }

  group('StudioDropUndoEntry', () {
    test('preserves explicit metadata and generates default timestamp', () {
      final fixedTime = DateTime.utc(2026, 4, 15, 12, 30, 0);
      final explicit = buildEntry(
        id: 'drop-1',
        description: 'Cargado en Deck A',
        targetId: 'dj_deck_a',
        timestamp: fixedTime,
      );

      expect(explicit.id, 'drop-1');
      expect(explicit.description, 'Cargado en Deck A');
      expect(explicit.targetId, 'dj_deck_a');
      expect(explicit.timestamp, fixedTime);
      expect(explicit.toString(), contains('drop-1'));
      expect(explicit.toString(), contains('dj_deck_a'));

      final before = DateTime.now();
      final generated = buildEntry(id: 'drop-2');
      final after = DateTime.now();

      expect(
        generated.timestamp.isAtSameMomentAs(before) ||
            generated.timestamp.isAfter(before),
        isTrue,
      );
      expect(
        generated.timestamp.isAtSameMomentAs(after) ||
            generated.timestamp.isBefore(after),
        isTrue,
      );
    });
  });

  group('StudioDropUndoStack', () {
    test('starts empty with default maxEntries of 50', () {
      final stack = StudioDropUndoStack();
      addTearDown(stack.dispose);

      expect(stack, isA<IStudioListenable>());
      expect(stack.maxEntries, kDefaultMaxDropUndoEntries);
      expect(kDefaultMaxDropUndoEntries, 50);
      expect(stack.canUndo, isFalse);
      expect(stack.canRedo, isFalse);
      expect(stack.isExecuting, isFalse);
      expect(stack.undoCount, 0);
      expect(stack.redoCount, 0);
      expect(stack.latestUndoEntry, isNull);
      expect(stack.latestRedoEntry, isNull);
      expect(stack.undoEntries, isEmpty);
      expect(stack.redoEntries, isEmpty);
    });

    test('throws ArgumentError when maxEntries is zero or negative', () {
      expect(() => StudioDropUndoStack(maxEntries: 0), throwsArgumentError);
      expect(() => StudioDropUndoStack(maxEntries: -5), throwsArgumentError);
    });

    test('records, undoes, and redoes entries in LIFO order', () async {
      final stack = StudioDropUndoStack();
      addTearDown(stack.dispose);

      final log = <String>[];
      var notifications = 0;
      stack.addListener(() => notifications++);

      final e1 = buildEntry(
        id: 'e1',
        description: 'Drop 1',
        targetId: 'deck_a',
        onUndo: () => log.add('undo:e1'),
        onRedo: () => log.add('redo:e1'),
      );
      final e2 = buildEntry(
        id: 'e2',
        description: 'Drop 2',
        targetId: 'deck_b',
        onUndo: () async {
          await Future<void>.delayed(Duration.zero);
          log.add('undo:e2');
        },
        onRedo: () async {
          await Future<void>.delayed(Duration.zero);
          log.add('redo:e2');
        },
      );

      stack.record(e1);
      stack.record(e2);

      expect(notifications, 2);
      expect(stack.canUndo, isTrue);
      expect(stack.canRedo, isFalse);
      expect(stack.undoCount, 2);
      expect(stack.redoCount, 0);
      expect(stack.latestUndoEntry, same(e2));
      expect(stack.latestRedoEntry, isNull);

      final undone1 = await stack.undo();
      expect(undone1, same(e2));
      expect(log, <String>['undo:e2']);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 1);
      expect(stack.latestUndoEntry, same(e1));
      expect(stack.latestRedoEntry, same(e2));
      expect(stack.canUndo, isTrue);
      expect(stack.canRedo, isTrue);

      final undone2 = await stack.undo();
      expect(undone2, same(e1));
      expect(log, <String>['undo:e2', 'undo:e1']);
      expect(stack.undoCount, 0);
      expect(stack.redoCount, 2);
      expect(stack.latestUndoEntry, isNull);
      expect(stack.latestRedoEntry, same(e1));
      expect(stack.canUndo, isFalse);
      expect(stack.canRedo, isTrue);

      final redone1 = await stack.redo();
      expect(redone1, same(e1));
      expect(log, <String>['undo:e2', 'undo:e1', 'redo:e1']);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 1);
      expect(stack.latestUndoEntry, same(e1));
      expect(stack.latestRedoEntry, same(e2));

      final redone2 = await stack.redo();
      expect(redone2, same(e2));
      expect(log, <String>['undo:e2', 'undo:e1', 'redo:e1', 'redo:e2']);
      expect(stack.undoCount, 2);
      expect(stack.redoCount, 0);
      expect(stack.latestUndoEntry, same(e2));
      expect(stack.latestRedoEntry, isNull);
      expect(notifications, 6);
    });

    test('recording a new entry clears the redo stack', () async {
      final stack = StudioDropUndoStack();
      addTearDown(stack.dispose);

      stack.record(buildEntry(id: 'e1'));
      stack.record(buildEntry(id: 'e2'));
      await stack.undo();

      expect(stack.redoCount, 1);
      expect(stack.canRedo, isTrue);

      final e3 = buildEntry(id: 'e3');
      stack.record(e3);

      expect(stack.redoCount, 0);
      expect(stack.canRedo, isFalse);
      expect(stack.latestRedoEntry, isNull);
      expect(stack.undoCount, 2);
      expect(stack.latestUndoEntry, same(e3));
    });

    test(
      'evicts oldest entries FIFO when exceeding maxEntries (default 50)',
      () {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        for (var i = 1; i <= 65; i++) {
          stack.record(buildEntry(id: 'drop-$i'));
        }

        expect(stack.undoCount, kDefaultMaxDropUndoEntries);
        expect(stack.undoEntries.first.id, 'drop-16');
        expect(stack.latestUndoEntry?.id, 'drop-65');
      },
    );

    test('respects custom maxEntries bound', () {
      final stack = StudioDropUndoStack(maxEntries: 3);
      addTearDown(stack.dispose);

      for (var i = 1; i <= 5; i++) {
        stack.record(buildEntry(id: 'e$i'));
      }

      expect(stack.undoCount, 3);
      expect(stack.undoEntries.map((e) => e.id).toList(), <String>[
        'e3',
        'e4',
        'e5',
      ]);
    });

    test(
      'returns null without notifying when undoing or redoing empty stack',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        var notifications = 0;
        stack.addListener(() => notifications++);

        expect(await stack.undo(), isNull);
        expect(await stack.redo(), isNull);
        expect(notifications, 0);
      },
    );

    test(
      'clear empties both stacks and avoids spurious notifications',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        var notifications = 0;
        stack.addListener(() => notifications++);

        stack.clear();
        expect(notifications, 0);

        stack.record(buildEntry(id: 'e1'));
        stack.record(buildEntry(id: 'e2'));
        await stack.undo();
        notifications = 0;

        stack.clear();
        expect(notifications, 1);
        expect(stack.undoCount, 0);
        expect(stack.redoCount, 0);
        expect(stack.canUndo, isFalse);
        expect(stack.canRedo, isFalse);

        stack.clear();
        expect(notifications, 1);
      },
    );

    test(
      're-entrancy guard blocks concurrent undo, redo, record, and clear during undo',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        final undoCompleter = Completer<void>();
        var undoCalls = 0;

        stack.record(buildEntry(id: 'e1'));
        stack.record(
          buildEntry(
            id: 'e2',
            onUndo: () {
              undoCalls++;
              return undoCompleter.future;
            },
          ),
        );

        final inFlightUndo = stack.undo();

        expect(stack.isExecuting, isTrue);
        expect(stack.canUndo, isFalse);
        expect(stack.canRedo, isFalse);

        // Concurrent operations while _isExecuting == true must be ignored.
        expect(await stack.undo(), isNull);
        expect(await stack.redo(), isNull);
        stack.record(buildEntry(id: 'reentrant-record'));
        stack.clear();

        expect(undoCalls, 1);
        expect(stack.undoCount, 1);
        expect(stack.redoCount, 0);

        undoCompleter.complete();
        final result = await inFlightUndo;

        expect(result?.id, 'e2');
        expect(stack.isExecuting, isFalse);
        expect(stack.undoCount, 1);
        expect(stack.redoCount, 1);
        expect(stack.latestUndoEntry?.id, 'e1');
        expect(stack.latestRedoEntry?.id, 'e2');
      },
    );

    test(
      're-entrancy guard blocks concurrent operations during redo',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        final redoCompleter = Completer<void>();
        var redoCalls = 0;

        stack.record(
          buildEntry(
            id: 'e1',
            onRedo: () {
              redoCalls++;
              return redoCompleter.future;
            },
          ),
        );
        await stack.undo();

        final inFlightRedo = stack.redo();

        expect(stack.isExecuting, isTrue);
        expect(stack.canUndo, isFalse);
        expect(stack.canRedo, isFalse);

        expect(await stack.redo(), isNull);
        expect(await stack.undo(), isNull);
        stack.record(buildEntry(id: 'ignored'));
        stack.clear();

        expect(redoCalls, 1);

        redoCompleter.complete();
        final result = await inFlightRedo;

        expect(result?.id, 'e1');
        expect(stack.isExecuting, isFalse);
        expect(stack.undoCount, 1);
        expect(stack.redoCount, 0);
      },
    );

    test(
      'restores entry and resets execution guard when onUndo throws',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        final failing = buildEntry(
          id: 'fail-undo',
          onUndo: () => throw StateError('undo failure'),
        );
        stack.record(failing);

        await expectLater(stack.undo(), throwsA(isA<StateError>()));

        expect(stack.isExecuting, isFalse);
        expect(stack.undoCount, 1);
        expect(stack.redoCount, 0);
        expect(stack.latestUndoEntry, same(failing));
        expect(stack.canUndo, isTrue);
      },
    );

    test(
      'restores entry and resets execution guard when onRedo throws',
      () async {
        final stack = StudioDropUndoStack();
        addTearDown(stack.dispose);

        final failing = buildEntry(
          id: 'fail-redo',
          onRedo: () => throw StateError('redo failure'),
        );
        stack.record(failing);
        await stack.undo();

        await expectLater(stack.redo(), throwsA(isA<StateError>()));

        expect(stack.isExecuting, isFalse);
        expect(stack.undoCount, 0);
        expect(stack.redoCount, 1);
        expect(stack.latestRedoEntry, same(failing));
        expect(stack.canRedo, isTrue);
      },
    );

    test('removeListener stops callbacks and dispose clears state', () async {
      final stack = StudioDropUndoStack();
      var count = 0;
      void listener() => count++;

      stack.addListener(listener);
      stack.record(buildEntry(id: 'e1'));
      expect(count, 1);

      stack.removeListener(listener);
      stack.record(buildEntry(id: 'e2'));
      expect(count, 1);

      stack.dispose();

      expect(stack.undoCount, 0);
      expect(stack.redoCount, 0);
      expect(stack.canUndo, isFalse);
      expect(stack.canRedo, isFalse);

      // Post-dispose calls are safe no-ops.
      stack.record(buildEntry(id: 'after-dispose'));
      expect(stack.undoCount, 0);
      expect(await stack.undo(), isNull);
      expect(await stack.redo(), isNull);
      stack.clear();
    });
  });
}
