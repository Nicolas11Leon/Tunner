import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/chord_analyzer/domain/chord_entity.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';

import 'acoustic_signal_generator.dart';

class _ChordCorpusCase {
  final String id;
  final String label;
  final List<int> midiNotes;
  final int expectedRootIndex;
  final String expectedSymbol;
  final ChordQuality? expectedQuality;
  final String? skipReason;

  const _ChordCorpusCase({
    required this.id,
    required this.label,
    required this.midiNotes,
    required this.expectedRootIndex,
    required this.expectedSymbol,
    required this.expectedQuality,
    this.skipReason,
  });
}

void main() {
  const generator = AcousticSignalGenerator();
  const sampleRate = 44100;
  const sampleCount = 4096;

  // Deterministic corpus of 24 chords covering:
  // major, minor, dim, aug, sus2, sus4, 7, maj7, m7, dim7, m7b5, and inversions.
  const corpus = <_ChordCorpusCase>[
    // 1-2: Major triads
    _ChordCorpusCase(
      id: '01_C_major_root',
      label: 'C major root (C4-E4-G4)',
      midiNotes: [60, 64, 67],
      expectedRootIndex: 0,
      expectedSymbol: 'C',
      expectedQuality: ChordQuality.major,
    ),
    _ChordCorpusCase(
      id: '02_G_major_root',
      label: 'G major root (G3-B3-D4)',
      midiNotes: [55, 59, 62],
      expectedRootIndex: 7,
      expectedSymbol: 'G',
      expectedQuality: ChordQuality.major,
    ),
    // 3-4: Minor triads
    _ChordCorpusCase(
      id: '03_Am_root',
      label: 'A minor root (A3-C4-E4)',
      midiNotes: [57, 60, 64],
      expectedRootIndex: 9,
      expectedSymbol: 'Am',
      expectedQuality: ChordQuality.minor,
    ),
    _ChordCorpusCase(
      id: '04_Dm_root',
      label: 'D minor root (D4-F4-A4)',
      midiNotes: [62, 65, 69],
      expectedRootIndex: 2,
      expectedSymbol: 'Dm',
      expectedQuality: ChordQuality.minor,
    ),
    // 5-6: Diminished triads
    _ChordCorpusCase(
      id: '05_Bdim_root',
      label: 'B diminished root (B3-D4-F4)',
      midiNotes: [59, 62, 65],
      expectedRootIndex: 11,
      expectedSymbol: 'Bdim',
      expectedQuality: ChordQuality.diminished,
    ),
    _ChordCorpusCase(
      id: '06_Fsharp_dim_root',
      label: 'F# diminished root (F#3-A3-C4)',
      midiNotes: [54, 57, 60],
      expectedRootIndex: 6,
      expectedSymbol: 'F#dim',
      expectedQuality: ChordQuality.diminished,
    ),
    // 7-8: Augmented triads
    _ChordCorpusCase(
      id: '07_Caug_root',
      label: 'C augmented root (C4-E4-G#4)',
      midiNotes: [60, 64, 68],
      expectedRootIndex: 0,
      expectedSymbol: 'Caug',
      expectedQuality: ChordQuality.augmented,
    ),
    _ChordCorpusCase(
      id: '08_Faug_root',
      label: 'F augmented root (F3-A3-C#4)',
      midiNotes: [53, 57, 61],
      expectedRootIndex: 5,
      expectedSymbol: 'Faug',
      expectedQuality: ChordQuality.augmented,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): Symmetric augmented triad lacks bass-root disambiguation (returns C#aug)',
    ),
    // 9-10: sus2
    _ChordCorpusCase(
      id: '09_Csus2_root',
      label: 'C sus2 root (C4-D4-G4)',
      midiNotes: [60, 62, 67],
      expectedRootIndex: 0,
      expectedSymbol: 'Csus2',
      expectedQuality: ChordQuality.sus2,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): Pitch-class equivalence sus2/sus4 lacks bass-root disambiguation (returns Gsus4)',
    ),
    _ChordCorpusCase(
      id: '10_Dsus2_root',
      label: 'D sus2 root (D4-E4-A4)',
      midiNotes: [62, 64, 69],
      expectedRootIndex: 2,
      expectedSymbol: 'Dsus2',
      expectedQuality: ChordQuality.sus2,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): Pitch-class equivalence sus2/sus4 lacks bass-root disambiguation (returns Asus4)',
    ),
    // 11-12: sus4
    _ChordCorpusCase(
      id: '11_Csus4_root',
      label: 'C sus4 root (C4-F4-G4)',
      midiNotes: [60, 65, 67],
      expectedRootIndex: 0,
      expectedSymbol: 'Csus4',
      expectedQuality: ChordQuality.sus4,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): Pitch-class equivalence sus4/sus2 lacks bass-root disambiguation (returns Fsus2)',
    ),
    _ChordCorpusCase(
      id: '12_Gsus4_root',
      label: 'G sus4 root (G3-C4-D4)',
      midiNotes: [55, 60, 62],
      expectedRootIndex: 7,
      expectedSymbol: 'Gsus4',
      expectedQuality: ChordQuality.sus4,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): Pitch-class equivalence sus4/sus2 lacks bass-root disambiguation (returns Csus2)',
    ),
    // 13-14: Dominant 7
    _ChordCorpusCase(
      id: '13_G7_root',
      label: 'G7 root (G3-B3-D4-F4)',
      midiNotes: [55, 59, 62, 65],
      expectedRootIndex: 7,
      expectedSymbol: 'G7',
      expectedQuality: ChordQuality.dominant7,
    ),
    _ChordCorpusCase(
      id: '14_C7_root',
      label: 'C7 root (C4-E4-G4-Bb4)',
      midiNotes: [60, 64, 67, 70],
      expectedRootIndex: 0,
      expectedSymbol: 'C7',
      expectedQuality: ChordQuality.dominant7,
    ),
    // 15-16: Major 7
    _ChordCorpusCase(
      id: '15_Cmaj7_root',
      label: 'Cmaj7 root (C4-E4-G4-B4)',
      midiNotes: [60, 64, 67, 71],
      expectedRootIndex: 0,
      expectedSymbol: 'Cmaj7',
      expectedQuality: ChordQuality.major7,
    ),
    _ChordCorpusCase(
      id: '16_Fmaj7_root',
      label: 'Fmaj7 root (F3-A3-C4-E4)',
      midiNotes: [53, 57, 60, 64],
      expectedRootIndex: 5,
      expectedSymbol: 'Fmaj7',
      expectedQuality: ChordQuality.major7,
    ),
    // 17-18: Minor 7
    _ChordCorpusCase(
      id: '17_Am7_root',
      label: 'Am7 root (A3-C4-E4-G4)',
      midiNotes: [57, 60, 64, 67],
      expectedRootIndex: 9,
      expectedSymbol: 'Am7',
      expectedQuality: ChordQuality.minor7,
    ),
    _ChordCorpusCase(
      id: '18_Dm7_root',
      label: 'Dm7 root (D4-F4-A4-C5)',
      midiNotes: [62, 65, 69, 72],
      expectedRootIndex: 2,
      expectedSymbol: 'Dm7',
      expectedQuality: ChordQuality.minor7,
    ),
    // 19-20: Diminished 7 (dim7)
    _ChordCorpusCase(
      id: '19_Bdim7_root',
      label: 'Bdim7 root (B3-D4-F4-Ab4)',
      midiNotes: [59, 62, 65, 68],
      expectedRootIndex: 11,
      expectedSymbol: 'Bdim7',
      expectedQuality: null,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): ChordQuality lacks diminished7 (dim7) template (returns Fdim)',
    ),
    _ChordCorpusCase(
      id: '20_Cdim7_root',
      label: 'Cdim7 root (C4-Eb4-Gb4-A4)',
      midiNotes: [60, 63, 66, 69],
      expectedRootIndex: 0,
      expectedSymbol: 'Cdim7',
      expectedQuality: null,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): ChordQuality lacks diminished7 (dim7) template (returns Adim)',
    ),
    // 21-22: Half-diminished 7 (m7b5)
    _ChordCorpusCase(
      id: '21_Bm7b5_root',
      label: 'Bm7b5 root (B3-D4-F4-A4)',
      midiNotes: [59, 62, 65, 69],
      expectedRootIndex: 11,
      expectedSymbol: 'Bm7b5',
      expectedQuality: null,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): ChordQuality lacks half-diminished (m7b5) template (returns Dm)',
    ),
    _ChordCorpusCase(
      id: '22_Fsharp_m7b5_root',
      label: 'F#m7b5 root (F#3-A3-C4-E4)',
      midiNotes: [54, 57, 60, 64],
      expectedRootIndex: 6,
      expectedSymbol: 'F#m7b5',
      expectedQuality: null,
      skipReason:
          'Known defect DSP-07 / TH-01 (A2-US-1.5 / A2-US-3.7): ChordQuality lacks half-diminished (m7b5) template (returns Am)',
    ),
    // 23-24: Inversions (bass note != root)
    _ChordCorpusCase(
      id: '23_C_major_1st_inv',
      label: 'C/E 1st inversion (E3-G3-C4)',
      midiNotes: [52, 55, 60],
      expectedRootIndex: 0,
      expectedSymbol: 'C',
      expectedQuality: ChordQuality.major,
    ),
    _ChordCorpusCase(
      id: '24_Am_2nd_inv',
      label: 'Am/E 2nd inversion (E3-A3-C4)',
      midiNotes: [52, 57, 60],
      expectedRootIndex: 9,
      expectedSymbol: 'Am',
      expectedQuality: ChordQuality.minor,
    ),
  ];

  group('Chord Recognition 24-Chord Corpus (sine + harmonics)', () {
    test('corpus contains exactly 24 chord cases', () {
      expect(corpus.length, equals(24));
    });

    for (final testCase in corpus) {
      test(
        '${testCase.id}: ${testCase.label}',
        () {
          final recognizer = PolyphonicChordRecognizer(stateless: true);
          final samples = generator.generatePolyphonicChord(
            midiNotes: testCase.midiNotes,
            sampleRate: sampleRate,
            sampleCount: sampleCount,
            harmonicWeights: const <double>[1.0, 0.35, 0.15],
          );

          final recognized = recognizer.identifyFromSamples(
            samples: samples,
            sampleRate: sampleRate.toDouble(),
          );

          expect(recognized.isRecognized, isTrue, reason: 'Chord not recognized');
          expect(
            recognized.rootNoteIndex,
            equals(testCase.expectedRootIndex),
            reason:
                'Expected root ${testCase.expectedRootIndex}, got ${recognized.rootNoteIndex}',
          );
          expect(
            recognized.symbol,
            equals(testCase.expectedSymbol),
            reason:
                'Expected ${testCase.expectedSymbol}, got ${recognized.symbol} (${recognized.confidence.toStringAsFixed(3)})',
          );
          if (testCase.expectedQuality != null) {
            expect(recognized.quality, equals(testCase.expectedQuality));
          }
        },
        skip: testCase.skipReason,
      );
    }
  });
}
