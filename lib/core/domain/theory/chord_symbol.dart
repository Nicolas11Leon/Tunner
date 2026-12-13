import 'interval.dart';
import 'spelled_pitch.dart';

/// Representacion de la calidad o tipo de acorde.
enum ChordQuality {
  major,
  minor,
  diminished,
  augmented,
  dominant,
  halfDiminished,
  fullyDiminished,
  minorMajor,
  suspended4,
  power,
}

/// Entidad inmutable que representa un cifrado de acorde con raiz, calidad,
/// extensiones, alteraciones y bajo opcional.
class ChordSymbol {
  final SpelledPitch root;
  final ChordQuality quality;
  final List<Interval> extensions;
  final List<SpelledPitch> spelledNotes;
  final SpelledPitch? bass;
  final String rawSymbol;

  ChordSymbol({
    required this.root,
    required this.quality,
    required List<Interval> extensions,
    required List<SpelledPitch> spelledNotes,
    this.bass,
    required this.rawSymbol,
  }) : extensions = List.unmodifiable(extensions),
       spelledNotes = List.unmodifiable(spelledNotes);

  /// Parsea una cadena de cifrado de acorde (ej. "Cmaj7/E", "F#m7b5", "Bb13#11", etc.).
  factory ChordSymbol.parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw FormatException('Empty chord symbol string.', input);
    }

    final rootMatch = RegExp(r'^([A-G][b#]?)').firstMatch(trimmed);
    if (rootMatch == null) {
      throw FormatException(
        'Missing valid root note in chord "$input".',
        input,
      );
    }
    final rootStr = rootMatch.group(1)!;
    final SpelledPitch root;
    try {
      root = SpelledPitch.parse(rootStr);
    } catch (_) {
      throw FormatException(
        'Invalid root note "$rootStr" in chord "$input".',
        input,
      );
    }
    String remainder = trimmed.substring(rootStr.length).trim();

    SpelledPitch? bass;
    final slashIndex = remainder.indexOf('/');
    if (slashIndex != -1) {
      final bassStr = remainder.substring(slashIndex + 1).trim();
      remainder = remainder.substring(0, slashIndex).trim();
      try {
        bass = SpelledPitch.parse(bassStr);
      } catch (_) {
        throw FormatException('Invalid bass note in chord "$input".', input);
      }
    }

    ChordQuality quality = ChordQuality.major;
    List<Interval> extensions = [];

    final norm = remainder.toLowerCase();
    if (norm.startsWith('maj7') || norm.startsWith('M7')) {
      quality = ChordQuality.major;
      extensions.add(Interval.majorSeventh);
    } else if (norm.startsWith('m7b5') || norm.startsWith('ø7')) {
      quality = ChordQuality.halfDiminished;
      extensions.add(Interval.minorThird);
      extensions.add(Interval.diminishedFifth);
      extensions.add(Interval.minorSeventh);
    } else if (norm.startsWith('m7') || norm.startsWith('-7')) {
      quality = ChordQuality.minor;
      extensions.add(Interval.minorThird);
      extensions.add(Interval.minorSeventh);
    } else if (norm.startsWith('mmaj7') || norm.startsWith('m(maj7)')) {
      quality = ChordQuality.minorMajor;
      extensions.add(Interval.minorThird);
      extensions.add(Interval.majorSeventh);
    } else if (norm.startsWith('dim7') || norm.startsWith('°7')) {
      quality = ChordQuality.fullyDiminished;
      extensions.add(Interval.minorThird);
      extensions.add(Interval.diminishedFifth);
      extensions.add(Interval.minorSeventh); // diminished seventh
    } else if (norm.startsWith('7sus4') || norm.startsWith('sus4')) {
      quality = ChordQuality.suspended4;
      extensions.add(Interval.perfectFourth);
      if (norm.startsWith('7')) {
        extensions.add(Interval.minorSeventh);
      }
    } else if (norm.startsWith('13') || norm.startsWith('7')) {
      quality = ChordQuality.dominant;
      extensions.add(Interval.minorSeventh);
      if (norm.contains('13')) {
        extensions.add(Interval.majorSixth); // 13th
      }
      if (norm.contains('#11')) {
        extensions.add(Interval.augmentedFourth);
      }
    } else if (norm.startsWith('m') || norm.startsWith('-')) {
      quality = ChordQuality.minor;
      extensions.add(Interval.minorThird);
    } else if (norm.startsWith('add9')) {
      quality = ChordQuality.major;
      extensions.add(Interval.majorThird);
      extensions.add(Interval.majorSecond); // 9th
    } else if (norm.startsWith('5')) {
      quality = ChordQuality.power;
      extensions.add(Interval.perfectFifth);
    } else if (norm.isNotEmpty) {
      throw FormatException(
        'Unrecognized chord quality "$remainder" in "$input".',
        input,
      );
    }

    // Compute spelled notes
    List<SpelledPitch> notes = [root];
    for (var ext in extensions) {
      notes.add(root.transpose(ext));
    }

    return ChordSymbol(
      root: root,
      quality: quality,
      extensions: extensions,
      spelledNotes: notes,
      bass: bass ?? (notes.isNotEmpty ? notes.first : null),
      rawSymbol: trimmed,
    );
  }

  @override
  String toString() => rawSymbol;
}
