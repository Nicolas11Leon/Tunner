import 'notation_corpus_models.dart';
import 'notation_corpus_part_1.dart';
import 'notation_corpus_part_2.dart';
import 'notation_corpus_part_3.dart';
import 'notation_corpus_part_4.dart';
import 'notation_corpus_part_5.dart';

export 'notation_corpus_models.dart';

class NotationCorpusCatalog {
  const NotationCorpusCatalog._();

  static final List<CorpusPiece> pieces = [
    // P01-P04: Escalas con sostenidos (G, D, A, E)
    NotationCorpusPart1.buildScalePiece(
      id: 'P01',
      title: 'Escala Sol Mayor',
      category: 'Escalas con sostenidos',
      fifths: 1,
      abcKey: 'G',
      midiPitches: [67, 69, 71, 72, 74, 76, 78, 79],
      spelledNames: ['Sol4', 'La4', 'Si4', 'Do5', 'Re5', 'Mi5', 'Fa#5', 'Sol5'],
      xmlSteps: [
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', 0, 5, null),
        ('F', 1, 5, 'sharp'),
        ('G', 0, 5, null),
      ],
      abcBars: ['G A B c', 'd e f g'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P02',
      title: 'Escala Re Mayor',
      category: 'Escalas con sostenidos',
      fifths: 2,
      abcKey: 'D',
      midiPitches: [62, 64, 66, 67, 69, 71, 73, 74],
      spelledNames: ['Re4', 'Mi4', 'Fa#4', 'Sol4', 'La4', 'Si4', 'Do#5', 'Re5'],
      xmlSteps: [
        ('D', 0, 4, null),
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 1, 5, 'sharp'),
        ('D', 0, 5, null),
      ],
      abcBars: ['D E F G', 'A B c d'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P03',
      title: 'Escala La Mayor',
      category: 'Escalas con sostenidos',
      fifths: 3,
      abcKey: 'A',
      midiPitches: [57, 59, 61, 62, 64, 66, 68, 69],
      spelledNames: [
        'La3',
        'Si3',
        'Do#4',
        'Re4',
        'Mi4',
        'Fa#4',
        'Sol#4',
        'La4',
      ],
      xmlSteps: [
        ('A', 0, 3, null),
        ('B', 0, 3, null),
        ('C', 1, 4, 'sharp'),
        ('D', 0, 4, null),
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 1, 4, 'sharp'),
        ('A', 0, 4, null),
      ],
      abcBars: ['A, B, C D', 'E F G A'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P04',
      title: 'Escala Mi Mayor',
      category: 'Escalas con sostenidos',
      fifths: 4,
      abcKey: 'E',
      midiPitches: [64, 66, 68, 69, 71, 73, 75, 76],
      spelledNames: [
        'Mi4',
        'Fa#4',
        'Sol#4',
        'La4',
        'Si4',
        'Do#5',
        'Re#5',
        'Mi5',
      ],
      xmlSteps: [
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 1, 4, 'sharp'),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 1, 5, 'sharp'),
        ('D', 1, 5, 'sharp'),
        ('E', 0, 5, null),
      ],
      abcBars: ['E F G A', 'B c d e'],
    ),

