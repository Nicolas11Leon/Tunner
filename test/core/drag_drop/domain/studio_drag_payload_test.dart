import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';

void main() {
  group('StudioDragPayload', () {
    test('supports all 10 canonical StudioDragPayloadKind values', () {
      expect(
        StudioDragPayloadKind.values,
        containsAll(<StudioDragPayloadKind>[
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.scoreFile,
          StudioDragPayloadKind.alexandriaSong,
          StudioDragPayloadKind.tuningPreset,
          StudioDragPayloadKind.rackTool,
          StudioDragPayloadKind.djBlueprint,
          StudioDragPayloadKind.dockPanel,
          StudioDragPayloadKind.mediaClip,
          StudioDragPayloadKind.projectBundle,
          StudioDragPayloadKind.multiItemBatch,
        ]),
      );
      expect(StudioDragPayloadKind.values, hasLength(10));
    });

    test(
      'normalizes fields, resolves extension, and copies bytes defensively',
      () {
        final rawBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
        final payload = StudioDragPayload(
          id: '  audio-1  ',
          kind: StudioDragPayloadKind.audioFile,
          title: '  Bassline Loop  ',
          subtitle: '  124 BPM  ',
          filePath: '/studio/loops/Bassline.MP3',
          bytes: rawBytes,
          bpm: 124.0,
          musicalKey: '  Am  ',
          referenceHz: 440.0,
          colorHex: 0xFF00E5FF,
          metadata: <String, Object?>{'source': 'vault'},
        );

        rawBytes[0] = 99;

        expect(payload.id, 'audio-1');
        expect(payload.title, 'Bassline Loop');
        expect(payload.subtitle, '124 BPM');
        expect(payload.musicalKey, 'Am');
        expect(payload.extension, isNull);
        expect(payload.resolvedExtension, 'mp3');
        expect(payload.bytes, Uint8List.fromList(<int>[1, 2, 3, 4]));
        expect(payload.hasBinaryContent, isTrue);
        expect(payload.hasFilePath, isTrue);
        expect(payload.isBatch, isFalse);
        expect(payload.itemCount, 1);
        expect(() => payload.metadata['newKey'] = 'x', throwsUnsupportedError);
      },
    );

    test('normalizes explicit extension with leading dots and uppercase', () {
      final payload = StudioDragPayload(
        id: 'score-1',
        kind: StudioDragPayloadKind.scoreFile,
        title: 'Partita No. 2',
        extension: ' ..MusicXML ',
      );

      expect(payload.extension, 'musicxml');
      expect(payload.resolvedExtension, 'musicxml');
    });

    test('value equality, hashCode, and copyWith including null clearing', () {
      final a = StudioDragPayload(
        id: 'p-1',
        kind: StudioDragPayloadKind.tuningPreset,
        title: 'Barroco 415',
        subtitle: 'Just Intonation',
        bpm: 96,
        referenceHz: 415.0,
        bytes: Uint8List.fromList(<int>[7, 8]),
        metadata: const <String, Object?>{'a': 1, 'b': 'two'},
      );
      final b = StudioDragPayload(
        id: 'p-1',
        kind: StudioDragPayloadKind.tuningPreset,
        title: 'Barroco 415',
        subtitle: 'Just Intonation',
        bpm: 96,
        referenceHz: 415.0,
        bytes: Uint8List.fromList(<int>[7, 8]),
        metadata: const <String, Object?>{'b': 'two', 'a': 1},
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));

      final modified = a.copyWith(
        title: 'Barroco 432',
        subtitle: null,
        bpm: null,
        referenceHz: 432.0,
      );
      expect(modified.title, 'Barroco 432');
      expect(modified.subtitle, isNull);
      expect(modified.bpm, isNull);
      expect(modified.referenceHz, 432.0);
      expect(modified, isNot(equals(a)));
    });

    test(
      'batch factory flattens nested batches and computes default title',
      () {
        final item1 = StudioDragPayload(
          id: 'i1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Kick.wav',
          extension: 'wav',
        );
        final item2 = StudioDragPayload(
          id: 'i2',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Snare.mp3',
          extension: 'mp3',
        );
        final item3 = StudioDragPayload(
          id: 'i3',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Hat.flac',
          extension: 'flac',
        );

        final innerBatch = StudioDragPayload.batch(
          id: 'b-inner',
          items: <StudioDragPayload>[item1, item2],
        );
        final outerBatch = StudioDragPayload.batch(
          id: 'b-outer',
          items: <StudioDragPayload>[innerBatch, item3],
        );

        expect(outerBatch.isBatch, isTrue);
        expect(outerBatch.itemCount, 3);
        expect(outerBatch.title, '3 elementos');
        expect(
          outerBatch.batchItems,
          equals(<StudioDragPayload>[item1, item2, item3]),
        );
        expect(outerBatch.toString(), contains('itemCount: 3'));
      },
    );

    test('defensive validation rejects empty or corrupt payloads', () {
      expect(
        () => StudioDragPayload(
          id: '   ',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Valid',
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload(
          id: 'valid',
          kind: StudioDragPayloadKind.audioFile,
          title: '   ',
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload(
          id: 'valid',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Valid',
          bpm: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload(
          id: 'valid',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Valid',
          bpm: double.nan,
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload(
          id: 'valid',
          kind: StudioDragPayloadKind.tuningPreset,
          title: 'Valid',
          referenceHz: -440,
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload(
          id: 'batch-empty',
          kind: StudioDragPayloadKind.multiItemBatch,
          title: 'Vacío',
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDragPayload.batch(
          id: 'batch-empty',
          items: const <StudioDragPayload>[],
        ),
        throwsArgumentError,
      );

      final leaf = StudioDragPayload(
        id: 'leaf',
        kind: StudioDragPayloadKind.scoreFile,
        title: 'Score',
      );
      expect(
        () => StudioDragPayload(
          id: 'non-batch-with-items',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Invalid',
          batchItems: <StudioDragPayload>[leaf],
        ),
        throwsArgumentError,
      );
    });
  });

  group('StudioDropTargetDescriptor & StudioDropAction', () {
    test('validates target descriptor and supports equality & copyWith', () {
      expect(StudioDropTargetZone.values, hasLength(28));

      final desc = StudioDropTargetDescriptor(
        targetId: 'dj-deck-a',
        zone: StudioDropTargetZone.djDeckA,
        label: 'Deck A',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
        },
        supportsBatch: true,
        tabIndex: 4,
        metadata: const <String, Object?>{'deck': 'A'},
      );
      final copy = desc.copyWith(tabIndex: null, supportsBatch: false);

      expect(copy.tabIndex, isNull);
      expect(copy.supportsBatch, isFalse);
      expect(copy.targetId, 'dj-deck-a');
      expect(desc, isNot(equals(copy)));
      expect(desc, equals(desc.copyWith()));
      expect(desc.hashCode, equals(desc.copyWith().hashCode));

      expect(
        () => StudioDropTargetDescriptor(
          targetId: ' ',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        ),
        throwsArgumentError,
      );
      expect(
        () => StudioDropTargetDescriptor(
          targetId: 'deck',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
          tabIndex: -1,
        ),
        throwsArgumentError,
      );
    });

    test(
      'validates StudioDropAction, StudioDropResolution, and StudioDropExecutionResult',
      () {
        final payload = StudioDragPayload(
          id: 'a1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Track.wav',
        );
        final target = StudioDropTargetDescriptor(
          targetId: 'deck-a',
          zone: StudioDropTargetZone.djDeckA,
          label: 'Deck A',
        );
        final action = StudioDropAction(
          actionId: 'load_dj_deck_a',
          label: 'Cargar en Deck A',
          description: 'Carga pista.',
        );

        final res = StudioDropResolution(
          compatibility: StudioDropCompatibility.compatible,
          target: target,
          payload: payload,
          primaryAction: action,
        );
        expect(res.isAccepted, isTrue);
        expect(res.requiresTranscode, isFalse);
        expect(res.allActions, equals(<StudioDropAction>[action]));

        expect(
          () => StudioDropResolution(
            compatibility: StudioDropCompatibility.incompatible,
            target: target,
            payload: payload,
          ),
          throwsArgumentError,
        );
        expect(
          () => StudioDropResolution(
            compatibility: StudioDropCompatibility.compatible,
            target: target,
            payload: payload,
          ),
          throwsArgumentError,
        );

        const ok = StudioDropExecutionResult.ok(
          'Cargado',
          undoLabel: 'Deshacer carga',
        );
        const fail = StudioDropExecutionResult.failure('Error');
        expect(ok.success, isTrue);
        expect(ok.canUndo, isTrue);
        expect(fail.success, isFalse);
        expect(fail.canUndo, isFalse);
        expect(ok, isNot(equals(fail)));
      },
    );
  });
}
