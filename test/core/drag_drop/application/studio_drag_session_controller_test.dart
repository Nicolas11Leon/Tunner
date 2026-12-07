import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';

void main() {
  group('StudioDragSessionController', () {
    late StudioDragDropRouter router;
    late StudioDragSessionController controller;
    late StudioDragPayload audioPayload;

    setUp(() {
      router = StudioDragDropRouter();
      controller = StudioDragSessionController(router: router);
      audioPayload = StudioDragPayload(
        id: 'track-1',
        kind: StudioDragPayloadKind.audioFile,
        title: 'Groove.wav',
        extension: 'wav',
      );

      router.registerTarget(
        StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        ),
        (payload, action, modifier) async => StudioDropExecutionResult.ok(
          'Cargado ${payload.title} (${action.actionId})',
          undoLabel: 'Deshacer carga',
        ),
      );

      router.registerTarget(
        StudioDropTargetDescriptor(
          targetId: 'sheet-viewer',
          zone: StudioDropTargetZone.sheetMusicViewer,
          label: 'Visor Partituras',
        ),
        (payload, action, modifier) async =>
            const StudioDropExecutionResult.ok('Abierto'),
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test(
      'follows deterministic state machine idle -> dragging -> hoveringTarget -> resolving -> committed -> idle',
      () async {
        final observedPhases = <StudioDragSessionPhase>[];
        controller.addListener(() {
          observedPhases.add(controller.state.phase);
        });

        expect(controller.state.phase, StudioDragSessionPhase.idle);
        expect(controller.state.isActive, isFalse);

        controller.startDrag(audioPayload);
        expect(controller.state.phase, StudioDragSessionPhase.dragging);
        expect(controller.state.isActive, isTrue);
        expect(controller.isTargetCompatible('deck-a'), isTrue);
        expect(controller.isTargetCompatible('sheet-viewer'), isFalse);

        controller.enterTarget('deck-a');
        expect(controller.state.phase, StudioDragSessionPhase.hoveringTarget);
        expect(controller.state.hoveredTargetId, 'deck-a');
        expect(controller.state.activeResolution?.isAccepted, isTrue);

        controller.updateModifier(StudioDropModifier.shiftAppend);
        expect(controller.state.modifier, StudioDropModifier.shiftAppend);
        expect(
          controller.state.activeResolution?.primaryAction?.actionId,
          'queue_dj_deck_a',
        );

        final result = await controller.commitDrop();
        expect(result.success, isTrue);
        expect(result.message, contains('queue_dj_deck_a'));
        expect(controller.state.phase, StudioDragSessionPhase.committed);
        expect(controller.state.activePayload, isNull);
        expect(controller.state.lastResult, equals(result));

        controller.clearFeedback();
        expect(controller.state.phase, StudioDragSessionPhase.idle);
        expect(controller.state.lastResult, isNull);

        expect(
          observedPhases,
          equals(<StudioDragSessionPhase>[
            StudioDragSessionPhase.dragging,
            StudioDragSessionPhase.hoveringTarget,
            StudioDragSessionPhase.hoveringTarget, // updateModifier
            StudioDragSessionPhase.resolving,
            StudioDragSessionPhase.committed,
            StudioDragSessionPhase.idle,
          ]),
        );
      },
    );

    test('supports hoveringTab and leaveTarget/leaveTab transitions', () {
      controller.startDrag(audioPayload);
      controller.enterTab(3);
      expect(controller.state.phase, StudioDragSessionPhase.hoveringTab);
      expect(controller.state.hoveredTabIndex, 3);

      controller.leaveTab(99); // mismatch ignored
      expect(controller.state.hoveredTabIndex, 3);

      controller.leaveTab(3);
      expect(controller.state.phase, StudioDragSessionPhase.dragging);
      expect(controller.state.hoveredTabIndex, isNull);

      controller.enterTarget('deck-a');
      controller.leaveTarget('other'); // mismatch ignored
      expect(controller.state.hoveredTargetId, 'deck-a');

      controller.leaveTarget('deck-a');
      expect(controller.state.phase, StudioDragSessionPhase.dragging);
      expect(controller.state.hoveredTargetId, isNull);
    });

    test(
      'cancels immediately on cancelDrag and ignores stale in-flight commit',
      () async {
        final completer = Completer<StudioDropExecutionResult>();
        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'slow-deck',
            zone: StudioDropTargetZone.djDeckB,
            label: 'Slow Deck',
          ),
          (payload, action, modifier) => completer.future,
        );

        controller.startDrag(audioPayload);
        controller.enterTarget('slow-deck');

        final pendingCommit = controller.commitDrop();
        expect(controller.state.phase, StudioDragSessionPhase.resolving);

        // Re-entrancy guard blocks concurrent commitDrop.
        final reentrantResult = await controller.commitDrop();
        expect(reentrantResult.success, isFalse);
        expect(reentrantResult.message, contains('en curso'));

        // User presses Escape mid-flight.
        controller.cancelDrag();
        expect(controller.state.phase, StudioDragSessionPhase.cancelled);
        expect(controller.state.activePayload, isNull);

        // Late completion must not overwrite cancelled state.
        completer.complete(const StudioDropExecutionResult.ok('Late'));
        final cancelledCommitResult = await pendingCommit;
        expect(cancelledCommitResult.success, isFalse);
        expect(controller.state.phase, StudioDragSessionPhase.cancelled);
      },
    );

    test(
      'rejects drop on incompatible target or without hovered target',
      () async {
        controller.startDrag(audioPayload);
        final noTargetResult = await controller.commitDrop();
        expect(noTargetResult.success, isFalse);
        expect(controller.state.phase, StudioDragSessionPhase.rejected);

        controller.startDrag(audioPayload);
        controller.enterTarget('sheet-viewer');
        final incompatibleResult = await controller.commitDrop();
        expect(incompatibleResult.success, isFalse);
        expect(controller.state.phase, StudioDragSessionPhase.rejected);
        expect(controller.state.lastResult, equals(incompatibleResult));
      },
    );

    test('notifies granular per-target listeners only for affected targets', () {
      var deckACalls = 0;
      var sheetViewerCalls = 0;

      void onDeckA() => deckACalls++;
      void onSheetViewer() => sheetViewerCalls++;

      controller.addTargetListener('deck-a', onDeckA);
      controller.addTargetListener('sheet-viewer', onSheetViewer);

      // startDrag notifies all registered target listeners so they can show compatibility glow.
      controller.startDrag(audioPayload);
      expect(deckACalls, 1);
      expect(sheetViewerCalls, 1);

      // Hovering deck-a only notifies deck-a, NOT sheet-viewer.
      controller.enterTarget('deck-a');
      expect(deckACalls, 2);
      expect(sheetViewerCalls, 1);

      // Updating modifier while hovering deck-a only notifies deck-a.
      controller.updateModifier(StudioDropModifier.altSecondary);
      expect(deckACalls, 3);
      expect(sheetViewerCalls, 1);

      // Leaving deck-a only notifies deck-a.
      controller.leaveTarget('deck-a');
      expect(deckACalls, 4);
      expect(sheetViewerCalls, 1);

      controller.removeTargetListener('deck-a', onDeckA);
      controller.enterTarget('deck-a');
      expect(deckACalls, 4);
    });

    test(
      'dispose prevents subsequent mutations and notifications cleanly',
      () async {
        var calls = 0;
        controller.addListener(() => calls++);
        controller.dispose();

        expect(controller.isDisposed, isTrue);
        controller.startDrag(audioPayload);
        controller.enterTarget('deck-a');
        controller.cancelDrag();
        final result = await controller.commitDrop();
        expect(result.success, isFalse);
        expect(calls, 0);
      },
    );
  });
}