    // P05-P08: Escalas con bemoles (F, Bb, Eb, Ab)
    NotationCorpusPart1.buildScalePiece(
      id: 'P05',
      title: 'Escala Fa Mayor',
      category: 'Escalas con bemoles',
      fifths: -1,
      abcKey: 'F',
      midiPitches: [65, 67, 69, 70, 72, 74, 76, 77],
      spelledNames: ['Fa4', 'Sol4', 'La4', 'Sib4', 'Do5', 'Re5', 'Mi5', 'Fa5'],
      xmlSteps: [
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', -1, 4, 'flat'),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', 0, 5, null),
        ('F', 0, 5, null),
      ],
      abcBars: ['F G A B', 'c d e f'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P06',
      title: 'Escala Sib Mayor',
      category: 'Escalas con bemoles',
      fifths: -2,
      abcKey: 'Bb',
      midiPitches: [58, 60, 62, 63, 65, 67, 69, 70],
      spelledNames: [
        'Sib3',
        'Do4',
        'Re4',
        'Mib4',
        'Fa4',
        'Sol4',
        'La4',
        'Sib4',
      ],
      xmlSteps: [
        ('B', -1, 3, 'flat'),
        ('C', 0, 4, null),
        ('D', 0, 4, null),
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', -1, 4, 'flat'),
      ],
      abcBars: ['B, C D E', 'F G A B'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P07',
      title: 'Escala Mib Mayor',
      category: 'Escalas con bemoles',
      fifths: -3,
      abcKey: 'Eb',
      midiPitches: [63, 65, 67, 68, 70, 72, 74, 75],
      spelledNames: [
        'Mib4',
        'Fa4',
        'Sol4',
        'Lab4',
        'Sib4',
        'Do5',
        'Re5',
        'Mib5',
      ],
      xmlSteps: [
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', -1, 4, 'flat'),
        ('B', -1, 4, 'flat'),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', -1, 5, 'flat'),
      ],
      abcBars: ['E F G A', 'B c d e'],
    ),
    NotationCorpusPart1.buildScalePiece(
      id: 'P08',
      title: 'Escala Lab Mayor',
      category: 'Escalas con bemoles',
      fifths: -4,
      abcKey: 'Ab',
      midiPitches: [56, 58, 60, 61, 63, 65, 67, 68],
      spelledNames: [
        'Lab3',
        'Sib3',
        'Do4',
        'Reb4',
        'Mib4',
        'Fa4',
        'Sol4',
        'Lab4',
      ],
      xmlSteps: [
        ('A', -1, 3, 'flat'),
        ('B', -1, 3, 'flat'),
        ('C', 0, 4, null),
        ('D', -1, 4, 'flat'),
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', -1, 4, 'flat'),
      ],
      abcBars: ['A, B, C D', 'E F G A'],
    ),

    // P09-P10: Dobles alteraciones y becuadros
    NotationCorpusPart1.buildP09DoubleAccidentals(),
    NotationCorpusPart1.buildP10NaturalsAndMeasureAccidentals(),

    // P11-P13: Ligaduras intra/inter-compas
    NotationCorpusPart1.buildP11IntraMeasureTie(),
    NotationCorpusPart1.buildP12InterMeasureTie(),
    NotationCorpusPart1.buildP13ChainedTie(),

    // P14-P17: Compases compuestos e irregulares (6/8, 9/8, 5/4, 7/8)
    NotationCorpusPart2.buildP14Compound68(),
    NotationCorpusPart2.buildP15Compound98(),
    NotationCorpusPart2.buildP16Irregular54(),
    NotationCorpusPart2.buildP17Irregular78(),

    // P18-P20: Tresillos y cincillos
    NotationCorpusPart2.buildP18EighthTriplets(),
    NotationCorpusPart3.buildP19QuarterTriplets(),
    NotationCorpusPart3.buildP20SixteenthQuintuplets(),

    // P21-P23: Dos voces y acordes
    NotationCorpusPart3.buildP21TwoVoicesSingleStaff(),
    NotationCorpusPart3.buildP22ChordsTriadsAndSevenths(),
    NotationCorpusPart4.buildP23GrandStaffTwoStaves(),

    // P24-P26: Instrumentos transpositores (Bb, Eb, F)
    NotationCorpusPart4.buildP24TransposingBbClarinet(),
    NotationCorpusPart4.buildP25TransposingEbAltoSax(),
    NotationCorpusPart4.buildP26TransposingFHorn(),

    // P27-P28: Cambios de tempo y dinamicas
    NotationCorpusPart4.buildP27TempoChanges(),
    NotationCorpusPart5.buildP28DynamicsAndHairpin(),

    // P29-P30: Percusion Canal 10 y silencios con puntillo
    NotationCorpusPart5.buildP29PercussionChannel10(),
    NotationCorpusPart5.buildP30DottedRests(),
  ];
}
