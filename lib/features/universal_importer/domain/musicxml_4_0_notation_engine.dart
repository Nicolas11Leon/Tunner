import '../../../core/domain/theory/theory.dart' as theory;

/// Configuracion de clave por pentagrama para serializacion MusicXML 4.0.
class XmlClefSpec {
  final String sign;
  final int? line;
  final bool isPercussion;

  const XmlClefSpec({required this.sign, this.line, this.isPercussion = false});

  factory XmlClefSpec.fromClefType(theory.ClefType clef) {
    return switch (clef) {
      theory.ClefType.treble => const XmlClefSpec(sign: 'G', line: 2),
      theory.ClefType.bass => const XmlClefSpec(sign: 'F', line: 4),
      theory.ClefType.alto => const XmlClefSpec(sign: 'C', line: 3),
      theory.ClefType.tenor => const XmlClefSpec(sign: 'C', line: 4),
      theory.ClefType.percussion => const XmlClefSpec(
        sign: 'percussion',
        line: 2,
        isPercussion: true,
      ),
      theory.ClefType.neutral => const XmlClefSpec(
        sign: 'percussion',
        isPercussion: true,
      ),
    };
  }
}

/// Evento de tempo para emision de `<direction>` conforme a XSD 4.0.
class XmlTempoDirection {
  final int tick;
  final double bpm;

  const XmlTempoDirection({required this.tick, required this.bpm});
}

/// Cifrado armonico serializable como `<harmony>` en MusicXML 4.0.
class XmlHarmony {
  final String rootStep;
  final int rootAlter;
  final String kindValue;
  final String? kindText;
  final String? bassStep;
  final int bassAlter;

  const XmlHarmony({
    required this.rootStep,
    this.rootAlter = 0,
    required this.kindValue,
    this.kindText,
    this.bassStep,
    this.bassAlter = 0,
  });

  factory XmlHarmony.fromChordSymbol(theory.ChordSymbol chord) {
    final (kindValue, kindText) = _mapChordKind(chord);
    final hasDistinctBass =
        chord.bass != null &&
        (chord.bass!.step != chord.root.step ||
            chord.bass!.alter != chord.root.alter);
    return XmlHarmony(
      rootStep: chord.root.stepLetter,
      rootAlter: chord.root.alter,
      kindValue: kindValue,
      kindText: kindText,
      bassStep: hasDistinctBass ? chord.bass!.stepLetter : null,
      bassAlter: hasDistinctBass ? chord.bass!.alter : 0,
    );
  }

  static (String, String?) _mapChordKind(theory.ChordSymbol chord) {
    final hasMaj7 = chord.extensions.contains(theory.Interval.majorSeventh);
    final hasMin7 = chord.extensions.contains(theory.Interval.minorSeventh);
    return switch (chord.quality) {
      theory.ChordQuality.major =>
        hasMaj7 ? ('major-seventh', 'maj7') : ('major', null),
      theory.ChordQuality.minor =>
        hasMin7 ? ('minor-seventh', 'm7') : ('minor', 'm'),
      theory.ChordQuality.dominant =>
        chord.rawSymbol.contains('13')
            ? ('dominant-13th', '13')
            : ('dominant', '7'),
      theory.ChordQuality.halfDiminished => ('half-diminished', 'm7b5'),
      theory.ChordQuality.fullyDiminished => ('diminished-seventh', 'dim7'),
      theory.ChordQuality.diminished => ('diminished', 'dim'),
      theory.ChordQuality.augmented => ('augmented', 'aug'),
      theory.ChordQuality.minorMajor => ('major-minor', 'm(maj7)'),
      theory.ChordQuality.suspended4 => ('suspended-fourth', 'sus4'),
      theory.ChordQuality.power => ('power', '5'),
    };
  }
}

/// Figura ritmica descompuesta para serializacion MusicXML 4.0.
class XmlRhythmicFigure {
  final int ticks;
  final String type;
  final int dots;
  final int? actualNotes;
  final int? normalNotes;

  const XmlRhythmicFigure({
    required this.ticks,
    required this.type,
    this.dots = 0,
    this.actualNotes,
    this.normalNotes,
  });

  bool get isTuplet => actualNotes != null && normalNotes != null;
}

