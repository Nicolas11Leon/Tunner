import 'dart:math' as math;

import 'package:tunner/core/music_domain/score_tree.dart';

import 'alexandria_library_catalog.dart';
import 'sequence_lossless_codec.dart';

class _SerializedChordEvent {
  final int startTick;
  final int durationTicks;
  final List<String> noteNames;

  const _SerializedChordEvent({
    required this.startTick,
    required this.durationTicks,
    required this.noteNames,
  });

  String toNotationToken() {
    if (noteNames.length == 1) {
      return '${noteNames.first}:$durationTicks';
    }
    return '[${noteNames.join(',')}]:$durationTicks';
  }
}

class _NotationLayerBuilder {
  int endTick = 0;
  final List<String> tokens = <String>[];
}

/// Pure Dart serializer converting [MeasureEntity] lists and
/// [AlexandriaSongPreset] documents into Tunner decomposer notation syntax
/// compatible with [MelodyNotationParser.parseMelodyText].
class ScoreNotationSerializer {
  const ScoreNotationSerializer._();

  /// Serializes [measures] into `|`-separated measure blocks with `[...]`
  /// simultaneous chords and `&`-separated polyphonic/multi-staff layers.
  static String serializeMeasures(List<MeasureEntity> measures) {
    if (measures.isEmpty) return '';

    final measureBlocks = <String>[];
    for (final measure in measures) {
      final block = _serializeMeasure(measure);
      if (block.isNotEmpty) {
        measureBlocks.add(block);
      }
    }
    return measureBlocks.join(' | ');
  }

  /// Materializes [preset] via [AlexandriaSongPreset.buildDocument] and
  /// serializes its primary pitched arrangement into decomposer notation.
  static ({String notation, TimeSignature timeSignature, int bpm})
  serializeAlexandriaPreset(AlexandriaSongPreset preset) {
    final document = preset.buildDocument();
    return serializeAlexandriaDocument(document);
  }

  /// Serializes an [AlexandriaSongDocument]'s primary pitched track (`piano`,
  /// falling back to `guitar`, then `bass`, then any non-percussion track).
  static ({String notation, TimeSignature timeSignature, int bpm})
  serializeAlexandriaDocument(AlexandriaSongDocument document) {
    const preferredTracks = <String>['piano', 'guitar', 'bass'];
    List<MeasureEntity> selectedMeasures = const <MeasureEntity>[];

    for (final trackKey in preferredTracks) {
      final candidate = document.tracks[trackKey];
      if (candidate != null && candidate.isNotEmpty) {
        selectedMeasures = candidate;
        break;
      }
    }

    if (selectedMeasures.isEmpty) {
      for (final entry in document.tracks.entries) {
        if (entry.key == 'drums' || entry.value.isEmpty) continue;
        final hasPitched = entry.value.any(
          (m) => m.notes.any((n) => !n.isRest && !n.isPercussion),
        );
        if (hasPitched) {
          selectedMeasures = entry.value;
          break;
        }
      }
    }

    final timeSignature = selectedMeasures.isNotEmpty
        ? selectedMeasures.first.timeSignature
        : TimeSignature.commonTime44;
    final bpm = document.bpm.round().clamp(40, 220);

    return (
      notation: serializeMeasures(selectedMeasures),
      timeSignature: timeSignature,
      bpm: bpm,
    );
  }

  static String _serializeMeasure(MeasureEntity measure) {
    final totalTicks = math.max(1, measure.timeSignature.totalTicks);
    final pitchedNotes = measure.notes
        .where(
          (n) =>
              !n.isRest &&
              !n.isPercussion &&
              n.noteName.trim().isNotEmpty &&
              n.noteName.trim() != '--' &&
              n.durationTicks > 0,
        )
        .toList(growable: false);

    if (pitchedNotes.isEmpty) {
      return '_:$totalTicks';
    }

    final notesByStaff = <int, List<HierarchicalNote>>{};
    for (final note in pitchedNotes) {
      notesByStaff
          .putIfAbsent(note.staff, () => <HierarchicalNote>[])
          .add(note);
    }

    final sortedStaves = notesByStaff.keys.toList()..sort();
    final allLayers = <_NotationLayerBuilder>[];

    for (final staff in sortedStaves) {
      final staffLayers = _buildSequentialLayersForStaff(
        notesByStaff[staff]!,
        totalTicks,
      );
      for (final layer in staffLayers) {
        if (layer.tokens.isNotEmpty) {
          allLayers.add(layer);
        }
      }
    }

    if (allLayers.isEmpty) {
      return '_:$totalTicks';
    }

    // Preserve trailing rest in single-layer measures so explicit end-of-bar
    // rests remain visible in the editor and identical on roundtrip.
    if (allLayers.length == 1) {
      final onlyLayer = allLayers.first;
      if (onlyLayer.endTick < totalTicks) {
        onlyLayer.tokens.add('_:${totalTicks - onlyLayer.endTick}');
      }
      return onlyLayer.tokens.join(' ');
    }

    return allLayers.map((layer) => layer.tokens.join(' ')).join(' & ');
  }

  static List<_NotationLayerBuilder> _buildSequentialLayersForStaff(
    List<HierarchicalNote> notes,
    int totalTicks,
  ) {
    final grouped = <(int, int), List<String>>{};
    for (final note in notes) {
      final start = note.startTick.clamp(0, totalTicks - 1);
      final dur = math.min(note.durationTicks, totalTicks - start);
      if (dur <= 0) continue;

      final name = note.noteName.trim();
      final bucket = grouped.putIfAbsent((start, dur), () => <String>[]);
      if (!bucket.contains(name)) {
        bucket.add(name);
      }
    }

    final events =
        <_SerializedChordEvent>[
          for (final entry in grouped.entries)
            _SerializedChordEvent(
              startTick: entry.key.$1,
              durationTicks: entry.key.$2,
              noteNames: entry.value,
            ),
        ]..sort((a, b) {
          final tickCmp = a.startTick.compareTo(b.startTick);
          if (tickCmp != 0) return tickCmp;
          return b.durationTicks.compareTo(a.durationTicks);
        });

    final layers = <_NotationLayerBuilder>[];
    for (final event in events) {
      _NotationLayerBuilder? targetLayer;
      for (final layer in layers) {
        if (layer.endTick <= event.startTick) {
          targetLayer = layer;
          break;
        }
      }
      if (targetLayer == null) {
        targetLayer = _NotationLayerBuilder();
        layers.add(targetLayer);
      }

      if (event.startTick > targetLayer.endTick) {
        targetLayer.tokens.add('_:${event.startTick - targetLayer.endTick}');
      }
      targetLayer.tokens.add(event.toNotationToken());
      targetLayer.endTick = event.startTick + event.durationTicks;
    }

    return layers;
  }
}
