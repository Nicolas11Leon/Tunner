import 'dart:io';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../features/score_editor/domain/score_editor_domain.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../../features/universal_importer/domain/canonical_abc_exporter.dart';
import '../../../features/universal_importer/domain/canonical_midi_exporter.dart';
import '../../../features/universal_importer/domain/canonical_musicxml_exporter.dart';
import '../../../features/universal_importer/domain/canonical_pdf_exporter.dart';
import '../../facade/tunner_headless_facade.dart';

class NotationEditorMcpContext {
  /// Maximum number of measures permitted in MCP score generation/composition (`MCP-04`).
  static const int maxScoreMeasuresCap = 512;

  /// Default page size when reading `tunner://score/active` (`MCP-04`).
  static const int defaultActiveScorePageLimit = 64;

  /// Maximum page size when reading `tunner://score/active` (`MCP-04`).
  static const int maxActiveScorePageLimit = 256;

  final TunnerHeadlessFacade facade;
  final ScoreEditorOperations operations;
  final CanonicalMusicXmlExporter musicXmlExporter;
  final CanonicalMidiExporter midiExporter;
  final CanonicalAbcExporter abcExporter;
  final CanonicalPdfExporter pdfExporter;

  NotationEditorMcpContext({
    required this.facade,
    this.operations = const ScoreEditorOperations(),
    @Deprecated(
      'Undo/redo history is now managed centrally by facade.scoreSession.',
    )
    // ignore: avoid_unused_constructor_parameters
    ScoreUndoRedoHistory? history,
    this.musicXmlExporter = const CanonicalMusicXmlExporter(),
    this.midiExporter = const CanonicalMidiExporter(),
    this.abcExporter = const CanonicalAbcExporter(),
    this.pdfExporter = const CanonicalPdfExporter(),
  });

  SongPackage? currentSongPackage() {
    return facade.scoreSession.activeSongPackage;
  }

  Future<String> writeWorkspaceBytes(String rawPath, List<int> bytes) async {
    final resolved = facade.pathGuard.resolvePath(rawPath);
    final file = File(resolved);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return resolved;
  }

  static List<HierarchicalNote> buildInitialStaffRests({
    required int staffCount,
    required int durationTicks,
  }) {
    final safeStaffCount = staffCount < 1 ? 1 : staffCount;
    return List<HierarchicalNote>.generate(
      safeStaffCount,
      (idx) => HierarchicalNote.rest(
        startTick: 0,
        durationTicks: durationTicks,
        voice: 1,
        staff: idx + 1,
      ),
      growable: false,
    );
  }

  static TimeSignature? parseTimeSignature(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return TimeSignature.commonTime44;
    }
    final parts = raw.trim().split('/');
    if (parts.length != 2) return null;
    final numVal = int.tryParse(parts[0].trim());
    final denVal = int.tryParse(parts[1].trim());
    if (numVal == null || denVal == null) return null;
    if (numVal < 1 || numVal > 32) return null;
    if (denVal != 1 &&
        denVal != 2 &&
        denVal != 4 &&
        denVal != 8 &&
        denVal != 16) {
      return null;
    }
    return TimeSignature(numVal, denVal);
  }

  static int countOccupiedTicks(MeasureEntity measure) {
    final targetTicks = measure.expectedTotalTicks;
    final occupied = <int>{};
    for (final note in measure.notes) {
      for (int t = note.startTick; t < note.endTick; t++) {
        if (t >= 0 && t < targetTicks) {
          occupied.add(t);
        }
      }
    }
    return occupied.length;
  }

  static Map<String, dynamic> describeMeasureValidationError(
    MeasureEntity measure,
  ) {
    final expected = measure.expectedTotalTicks;
    final occupied = countOccupiedTicks(measure);
    bool hasOverflow = false;
    for (final n in measure.notes) {
      if (n.startTick < 0 || n.endTick > expected) {
        hasOverflow = true;
        break;
      }
    }
    final reason = hasOverflow
        ? 'One or more notes overflow the measure bounds [0, $expected).'
        : 'Occupied ticks ($occupied) do not match expected measure ticks ($expected).';
    return {
      'index': measure.index,
      'expectedTicks': expected,
      'occupiedTicks': occupied,
      'reason': reason,
    };
  }
}

const Set<String> supportedArticulations = <String>{
  'staccato',
  'tenuto',
  'accent',
  'marcato',
  'staccatissimo',
  'fermata',
  'legato',
};

NoteDurationBase? parseNoteDurationBase(String raw) {
  for (final value in NoteDurationBase.values) {
    if (value.musicXmlType == raw || value.name == raw) {
      return value;
    }
  }
  return null;
}

TupletRatio? parseTupletRatio(dynamic raw) {
  if (raw is Map<String, dynamic>) {
    final actual = (raw['actualNotes'] as num?)?.toInt();
    final normal = (raw['normalNotes'] as num?)?.toInt();
    if (actual == null || normal == null || actual <= 0 || normal <= 0) {
      return null;
    }
    return TupletRatio(actual, normal);
  }
  return null;
}

int? resolveDynamicVelocity(String dynamicMarking) {
  const map = <String, int>{
    'ppp': 16,
    'pp': 33,
    'p': 49,
    'mp': 64,
    'mf': 80,
    'f': 96,
    'ff': 112,
    'fff': 127,
    'sfz': 118,
    'fp': 96,
  };
  return map[dynamicMarking];
}