/// Evento de nota o silencio resuelto metricamente dentro de un compas.
class XmlNoteEvent {
  final int startTick;
  final int durationTicks;
  final bool isRest;
  final bool isUnpitched;
  final bool isGrace;
  final String step;
  final int alter;
  final int octave;
  final int voice;
  final int staff;
  final String type;
  final int dots;
  final int? actualNotes;
  final int? normalNotes;
  bool tieStart;
  bool tieStop;
  bool tupletStart;
  bool tupletStop;
  String? accidental;
  final String? dynamicMarking;
  final List<String> articulations;
  final bool slurStart;
  final bool slurStop;
  final String? lyric;

  XmlNoteEvent({
    required this.startTick,
    required this.durationTicks,
    required this.isRest,
    this.isUnpitched = false,
    this.isGrace = false,
    required this.step,
    required this.alter,
    required this.octave,
    required this.voice,
    required this.staff,
    required this.type,
    this.dots = 0,
    this.actualNotes,
    this.normalNotes,
    this.tieStart = false,
    this.tieStop = false,
    this.tupletStart = false,
    this.tupletStop = false,
    this.accidental,
    this.dynamicMarking,
    this.articulations = const [],
    this.slurStart = false,
    this.slurStop = false,
    this.lyric,
  });

  bool get isPitched => !isRest && !isUnpitched;
}

/// Compas intermedio unificado para serializacion XSD 4.0.
class XmlMeasureSpec {
  final int measureNumber;
  final int beats;
  final int beatType;
  final List<int>? additiveGroups;
  final int keyFifths;
  final String? keyMode;
  final int totalTicks;
  final List<XmlTempoDirection> tempoDirections;
  final List<XmlHarmony> harmonies;
  final List<XmlNoteEvent> notes;

  const XmlMeasureSpec({
    required this.measureNumber,
    required this.beats,
    required this.beatType,
    this.additiveGroups,
    required this.keyFifths,
    this.keyMode,
    required this.totalTicks,
    this.tempoDirections = const [],
    this.harmonies = const [],
    required this.notes,
  });

  String get beatsText => (additiveGroups != null && additiveGroups!.length > 1)
      ? additiveGroups!.join('+')
      : '$beats';
}

/// Parte instrumental completa para serializacion `<score-part>` + `<part>`.
class XmlPartSpec {
  final String id;
  final String partName;
  final String instrumentId;
  final String instrumentName;
  final int? midiChannel;
  final int? midiBank;
  final int? midiProgram;
  final int divisions;
  final List<XmlClefSpec> clefs;
  final int? transposeDiatonic;
  final int? transposeChromatic;
  final List<XmlMeasureSpec> measures;
  final Map<int, XmlClefSpec> measureClefs;

  const XmlPartSpec({
    required this.id,
    required this.partName,
    required this.instrumentId,
    required this.instrumentName,
    this.midiChannel,
    this.midiBank,
    this.midiProgram,
    required this.divisions,
    required this.clefs,
    this.transposeDiatonic,
    this.transposeChromatic,
    required this.measures,
    this.measureClefs = const {},
  });
}

/// Utilidades de particion metrica, tuplas y maquina de estados de alteraciones
/// en Pure Dart para MusicXML 4.0.
class MusicXml40NotationEngine {
  const MusicXml40NotationEngine._();

