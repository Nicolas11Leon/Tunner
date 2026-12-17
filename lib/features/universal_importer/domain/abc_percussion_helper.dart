import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'canonical_pitch_notation_codec.dart';

/// Utilidades puras de dominio para directivas y mapeo de percusion GM en notacion ABC.
abstract final class AbcPercussionHelper {
  static final RegExp _midiChannelDirectiveRegex = RegExp(
    r'^%%\s*MIDI\s+channel\s+(\d+)\b',
    caseSensitive: false,
  );
  static final RegExp _percussionClefRegex = RegExp(
    r'(?:^|\s)clef=perc(?:ussion)?\b',
    caseSensitive: false,
  );

  /// Mapeo canonico de posicion en pentagrama ABC `(step, octave, alter)` a nota GM (canal 10).
  static const Map<(String step, int octave, int alter), int>
  _abcStaffToGmPitch = {
    ('E', 4, 0): 35, // Acoustic Bass Drum
    ('F', 4, 0): 36, // Bass Drum 1
    ('D', 4, 0): 44, // Pedal Hi Hat
    ('G', 4, 0): 41, // Low Floor Tom
    ('A', 4, 0): 43, // High Floor Tom
    ('B', 4, 0): 45, // Low Tom
    ('C', 5, 0): 38, // Acoustic Snare
    ('D', 5, 0): 47, // Low-Mid Tom
    ('E', 5, 0): 48, // Hi-Mid Tom
    ('F', 5, 0): 50, // High Tom
    ('F', 5, 1): 51, // Ride Cymbal 1
    ('G', 5, 1): 42, // Closed Hi Hat
    ('G', 5, 0): 42, // Closed Hi Hat (sin alteracion explicita)
    ('A', 5, 1): 46, // Open Hi Hat
    ('A', 5, 0): 49, // Crash Cymbal 1
    ('B', 5, 1): 57, // Crash Cymbal 2
  };

  /// Mapeo inverso de nota MIDI GM de percusion a representacion textual ABC.
  static const Map<int, String> _gmPitchToAbcToken = {
    35: 'E',
    36: 'F',
    37: 'c',
    38: 'c',
    39: 'c',
    40: 'c',
    41: 'G',
    42: '^g',
    43: 'A',
    44: 'D',
    45: 'B',
    46: '^a',
    47: 'd',
    48: 'e',
    49: 'a',
    50: 'f',
    51: '^f',
    57: '^b',
  };

  /// Extrae el numero de canal MIDI de una directiva `%%MIDI channel <n>`, o `null`.
  static int? parseMidiChannelDirective(String line) {
    final match = _midiChannelDirectiveRegex.firstMatch(line.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Indica si una cadena de atributos ABC (`K:` o `V:`) declara `clef=perc`.
  static bool hasPercussionClef(String rawAttributes) =>
      _percussionClefRegex.hasMatch(rawAttributes);

  /// Resuelve el pitch MIDI GM para una nota de percusion leida desde ABC.
  static int resolveGmPitchFromAbc({
    required String step,
    required int octave,
    required int alter,
    required String fallbackSolfege,
  }) {
    final mapped = _abcStaffToGmPitch[(step.toUpperCase(), octave, alter)];
    if (mapped != null) return mapped;
    return (CanonicalPitchNotationCodec.noteNameToMidi(fallbackSolfege) ?? 38)
        .clamp(0, 127);
  }

  /// Formatea una nota de percusion a su token de altura ABC (`F`, `c`, `^g`, etc.).
  static String formatPercussionPitch(int? midiPitch, String noteName) {
    if (midiPitch != null) {
      final token = _gmPitchToAbcToken[midiPitch];
      if (token != null) return token;
    }
    return 'c';
  }

  /// Infiere el conjunto de pentagramas (1-based) de percusion en un [SongPackage].
  static Set<int> inferPercussionStaves(SongPackage package) {
    final result = <int>{};
    for (int i = 0; i < package.tracks.length; i++) {
      final track = package.tracks[i];
      if (track.isPercussion || track.midiChannel == 10) {
        result.add(i + 1);
      }
    }
    int staffOffset = 0;
    for (final part in package.instrumentParts) {
      if (part.clef == InstrumentClef.percussion || part.midiChannel == 10) {
        result.add(staffOffset + 1);
      }
      staffOffset += part.score.staffCount > 0 ? part.score.staffCount : 1;
    }
    for (final measure in package.score.measures) {
      for (final note in measure.notes) {
        if (!note.isRest && note.isPercussion) {
          result.add(note.staff);
        }
      }
    }
    return result;
  }

  /// Infiere los pentagramas de percusion directamente desde un [HierarchicalScore].
  static Set<int> inferPercussionStavesFromScore(HierarchicalScore score) {
    final result = <int>{};
    for (final measure in score.measures) {
      for (final note in measure.notes) {
        if (!note.isRest && note.isPercussion) {
          result.add(note.staff);
        }
      }
    }
    return result;
  }

  /// Construye una [HierarchicalNote.percussion] con nombre GM y enlace de ligadura.
  static HierarchicalNote buildPercussionNote({
    required int startTick,
    required int durationTicks,
    required int midiPitch,
    required bool isTied,
    required Set<String> tiedNoteNames,
  }) {
    final percName = theory.GmPercussionMap.getName(midiPitch);
    final tieKey = 'perc_$midiPitch';
    final tieStop = tiedNoteNames.contains(tieKey);
    if (isTied) {
      tiedNoteNames.add(tieKey);
    } else {
      tiedNoteNames.remove(tieKey);
    }
    return HierarchicalNote.percussion(
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: percName,
      midiPitch: midiPitch,
      isTied: isTied,
      tieStop: tieStop,
    );
  }
}
