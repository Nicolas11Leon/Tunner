import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_compatibility_registry.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';

StudioDragPayload _samplePayloadForKind(
  StudioDragPayloadKind kind, {
  String? extension,
}) {
  switch (kind) {
    case StudioDragPayloadKind.audioFile:
      return StudioDragPayload(
        id: 'audio-${extension ?? 'wav'}',
        kind: kind,
        title: 'Sample.${extension ?? 'wav'}',
        extension: extension ?? 'wav',
      );
    case StudioDragPayloadKind.scoreFile:
      return StudioDragPayload(
        id: 'score-1',
        kind: kind,
        title: 'Etude.musicxml',
        extension: 'musicxml',
      );
    case StudioDragPayloadKind.alexandriaSong:
      return StudioDragPayload(
        id: 'alex-1',
        kind: kind,
        title: 'Nocturno Op. 9',
      );
    case StudioDragPayloadKind.tuningPreset:
      return StudioDragPayload(
        id: 'preset-1',
        kind: kind,
        title: 'Just Intonation 432Hz',
        referenceHz: 432.0,
      );
    case StudioDragPayloadKind.rackTool:
      return StudioDragPayload(
        id: 'rack-1',
        kind: kind,
        title: 'Schroeder Reverb',
        toolId: 'reverb_schroeder',
      );
    case StudioDragPayloadKind.djBlueprint:
      return StudioDragPayload(
        id: 'bp-1',
        kind: kind,
        title: 'Pioneer DDJ Layout',
      );
    case StudioDragPayloadKind.dockPanel:
      return StudioDragPayload(
        id: 'dock-1',
        kind: kind,
        title: 'Analizador Espectral',
        panelId: 'spectral_panel',
      );
    case StudioDragPayloadKind.mediaClip:
      return StudioDragPayload(
        id: 'clip-${extension ?? 'wav'}',
        kind: kind,
        title: 'Clip.${extension ?? 'wav'}',
        extension: extension ?? 'wav',
      );
    case StudioDragPayloadKind.projectBundle:
      return StudioDragPayload(
        id: 'proj-1',
        kind: kind,
        title: 'Sesion.tunner',
        extension: 'tunner',
      );
    case StudioDragPayloadKind.multiItemBatch:
      return StudioDragPayload.batch(
        id: 'batch-1',
        items: <StudioDragPayload>[
          _samplePayloadForKind(StudioDragPayloadKind.audioFile),
          _samplePayloadForKind(StudioDragPayloadKind.mediaClip),
        ],
      );
  }
}