  static const List<String> _sharpOrder = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
  static const List<String> _flatOrder = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];

  static const Set<String> validMusicXmlDynamics = {
    'p',
    'pp',
    'ppp',
    'pppp',
    'f',
    'ff',
    'fff',
    'ffff',
    'mp',
    'mf',
    'sf',
    'sfp',
    'sfpp',
    'fp',
    'rf',
    'rfz',
    'sfz',
    'sffz',
    'fz',
    'n',
    'pf',
    'sfzp',
  };

  static const Set<String> validMusicXmlArticulations = {
    'accent',
    'strong-accent',
    'staccato',
    'tenuto',
    'detached-legato',
    'staccatissimo',
    'marcato',
  };

  /// Retorna la alteracion implicita de armadura (`-1`, `0`, `+1`) para un
  /// grado diatonico [step] (`A`..`G`) dado [fifths] en `[-7..7]`.
  static int keyAlterForStep(String step, int fifths) {
    final clamped = fifths.clamp(-7, 7);
    if (clamped > 0) {
      for (int i = 0; i < clamped; i++) {
        if (_sharpOrder[i] == step) return 1;
      }
    } else if (clamped < 0) {
      for (int i = 0; i < -clamped; i++) {
        if (_flatOrder[i] == step) return -1;
      }
    }
    return 0;
  }

  /// Convierte un entero `alter` en `[-2..2]` al token XSD `<accidental>`.
  static String alterToAccidentalName(int alter) {
    if (alter >= 2) return 'double-sharp';
    if (alter == 1) return 'sharp';
    if (alter <= -2) return 'flat-flat';
    if (alter == -1) return 'flat';
    return 'natural';
  }

  /// Sanitiza un identificador arbitrario a un `xs:ID` valido (`[A-Za-z_][A-Za-z0-9_.-]*`)
  /// garantizando unicidad dentro de [usedIds].
  static String allocateXmlId(
    String rawId, {
    required int fallbackIndex,
    required Set<String> usedIds,
  }) {
    var candidate = rawId.trim().replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    if (candidate.isEmpty || !RegExp(r'^[A-Za-z_]').hasMatch(candidate)) {
      candidate = 'P${fallbackIndex + 1}_$candidate';
    }
    if (candidate.endsWith('_') && rawId.trim().isEmpty) {
      candidate = 'P${fallbackIndex + 1}';
    }
    var unique = candidate;
    int suffix = 2;
    while (!usedIds.add(unique)) {
      unique = '${candidate}_$suffix';
      suffix++;
    }
    return unique;
  }

  /// Descompone una duracion en [ticks] (respecto a [divisions] por negra) en una
  /// o varias figuras ritmicas canonicas que suman exactamente [ticks].
  static List<XmlRhythmicFigure> decomposeDuration({
    required int ticks,
    required int divisions,
  }) {
    if (ticks <= 0) {
      return [
        XmlRhythmicFigure(ticks: 1, type: divisions >= 960 ? '128th' : '16th'),
      ];
    }

    if (divisions == theory.ppq) {
      final exact = _exactPpq960Figure(ticks);
      if (exact != null) return [exact];

      final greedy = <XmlRhythmicFigure>[];
      int remaining = ticks;
      const standardTable = <(int ticks, String type, int dots)>[
        (5760, 'whole', 1),
        (3840, 'whole', 0),
        (2880, 'half', 1),
        (1920, 'half', 0),
        (1440, 'quarter', 1),
        (960, 'quarter', 0),
        (720, 'eighth', 1),
        (480, 'eighth', 0),
        (360, '16th', 1),
        (240, '16th', 0),
        (180, '32nd', 1),
        (120, '32nd', 0),
        (90, '64th', 1),
        (60, '64th', 0),
        (30, '128th', 0),
      ];
      for (final entry in standardTable) {
        while (remaining >= entry.$1) {
          greedy.add(
            XmlRhythmicFigure(ticks: entry.$1, type: entry.$2, dots: entry.$3),
          );
          remaining -= entry.$1;
        }
      }
      if (remaining > 0) {
        greedy.add(XmlRhythmicFigure(ticks: remaining, type: '128th'));
      }
      return greedy;
    }

    // Rejilla legacy 4 ticks por negra (u otras divisiones enteras)
    final whole = divisions * 4;
    final dottedWhole = (whole * 3) ~/ 2;
    final half = divisions * 2;
    final dottedHalf = (half * 3) ~/ 2;
    final quarter = divisions;
    final dottedQuarter = (quarter * 3) ~/ 2;
    final eighth = (divisions ~/ 2).clamp(1, divisions);
    final dottedEighth = (quarter * 3) ~/ 4;
    final sixteenth = (divisions ~/ 4).clamp(1, divisions);

    final table = <(int ticks, String type, int dots)>[
      (dottedWhole, 'whole', 1),
      (whole, 'whole', 0),
      (dottedHalf, 'half', 1),
      (half, 'half', 0),
      (dottedQuarter, 'quarter', 1),
      (quarter, 'quarter', 0),
      if (dottedEighth > eighth && (quarter * 3) % 4 == 0)
        (dottedEighth, 'eighth', 1),
      (eighth, 'eighth', 0),
      (sixteenth, '16th', 0),
    ];

    for (final entry in table) {
      if (entry.$1 == ticks) {
        return [
          XmlRhythmicFigure(ticks: entry.$1, type: entry.$2, dots: entry.$3),
        ];
      }
    }

    final result = <XmlRhythmicFigure>[];
    int remaining = ticks;
    for (final entry in table) {
      while (remaining >= entry.$1 && entry.$1 > 0) {
        result.add(
          XmlRhythmicFigure(ticks: entry.$1, type: entry.$2, dots: entry.$3),
        );
        remaining -= entry.$1;
      }
    }
    if (remaining > 0) {
      result.add(XmlRhythmicFigure(ticks: remaining, type: '16th'));
    }
    return result;
  }

  static XmlRhythmicFigure? _exactPpq960Figure(int ticks) {
    const exactMap = <int, (String type, int dots, int? act, int? norm)>{
      6720: ('whole', 2, null, null),
      5760: ('whole', 1, null, null),
      3840: ('whole', 0, null, null),
      3360: ('half', 2, null, null),
      2880: ('half', 1, null, null),
      1920: ('half', 0, null, null),
      1680: ('quarter', 2, null, null),
      1440: ('quarter', 1, null, null),
      1280: ('half', 0, 3, 2),
      960: ('quarter', 0, null, null),
      840: ('eighth', 2, null, null),
      768: ('quarter', 0, 5, 4),
      720: ('eighth', 1, null, null),
      640: ('quarter', 0, 3, 2),
      480: ('eighth', 0, null, null),
      420: ('16th', 2, null, null),
      384: ('eighth', 0, 5, 4),
      360: ('16th', 1, null, null),
      320: ('eighth', 0, 3, 2),
      240: ('16th', 0, null, null),
      210: ('32nd', 2, null, null),
      192: ('16th', 0, 5, 4),
      180: ('32nd', 1, null, null),
      160: ('16th', 0, 3, 2),
      120: ('32nd', 0, null, null),
      96: ('32nd', 0, 5, 4),
      90: ('64th', 1, null, null),
      80: ('32nd', 0, 3, 2),
      60: ('64th', 0, null, null),
      30: ('128th', 0, null, null),
    };
    final spec = exactMap[ticks];
    if (spec == null) return null;
    return XmlRhythmicFigure(
      ticks: ticks,
      type: spec.$1,
      dots: spec.$2,
      actualNotes: spec.$3,
      normalNotes: spec.$4,
    );
  }

  /// Calcula el estado de alteraciones en orden cronologico para todas las notas
  /// de un compas, reiniciando el estado por `(staff, step, octave)` segun [keyFifths].
  static void assignMeasureAccidentals({
    required List<XmlNoteEvent> measureNotes,
    required int keyFifths,
  }) {
    final activeAlter = <(int staff, String step, int octave), int>{};
    final ordered = List<XmlNoteEvent>.from(measureNotes)
      ..sort((a, b) {
        final tickCmp = a.startTick.compareTo(b.startTick);
        if (tickCmp != 0) return tickCmp;
        final staffCmp = a.staff.compareTo(b.staff);
        if (staffCmp != 0) return staffCmp;
        return a.voice.compareTo(b.voice);
      });

    for (final note in ordered) {
      if (!note.isPitched) {
        note.accidental = null;
        continue;
      }
      // Una nota receptora de ligadura no re-emite alteracion explicita.
      if (note.tieStop) {
        note.accidental = null;
        continue;
      }
      final key = (note.staff, note.step, note.octave);
      final currentAlter =
          activeAlter[key] ?? keyAlterForStep(note.step, keyFifths);
      if (note.alter != currentAlter) {
        note.accidental = alterToAccidentalName(note.alter);
        activeAlter[key] = note.alter;
      } else {
        note.accidental = null;
      }
    }
  }

  /// Marca `<tuplet type="start"/>` y `<tuplet type="stop"/>` sobre grupos
  /// contiguos de notas con la misma razon `(actualNotes, normalNotes)` en cada flujo.
  static void assignTupletBrackets(List<XmlNoteEvent> streamNotes) {
    int i = 0;
    while (i < streamNotes.length) {
      final first = streamNotes[i];
      if (first.actualNotes == null ||
          first.normalNotes == null ||
          first.isGrace) {
        i++;
        continue;
      }
      final act = first.actualNotes!;
      final norm = first.normalNotes!;
      if (i + act <= streamNotes.length) {
        bool matchesGroup = true;
        for (int k = 1; k < act; k++) {
          final next = streamNotes[i + k];
          if (next.actualNotes != act || next.normalNotes != norm) {
            matchesGroup = false;
            break;
          }
        }
        if (matchesGroup) {
          streamNotes[i].tupletStart = true;
          streamNotes[i + act - 1].tupletStop = true;
          i += act;
          continue;
        }
      }
      i++;
    }
  }
}
