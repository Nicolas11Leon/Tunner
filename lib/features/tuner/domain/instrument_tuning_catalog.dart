import 'dart:math' as math;

/// Concert pitches in physical string order. Reentrant tunings retain that order.
class InstrumentTuning {
  final String name;
  final List<int> midiNotes;
  const InstrumentTuning(this.name, this.midiNotes);

  static const _names = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  static String noteName(int midi) => '${_names[midi % 12]}${midi ~/ 12 - 1}';

  static double frequency(int midi, double a4) =>
      a4 * math.pow(2, (midi - 69) / 12).toDouble();
}

/// Profiles use the instrument IDs from InstrumentProfileEntity.
class InstrumentTuningCatalog {
  const InstrumentTuningCatalog._();

  static const _guitar = [
    InstrumentTuning('Standard', [40, 45, 50, 55, 59, 64]),
    InstrumentTuning('Drop D', [38, 45, 50, 55, 59, 64]),
    InstrumentTuning('DADGAD', [38, 45, 50, 55, 57, 62]),
    InstrumentTuning('Open G', [38, 43, 50, 55, 59, 62]),
    InstrumentTuning('7 cuerdas · B standard', [35, 40, 45, 50, 55, 59, 64]),
    InstrumentTuning('8 cuerdas · F# standard', [
      30,
      35,
      40,
      45,
      50,
      55,
      59,
      64,
    ]),
  ];
  static const _bass = [
    InstrumentTuning('4 cuerdas · Standard', [28, 33, 38, 43]),
    InstrumentTuning('4 cuerdas · Drop D', [26, 33, 38, 43]),
    InstrumentTuning('5 cuerdas · Standard', [23, 28, 33, 38, 43]),
    InstrumentTuning('6 cuerdas · Standard', [23, 28, 33, 38, 43, 48]),
  ];
  static const _catalog = <String, List<InstrumentTuning>>{
    'guitar': _guitar,
    'electric_guitar': _guitar,
    'electric_bass': _bass,
    'double_bass': [
      InstrumentTuning('Orquesta · E A D G', [28, 33, 38, 43]),
      InstrumentTuning('Extensión C · C E A D G', [24, 28, 33, 38, 43]),
    ],
    'ukulele': [
      InstrumentTuning('C reentrante · G C E A', [67, 60, 64, 69]),
      InstrumentTuning('C grave · G C E A', [55, 60, 64, 69]),
      InstrumentTuning('D · A D F# B', [69, 62, 66, 71]),
    ],
    'violin': [
      InstrumentTuning('Orquesta · G D A E', [55, 62, 69, 76]),
    ],
    'viola': [
      InstrumentTuning('Orquesta · C G D A', [48, 55, 62, 69]),
    ],
    'cello': [
      InstrumentTuning('Orquesta · C G D A', [36, 43, 50, 57]),
    ],
  };

  static List<InstrumentTuning> forProfile(String id) =>
      _catalog[id] ?? const [];
}