void main() {
  group('StudioDropCompatibilityRegistry', () {
    const registry = StudioDropCompatibilityRegistry();

    test(
      'evaluates complete matrix StudioDragPayloadKind x StudioDropTargetZone cleanly',
      () {
        final singleKinds = StudioDragPayloadKind.values
            .where((k) => k != StudioDragPayloadKind.multiItemBatch)
            .toList();

        for (final zone in StudioDropTargetZone.values) {
          final target = StudioDropTargetDescriptor(
            targetId: 'target-${zone.name}',
            zone: zone,
            label: 'Zona ${zone.name}',
          );
          final supported = registry.supportedKindsForZone(zone);
          expect(
            supported,
            isNotEmpty,
            reason: 'Zone $zone must accept >= 1 kind',
          );

          for (final kind in singleKinds) {
            final payload = _samplePayloadForKind(kind);
            final resolution = registry.resolve(payload, target);

            if (supported.contains(kind)) {
              expect(
                resolution.compatibility,
                StudioDropCompatibility.compatible,
                reason: 'Expected $kind to be compatible with $zone',
              );
              expect(resolution.primaryAction, isNotNull);
              expect(resolution.incompatibilityReason, isNull);
            } else {
              expect(
                resolution.compatibility,
                StudioDropCompatibility.incompatible,
                reason: 'Expected $kind to be incompatible with $zone',
              );
              expect(resolution.primaryAction, isNull);
              expect(resolution.incompatibilityReason, isNotNull);
              expect(resolution.incompatibilityReason!.trim(), isNotEmpty);
            }
          }
        }
      },
    );

    test(
      'distinguishes compatible vs compatibleWithTranscode for compressed audio',
      () {
        final deckA = StudioDropTargetDescriptor(
          targetId: 'dj-deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );

        for (final ext in const <String>['mp3', 'flac', 'ogg', 'm4a']) {
          final compressed = _samplePayloadForKind(
            StudioDragPayloadKind.audioFile,
            extension: ext,
          );
          final res = registry.resolve(compressed, deckA);
          expect(
            res.compatibility,
            StudioDropCompatibility.compatibleWithTranscode,
            reason: '.$ext should require transcode on Deck A',
          );
          expect(res.requiresTranscode, isTrue);
          expect(res.primaryAction!.requiresTranscode, isTrue);
        }

        final wav = _samplePayloadForKind(
          StudioDragPayloadKind.audioFile,
          extension: 'wav',
        );
        final wavRes = registry.resolve(wav, deckA);
        expect(wavRes.compatibility, StudioDropCompatibility.compatible);
        expect(wavRes.requiresTranscode, isFalse);

        // Folder moves do not transcode compressed audio.
        final folder = StudioDropTargetDescriptor(
          targetId: 'folder-1',
          zone: StudioDropTargetZone.navigationTreeFolder,
          label: 'Carpeta Samples',
        );
        final mp3 = _samplePayloadForKind(
          StudioDragPayloadKind.audioFile,
          extension: 'mp3',
        );
        expect(
          registry.resolve(mp3, folder).compatibility,
          StudioDropCompatibility.compatible,
        );
      },
    );

    test('promotes secondary actions with Alt and Shift modifiers', () {
      final editor = StudioDropTargetDescriptor(
        targetId: 'score-editor',
        zone: StudioDropTargetZone.scoreEditor,
        label: 'Editor de Partituras',
      );
      final score = _samplePayloadForKind(StudioDragPayloadKind.scoreFile);

      final defaultRes = registry.resolve(score, editor);
      expect(defaultRes.primaryAction!.actionId, 'load_score_editor');

      final shiftRes = registry.resolve(
        score,
        editor,
        modifier: StudioDropModifier.shiftAppend,
      );
      expect(shiftRes.primaryAction!.actionId, 'append_score_editor');
      expect(
        shiftRes.secondaryActions.map((a) => a.actionId),
        contains('load_score_editor'),
      );

      final altRes = registry.resolve(
        score,
        editor,
        modifier: StudioDropModifier.altSecondary,
      );
      expect(altRes.primaryAction!.actionId, 'import_score_voice');
    });

    test(
      'handles multiItemBatch for supported, transcode-mixed, and rejected targets',
      () {
        final timelineNoBatch = StudioDropTargetDescriptor(
          targetId: 'tl-single',
          zone: StudioDropTargetZone.mediaVaultTimeline,
          label: 'Timeline',
          supportsBatch: false,
        );
        final timelineBatch = timelineNoBatch.copyWith(
          targetId: 'tl-batch',
          supportsBatch: true,
        );

        final wav = _samplePayloadForKind(
          StudioDragPayloadKind.audioFile,
          extension: 'wav',
        );
        final mp3 = _samplePayloadForKind(
          StudioDragPayloadKind.audioFile,
          extension: 'mp3',
        );
        final rackTool = _samplePayloadForKind(StudioDragPayloadKind.rackTool);

        final wavBatch = StudioDragPayload.batch(
          id: 'b-wav',
          items: <StudioDragPayload>[
            wav,
            wav.copyWith(id: 'wav-2'),
          ],
        );
        final mixedTranscodeBatch = StudioDragPayload.batch(
          id: 'b-mix',
          items: <StudioDragPayload>[wav, mp3],
        );
        final invalidBatch = StudioDragPayload.batch(
          id: 'b-bad',
          items: <StudioDragPayload>[wav, rackTool],
        );

        final noBatchRes = registry.resolve(wavBatch, timelineNoBatch);
        expect(noBatchRes.compatibility, StudioDropCompatibility.incompatible);
        expect(noBatchRes.incompatibilityReason, contains('lotes'));

        final okBatchRes = registry.resolve(wavBatch, timelineBatch);
        expect(okBatchRes.compatibility, StudioDropCompatibility.compatible);
        expect(
          okBatchRes.primaryAction!.actionId,
          'batch_insert_timeline_clip',
        );
        expect(okBatchRes.primaryAction!.label, contains('2 elementos'));

        final transcodeBatchRes = registry.resolve(
          mixedTranscodeBatch,
          timelineBatch,
        );
        expect(
          transcodeBatchRes.compatibility,
          StudioDropCompatibility.compatibleWithTranscode,
        );
        expect(transcodeBatchRes.primaryAction!.requiresTranscode, isTrue);

        final badBatchRes = registry.resolve(invalidBatch, timelineBatch);
        expect(badBatchRes.compatibility, StudioDropCompatibility.incompatible);
        expect(badBatchRes.incompatibilityReason, contains('Schroeder Reverb'));
      },
    );

    test('respects target.acceptedKinds restriction overrides', () {
      final restrictedDeck = StudioDropTargetDescriptor(
        targetId: 'deck-audio-only',
        zone: StudioDropTargetZone.djDeckA,
        label: 'Deck A (Solo Audio)',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
        },
      );
      final alexSong = _samplePayloadForKind(
        StudioDragPayloadKind.alexandriaSong,
      );
      final res = registry.resolve(alexSong, restrictedDeck);
      expect(res.compatibility, StudioDropCompatibility.incompatible);
      expect(res.incompatibilityReason, contains('obra de Alejandría'));
    });
  });

  group('StudioDragDropRouter', () {
    late StudioDragDropRouter router;

    setUp(() {
      router = StudioDragDropRouter();
    });

    test(
      'registers, evaluates, queries compatible targets, and unregisters cleanly',
      () {
        final deckA = StudioDropTargetDescriptor(
          targetId: 'dj-deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );
        final viewer = StudioDropTargetDescriptor(
          targetId: 'sheet-viewer',
          zone: StudioDropTargetZone.sheetMusicViewer,
          label: 'Visor Partituras',
        );

        router.registerTarget(
          deckA,
          (payload, action, modifier) async =>
              const StudioDropExecutionResult.ok('Loaded deck'),
        );
        router.registerTarget(
          viewer,
          (payload, action, modifier) async =>
              const StudioDropExecutionResult.ok('Opened score'),
        );

        expect(router.hasTarget('dj-deck-a'), isTrue);
        expect(router.descriptorFor('sheet-viewer'), equals(viewer));
        expect(router.registeredTargets, hasLength(2));

        final audio = _samplePayloadForKind(StudioDragPayloadKind.audioFile);
        final compatible = router.compatibleTargetsFor(audio);
        expect(
          compatible.map((r) => r.target.targetId),
          equals(<String>['dj-deck-a']),
        );

        expect(router.unregisterTarget('dj-deck-a'), isTrue);
        expect(router.unregisterTarget('dj-deck-a'), isFalse);
        expect(router.hasTarget('dj-deck-a'), isFalse);

        final missingEval = router.evaluate(audio, 'dj-deck-a');
        expect(missingEval.compatibility, StudioDropCompatibility.incompatible);
        expect(
          missingEval.incompatibilityReason,
          contains('no está registrado'),
        );
      },
    );

    test(
      'dispatches primary, overrideAction, rejects invalid actions, and catches handler errors',
      () async {
        final capturedActions = <String>[];
        final deckB = StudioDropTargetDescriptor(
          targetId: 'dj-deck-b',
          zone: StudioDropTargetZone.djDeckB,
          label: 'Deck B',
        );
        router.registerTarget(deckB, (payload, action, modifier) async {
          capturedActions.add(action.actionId);
          return StudioDropExecutionResult.ok(
            'Ejecutado ${action.actionId}',
            undoLabel: 'Deshacer',
          );
        });

        final audio = _samplePayloadForKind(StudioDragPayloadKind.audioFile);
        final primaryResult = await router.dispatch(audio, 'dj-deck-b');
        expect(primaryResult.success, isTrue);
        expect(primaryResult.canUndo, isTrue);
        expect(capturedActions, equals(<String>['load_dj_deck_b']));

        final resolution = router.evaluate(audio, 'dj-deck-b');
        final secondary = resolution.secondaryActions.first;
        final overrideResult = await router.dispatch(
          audio,
          'dj-deck-b',
          overrideAction: secondary,
        );
        expect(overrideResult.success, isTrue);
        expect(capturedActions.last, secondary.actionId);

        final bogusAction = StudioDropAction(
          actionId: 'non_existent_action',
          label: 'Bogus',
          description: 'Invalid',
        );
        final bogusResult = await router.dispatch(
          audio,
          'dj-deck-b',
          overrideAction: bogusAction,
        );
        expect(bogusResult.success, isFalse);

        final incompatibleResult = await router.dispatch(
          _samplePayloadForKind(StudioDragPayloadKind.djBlueprint),
          'dj-deck-b',
        );
        expect(incompatibleResult.success, isFalse);

        router.registerTarget(
          StudioDropTargetDescriptor(
            targetId: 'throwing-target',
            zone: StudioDropTargetZone.djDeckA,
            label: 'Deck Fallido',
          ),
          (payload, action, modifier) async {
            throw StateError('Disk I/O failed');
          },
        );
        final errorResult = await router.dispatch(audio, 'throwing-target');
        expect(errorResult.success, isFalse);
        expect(errorResult.message, contains('Disk I/O failed'));

        router.clear();
        expect(router.registeredTargets, isEmpty);
      },
    );
  });
}
