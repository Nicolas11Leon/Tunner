import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';

void main() {
  group('A2-US-3.2 Reproduccion de defectos de deletreo sin contexto tonal', () {
    test(
      'Conversor sin contexto tonal falla en Cb mayor, F# mayor y G# menor armonica frente a Key.spellMidi',
      () {
        // Defecto base: SpelledPitch.fromMidi / PitchConverter.midiToSpn usan tablas fijas
        // de sostenidos/bemoles sin contexto tonal, por lo que no pueden producir Cb, E# ni F##.
        expect(PitchConverter.midiToSpn(71), equals('B4'));
        expect(PitchConverter.midiToSpn(65), equals('F4'));
        expect(PitchConverter.midiToSpn(67), equals('G4'));

        // Con Key contextual, cada MIDI se deletrea segun la tonalidad y modo:
        final cbMajor = Key(SpelledPitch.parse('Cb4'), KeyMode.major);
        expect(cbMajor.spellMidi(71).spn, equals('Cb5'));
        expect(cbMajor.spellMidi(64).spn, equals('Fb4'));

        final fSharpMajor = Key(SpelledPitch.parse('F#4'), KeyMode.major);
        expect(fSharpMajor.spellMidi(65).spn, equals('E#4'));

        final gSharpHarmonicMinor = Key(
          SpelledPitch.parse('G#4'),
          KeyMode.harmonicMinor,
        );
        expect(gSharpHarmonicMinor.spellMidi(67).spn, equals('F##4'));
      },
    );

    test(
      'KeyChange.tonicName resuelve modos eclesiasticos correctamente sin colapsar a mayor',
      () {
        expect(
          KeyChange(tick: 0, fifths: 0, mode: KeyMode.dorian).tonicName,
          equals('D'),
        );
        expect(
          KeyChange(tick: 0, fifths: 0, mode: KeyMode.phrygian).tonicName,
          equals('E'),
        );
        expect(
          KeyChange(tick: 0, fifths: 0, mode: KeyMode.lydian).tonicName,
          equals('F'),
        );
        expect(
          KeyChange(tick: 0, fifths: 0, mode: KeyMode.mixolydian).tonicName,
          equals('G'),
        );
        expect(
          KeyChange(tick: 0, fifths: 0, mode: KeyMode.locrian).tonicName,
          equals('B'),
        );
      },
    );
  });

  group(
    'Interval: construccion, calidad, inversion, aritmetica y transposicion',
    () {
      test(
        'Calidades P, M, m, A, d, AA, dd en intervalos simples, compuestos y descendentes',
        () {
          expect(const Interval(0, 0).quality, equals(IntervalQuality.perfect));
          expect(const Interval(0, 0).shortName, equals('P1'));
          expect(
            const Interval(0, 1).quality,
            equals(IntervalQuality.augmented),
          );
          expect(const Interval(0, 1).shortName, equals('A1'));
          expect(
            const Interval(0, 2).quality,
            equals(IntervalQuality.doublyAugmented),
          );
          expect(const Interval(0, 2).shortName, equals('AA1'));

          expect(const Interval(1, 1).quality, equals(IntervalQuality.minor));
          expect(const Interval(1, 2).quality, equals(IntervalQuality.major));
          expect(
            const Interval(1, 0).quality,
            equals(IntervalQuality.diminished),
          );
          expect(
            const Interval(1, -1).quality,
            equals(IntervalQuality.doublyDiminished),
          );
          expect(const Interval(1, -1).shortName, equals('dd2'));

          expect(const Interval(3, 5).quality, equals(IntervalQuality.perfect));
          expect(
            const Interval(3, 6).quality,
            equals(IntervalQuality.augmented),
          );
          expect(
            const Interval(3, 7).quality,
            equals(IntervalQuality.doublyAugmented),
          );
          expect(
            const Interval(4, 6).quality,
            equals(IntervalQuality.diminished),
          );
          expect(
            const Interval(4, 5).quality,
            equals(IntervalQuality.doublyDiminished),
          );

          // Compuestos
          expect(const Interval(8, 14).quality, equals(IntervalQuality.major));
          expect(const Interval(8, 14).shortName, equals('M9'));
          expect(
            const Interval(10, 17).quality,
            equals(IntervalQuality.perfect),
          );
          expect(const Interval(10, 17).shortName, equals('P11'));

          // Descendentes
          expect(
            const Interval(-4, -7).quality,
            equals(IntervalQuality.perfect),
          );
          expect(const Interval(-4, -7).shortName, equals('-P5'));
          expect(
            const Interval(0, -1).quality,
            equals(IntervalQuality.augmented),
          );
          expect(const Interval(0, -1).shortName, equals('-A1'));
        },
      );

      test('Interval.fromQuality, parse y rechazo de calidades imposibles', () {
        expect(
          Interval.fromQuality(IntervalQuality.major, 3),
          equals(const Interval(2, 4)),
        );
        expect(
          Interval.fromQuality(IntervalQuality.minor, -6),
          equals(const Interval(-5, -8)),
        );
        expect(
          Interval.fromQuality(IntervalQuality.doublyAugmented, 4),
          equals(const Interval(3, 7)),
        );
        expect(
          Interval.fromQuality(IntervalQuality.diminished, 7),
          equals(const Interval(6, 9)),
        );
        expect(
          Interval.fromQuality(IntervalQuality.doublyDiminished, 7),
          equals(const Interval(6, 8)),
        );

        expect(Interval.parse('M3'), equals(const Interval(2, 4)));
        expect(Interval.parse('AA4'), equals(const Interval(3, 7)));
        expect(Interval.parse('-dd7'), equals(const Interval(-6, -8)));
        expect(Interval.tryParse('invalid'), isNull);

        expect(
          () => Interval.fromQuality(IntervalQuality.major, 5),
          throwsArgumentError,
        );
        expect(
          () => Interval.fromQuality(IntervalQuality.perfect, 3),
          throwsArgumentError,
        );
        expect(
          () => Interval.fromQuality(IntervalQuality.perfect, 0),
          throwsArgumentError,
        );
      });

      test(
        'Inversion armonica preserva involucion en todos los intervalos simples',
        () {
          const samples = <Interval>[
            Interval(0, 0), // P1 <-> P8
            Interval(0, 1), // A1 <-> d8
            Interval(1, 1), // m2 <-> M7
            Interval(1, 2), // M2 <-> m7
            Interval(2, 3), // m3 <-> M6
            Interval(2, 4), // M3 <-> m6
            Interval(3, 5), // P4 <-> P5
            Interval(3, 6), // A4 <-> d5
            Interval(3, 7), // AA4 <-> dd5
          ];

          for (final interval in samples) {
            final inverted = interval.inverted();
            expect(inverted.inverted(), equals(interval));
          }

          expect(
            const Interval(2, 4).inverted(),
            equals(const Interval(5, 8)), // m6
          );
          expect(
            const Interval(3, 6).inverted(),
            equals(const Interval(4, 6)), // d5
          );
          expect(
            const Interval(8, 14).inverted(),
            equals(const Interval(6, 10)), // M9 -> m7
          );
          expect(
            const Interval(-2, -4).inverted(),
            equals(const Interval(-5, -8)), // -M3 -> -m6
          );
        },
      );

      test('Suma, resta, negacion y transposicion de SpelledPitch', () {
        const m3 = Interval(2, 3);
        const major3 = Interval(2, 4);
        const p5 = Interval(4, 7);
        const a4 = Interval(3, 6);
        const d5 = Interval(4, 6);

        expect(major3 + m3, equals(p5));
        expect(p5 - major3, equals(m3));
        expect(major3 + major3, equals(const Interval(4, 8))); // A5
        expect(m3 + m3, equals(d5)); // d5
        expect(a4 + d5, equals(const Interval(7, 12))); // P8
        expect(-p5, equals(const Interval(-4, -7)));

        final b3 = SpelledPitch.parse('B3');
        expect(
          const Interval(1, 2).transpose(b3),
          equals(SpelledPitch.parse('C#4')),
        );

        final cb4 = SpelledPitch.parse('Cb4');
        expect(
          cb4.transpose(const Interval(-1, -2)),
          equals(SpelledPitch.parse('Bbb3')),
        );

        final fSharp4 = SpelledPitch.parse('F#4');
        expect(
          fSharp4.transpose(const Interval(6, 11)),
          equals(SpelledPitch.parse('E#5')),
        );

        final gSharp4 = SpelledPitch.parse('G#4');
        expect(
          gSharp4.transpose(const Interval(6, 11)),
          equals(SpelledPitch.parse('F##5')),
        );

        final cSharp4 = SpelledPitch.parse('C#4');
        final dbb4 = SpelledPitch.parse('Dbb4');
        expect(
          Interval.between(cSharp4, dbb4),
          equals(const Interval(1, -1)), // dd2
        );
        expect(
          cSharp4.transpose(Interval.between(cSharp4, dbb4)),
          equals(dbb4),
        );

        final cb4ToC4 = Interval.between(cb4, SpelledPitch.parse('C4'));
        expect(cb4ToC4, equals(const Interval(0, 1)));
        expect(
          Interval.between(SpelledPitch.parse('C4'), cb4),
          equals(const Interval(0, -1)),
        );
        expect(
          SpelledPitch.parse('C4').transpose(const Interval(0, -1)),
          equals(cb4),
        );

        // Limites MIDI y alteracion
        expect(
          () => SpelledPitch.parse('C-1').transpose(const Interval(-1, -1)),
          throwsRangeError,
        );
        expect(
          () => SpelledPitch.parse('Cbb4').transpose(const Interval(0, -1)),
          throwsRangeError,
        );
      });
    },
  );

  group('Key: 9 modos, calculo de fifths, transpose y spell contextual', () {
    test(
      'Calculo algebraico de fifths e inversa Key.fromFifths en todos los modos',
      () {
        expect(
          Key(SpelledPitch.parse('Cb4'), KeyMode.major).fifths,
          equals(-7),
        );
        expect(
          Key(SpelledPitch.parse('Gb4'), KeyMode.major).fifths,
          equals(-6),
        );
        expect(Key(SpelledPitch.parse('C4'), KeyMode.major).fifths, equals(0));
        expect(Key(SpelledPitch.parse('F#4'), KeyMode.major).fifths, equals(6));
        expect(Key(SpelledPitch.parse('C#4'), KeyMode.major).fifths, equals(7));

        expect(
          Key(SpelledPitch.parse('Ab4'), KeyMode.minor).fifths,
          equals(-7),
        );
        expect(Key(SpelledPitch.parse('A4'), KeyMode.minor).fifths, equals(0));
        expect(Key(SpelledPitch.parse('A#4'), KeyMode.minor).fifths, equals(7));
        expect(
          Key(SpelledPitch.parse('G#4'), KeyMode.harmonicMinor).fifths,
          equals(5),
        );
        expect(
          Key(SpelledPitch.parse('C#4'), KeyMode.melodicMinor).fifths,
          equals(4),
        );

        expect(Key(SpelledPitch.parse('D4'), KeyMode.dorian).fifths, equals(0));
        expect(
          Key(SpelledPitch.parse('E4'), KeyMode.phrygian).fifths,
          equals(0),
        );
        expect(Key(SpelledPitch.parse('F4'), KeyMode.lydian).fifths, equals(0));
        expect(
          Key(SpelledPitch.parse('G4'), KeyMode.mixolydian).fifths,
          equals(0),
        );
        expect(
          Key(SpelledPitch.parse('B4'), KeyMode.locrian).fifths,
          equals(0),
        );
        expect(
          Key(SpelledPitch.parse('Cb4'), KeyMode.lydian).fifths,
          equals(-6),
        );

        for (int fifths = -7; fifths <= 7; fifths++) {
          for (final mode in KeyMode.values) {
            final key = Key.fromFifths(fifths, mode);
            expect(key.fifths, equals(fifths));
            expect(key.mode, equals(mode));
          }
        }
      },
    );

    test('Key.transpose(Interval) y alias ionian/aeolian', () {
      expect(KeyMode.ionian, equals(KeyMode.major));
      expect(KeyMode.aeolian, equals(KeyMode.minor));

      final cMajor = Key(SpelledPitch.parse('C4'), KeyMode.major);
      final gMajor = cMajor.transpose(Interval.perfectFifth);
      expect(gMajor, equals(Key(SpelledPitch.parse('G4'), KeyMode.major)));
      expect(gMajor.fifths, equals(1));

      final dMajor = gMajor.transpose(Interval.perfectFifth);
      expect(dMajor, equals(Key(SpelledPitch.parse('D4'), KeyMode.major)));
      expect(dMajor.fifths, equals(2));

      final cbMajor = Key(SpelledPitch.parse('Cb4'), KeyMode.major);
      final dbMajor = cbMajor.transpose(Interval.majorSecond);
      expect(dbMajor, equals(Key(SpelledPitch.parse('Db4'), KeyMode.major)));
      expect(dbMajor.fifths, equals(-5));

      final fSharpHarmonic = Key(
        SpelledPitch.parse('F#4'),
        KeyMode.harmonicMinor,
      );
      final gSharpHarmonic = fSharpHarmonic.transpose(Interval.majorSecond);
      expect(
        gSharpHarmonic,
        equals(Key(SpelledPitch.parse('G#4'), KeyMode.harmonicMinor)),
      );
      expect(gSharpHarmonic.fifths, equals(5));
    });

    test(
      'Key.spell(pitchClass) respeta bemoles y sostenidos sin tablas hardcodeadas',
      () {
        final dbMajor = Key(SpelledPitch.parse('Db4'), KeyMode.major);
        expect(dbMajor.spell(1).spn, equals('Db4'));
        expect(dbMajor.spell(3).spn, equals('Eb4'));
        expect(dbMajor.spell(6).spn, equals('Gb4'));
        expect(dbMajor.spell(8).spn, equals('Ab4'));
        expect(dbMajor.spell(10).spn, equals('Bb4'));

        final cSharpMajor = Key(SpelledPitch.parse('C#4'), KeyMode.major);
        expect(cSharpMajor.spell(0).spn, equals('B#4'));
        expect(cSharpMajor.spell(5).spn, equals('E#4'));

        final gSharpHarmonic = Key(
          SpelledPitch.parse('G#4'),
          KeyMode.harmonicMinor,
        );
        expect(gSharpHarmonic.spell(7).spn, equals('F##4'));
        expect(gSharpHarmonic.spell(3).spn, equals('D#4'));
      },
    );
  });

  group('Scale: deletreo diatonico y matriz completa 30 tonalidades x 9 modos', () {
    test(
      'Casos canonicos de borde: Cb mayor, F# mayor, G# menor armonica y A# lidia',
      () {
        final cbMajorScale = Scale.fromKey(
          Key(SpelledPitch.parse('Cb4'), KeyMode.major),
        );
        expect(
          cbMajorScale.degrees.map((p) => p.spn).toList(),
          equals(['Cb4', 'Db4', 'Eb4', 'Fb4', 'Gb4', 'Ab4', 'Bb4']),
        );

        final fSharpMajorScale = Scale.fromKey(
          Key(SpelledPitch.parse('F#4'), KeyMode.major),
        );
        expect(
          fSharpMajorScale.degrees.map((p) => p.spn).toList(),
          equals(['F#4', 'G#4', 'A#4', 'B4', 'C#5', 'D#5', 'E#5']),
        );

        final gSharpHarmonicScale = Scale.fromKey(
          Key(SpelledPitch.parse('G#4'), KeyMode.harmonicMinor),
        );
        expect(
          gSharpHarmonicScale.degrees.map((p) => p.spn).toList(),
          equals(['G#4', 'A#4', 'B4', 'C#5', 'D#5', 'E5', 'F##5']),
        );

        final aSharpLydianScale = Scale.fromKey(
          Key(SpelledPitch.parse('A#4'), KeyMode.lydian),
        );
        expect(
          aSharpLydianScale.degrees.map((p) => p.spn).toList(),
          equals(['A#4', 'B#4', 'C##5', 'D##5', 'E#5', 'F##5', 'G##5']),
        );
      },
    );

    test(
      'Matriz exhaustiva: 30 tonalidades x 7 modos diatonicos + menor armonica + menor melodica (270 escalas)',
      () {
        const expectedOffsetsByMode = <KeyMode, List<int>>{
          KeyMode.major: [0, 2, 4, 5, 7, 9, 11],
          KeyMode.dorian: [0, 2, 3, 5, 7, 9, 10],
          KeyMode.phrygian: [0, 1, 3, 5, 7, 8, 10],
          KeyMode.lydian: [0, 2, 4, 6, 7, 9, 11],
          KeyMode.mixolydian: [0, 2, 4, 5, 7, 9, 10],
          KeyMode.minor: [0, 2, 3, 5, 7, 8, 10],
          KeyMode.locrian: [0, 1, 3, 5, 6, 8, 10],
          KeyMode.harmonicMinor: [0, 2, 3, 5, 7, 8, 11],
          KeyMode.melodicMinor: [0, 2, 3, 5, 7, 9, 11],
        };

        // 15 tonalidades mayores (fifths -7..+7) + 15 tonalidades menores (fifths -7..+7) = 30 tonalidades
        final thirtyTonics = <SpelledPitch>[
          for (int fifths = -7; fifths <= 7; fifths++)
            Key.fromFifths(fifths, KeyMode.major).tonic,
          for (int fifths = -7; fifths <= 7; fifths++)
            Key.fromFifths(fifths, KeyMode.minor).tonic,
        ];
        expect(thirtyTonics.length, equals(30));

        int totalScalesVerified = 0;
        for (final tonic in thirtyTonics) {
          for (final mode in KeyMode.values) {
            final key = Key(tonic, mode);
            final scale = Scale.fromKey(key);
            final expectedOffsets = expectedOffsetsByMode[mode]!;

            expect(scale.degrees.length, equals(7));

            for (int degree = 0; degree < 7; degree++) {
              final pitch = scale.degrees[degree];
              final expectedStep = PitchStep.fromDiatonicIndex(
                tonic.step.diatonicIndex + degree,
              );

              // Invariante 1: letter = (tonicLetter + degree) mod 7
              expect(
                pitch.step,
                equals(expectedStep),
                reason:
                    'Letra diatonica invalida en ${tonic.spn} ${mode.name} grado $degree',
              );

              // Invariante 2: semitonos exactos desde la tonica
              expect(
                pitch.midi - tonic.midi,
                equals(expectedOffsets[degree]),
                reason:
                    'Semitono invalido en ${tonic.spn} ${mode.name} grado $degree',
              );

              // Invariante 3: alter = semitones - semitonosNaturales(letter) en [-2, +2]
              expect(pitch.alter, inInclusiveRange(-2, 2));

              // Invariante 4: Key.spellMidi y Scale.degreeOf consistentes
              expect(key.spellMidi(pitch.midi), equals(pitch));
              expect(scale.containsPitch(pitch), isTrue);
              expect(scale.degreeOf(pitch), equals(degree + 1));
            }

            totalScalesVerified++;
          }
        }

        expect(totalScalesVerified, equals(270));
      },
    );
  });
}
