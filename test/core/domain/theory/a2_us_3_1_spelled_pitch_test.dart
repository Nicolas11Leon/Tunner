import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_interpreter.dart';
import 'package:tunner/core/terminal/domain/i_terminal_feature_ports.dart';
import 'package:tunner/features/guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/instrument/domain/instrument_transposition_service.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/tuner/domain/note_entity.dart';
import 'package:tunner/features/tuner/domain/temperament_engine.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pitch_notation_codec.dart';

void main() {
  group('A2-US-3.1 Reproduccion de defectos (TH-54, TH-57, TH-58)', () {
    const transposition = InstrumentTranspositionService();
    const pedagogyAdapter = InstrumentPedagogyAdapterEngine();

    test('Todos los conversores acuerdan MIDI=62 para C##4', () {
      expect(PitchConverter.noteNameToMidi('C##4'), equals(62));
      expect(CanonicalPitchNotationCodec.noteNameToMidi('C##4'), equals(62));
      expect(TunnerDslInterpreter.tryPitchToMidi('C##4'), equals(62));
      expect(ScorePlaybackCoordinator.noteNameToMidi('C##4'), equals(62));
      expect(transposition.noteNameToMidi('C##4'), equals(62));
      expect(pedagogyAdapter.noteNameToMidi('C##4'), equals(62));
      expect(terminalNoteNameToMidi('C##4'), equals(62));
      expect(CanonicalMidiExporter.noteNameToMidiPitch('C##4'), equals(62));
      expect(
        NoteEntity.frequencyForNote('C##4'),
        closeTo(NoteEntity.frequencyForNote('D4'), 0.01),
      );
    });

    test(
      'Todos los conversores acuerdan MIDI=59 con acarreo de octava en Cb4',
      () {
        expect(PitchConverter.noteNameToMidi('Cb4'), equals(59));
        expect(CanonicalPitchNotationCodec.noteNameToMidi('Cb4'), equals(59));
        expect(TunnerDslInterpreter.tryPitchToMidi('Cb4'), equals(59));
        expect(ScorePlaybackCoordinator.noteNameToMidi('Cb4'), equals(59));
        expect(transposition.noteNameToMidi('Cb4'), equals(59));
        expect(pedagogyAdapter.noteNameToMidi('Cb4'), equals(59));
        expect(terminalNoteNameToMidi('Cb4'), equals(59));
        expect(CanonicalMidiExporter.noteNameToMidiPitch('Cb4'), equals(59));
      },
    );

    test(
      'Todos los conversores soportan rango MIDI completo C-1 (0) hasta G9 (127) y C9 (120)',
      () {
        expect(PitchConverter.noteNameToMidi('C-1'), equals(0));
        expect(PitchConverter.noteNameToMidi('C9'), equals(120));
        expect(PitchConverter.noteNameToMidi('G9'), equals(127));

        expect(CanonicalPitchNotationCodec.noteNameToMidi('C-1'), equals(0));
        expect(CanonicalPitchNotationCodec.noteNameToMidi('C9'), equals(120));
        expect(CanonicalPitchNotationCodec.noteNameToMidi('G9'), equals(127));

        expect(TunnerDslInterpreter.tryPitchToMidi('C-1'), equals(0));
        expect(TunnerDslInterpreter.tryPitchToMidi('C9'), equals(120));
        expect(TunnerDslInterpreter.tryPitchToMidi('G9'), equals(127));

        expect(ScorePlaybackCoordinator.noteNameToMidi('C-1'), equals(0));
        expect(ScorePlaybackCoordinator.noteNameToMidi('C9'), equals(120));
        expect(ScorePlaybackCoordinator.noteNameToMidi('G9'), equals(127));

        expect(transposition.noteNameToMidi('C-1'), equals(0));
        expect(transposition.noteNameToMidi('C9'), equals(120));
        expect(transposition.noteNameToMidi('G9'), equals(127));

        expect(pedagogyAdapter.noteNameToMidi('C-1'), equals(0));
        expect(pedagogyAdapter.noteNameToMidi('C9'), equals(120));
        expect(pedagogyAdapter.noteNameToMidi('G9'), equals(127));

        expect(terminalNoteNameToMidi('C-1'), equals(0));
        expect(terminalNoteNameToMidi('C9'), equals(120));
        expect(terminalNoteNameToMidi('G9'), equals(127));
      },
    );

    test(
      'Rechazo explicito ante entradas invalidas (nunca C4/E4 silencioso)',
      () {
        expect(CanonicalPitchNotationCodec.parse('Mi bemol 4'), isNull);
        expect(
          CanonicalPitchNotationCodec.noteNameToMidi('Mi bemol 4'),
          isNull,
        );
        expect(CanonicalPitchNotationCodec.noteNameToMidi('XYZ'), isNull);
        expect(CanonicalPitchNotationCodec.noteNameToMidi('C###4'), isNull);
        expect(CanonicalPitchNotationCodec.noteNameToMidi('C10'), isNull);

        expect(
          () => TunnerDslInterpreter.pitchToMidi('XYZ'),
          throwsFormatException,
        );
        expect(
          () => TunnerDslInterpreter.pitchToMidi('Mi bemol 4'),
          throwsFormatException,
        );
        expect(
          () => CanonicalMidiExporter.noteNameToMidiPitch('XYZ'),
          throwsFormatException,
        );
      },
    );
  });

  group('SpelledPitch: validacion estricta, MIDI y frecuencia', () {
    test(
      'Acepta limites validos alter[-2..+2], octave[-1..9] y MIDI[0..127]',
      () {
        final cMinus1 = SpelledPitch(PitchStep.c, 0, -1);
        expect(cMinus1.midi, equals(0));
        expect(cMinus1.spn, equals('C-1'));
        expect(cMinus1.solfege, equals('Do-1'));

        final g9 = SpelledPitch(PitchStep.g, 0, 9);
        expect(g9.midi, equals(127));
        expect(g9.spn, equals('G9'));
        expect(g9.solfege, equals('Sol9'));

        final cDoubleSharp4 = SpelledPitch(PitchStep.c, 2, 4);
        expect(cDoubleSharp4.midi, equals(62));
        expect(cDoubleSharp4.spn, equals('C##4'));
        expect(cDoubleSharp4.solfege, equals('Do##4'));

        final dDoubleFlat4 = SpelledPitch(PitchStep.d, -2, 4);
        expect(dDoubleFlat4.midi, equals(60));
        expect(
          dDoubleFlat4.isEnharmonicWith(SpelledPitch(PitchStep.c, 0, 4)),
          isTrue,
        );

        final cb4 = SpelledPitch(PitchStep.c, -1, 4);
        expect(cb4.midi, equals(59));

        final bSharp3 = SpelledPitch(PitchStep.b, 1, 3);
        expect(bSharp3.midi, equals(60));
      },
    );

    test(
      'Rechaza alter, octave o MIDI fuera de rango con RangeError o FormatException',
      () {
        expect(() => SpelledPitch(PitchStep.c, 3, 4), throwsRangeError);
        expect(() => SpelledPitch(PitchStep.c, -3, 4), throwsRangeError);
        expect(() => SpelledPitch(PitchStep.c, 0, -2), throwsRangeError);
        expect(() => SpelledPitch(PitchStep.c, 0, 10), throwsRangeError);
        expect(
          () => SpelledPitch(PitchStep.c, -1, -1),
          throwsRangeError,
        ); // MIDI -1
        expect(
          () => SpelledPitch(PitchStep.g, 1, 9),
          throwsRangeError,
        ); // MIDI 128
        expect(
          () => SpelledPitch(PitchStep.a, 0, 9),
          throwsRangeError,
        ); // MIDI 129
        expect(
          () => SpelledPitch.fromParts(step: 'H', alter: 0, octave: 4),
          throwsA(isA<InvalidPitchFormatException>()),
        );
      },
    );

    test('Calcula frecuencia exacta con a4 configurable y temperamentos', () {
      final a4 = SpelledPitch(PitchStep.a, 0, 4);
      expect(a4.frequency(), closeTo(440.0, 1e-9));
      expect(a4.frequency(a4: 432.0), closeTo(432.0, 1e-9));
      expect(a4.frequency(a4: 442.0), closeTo(442.0, 1e-9));
      expect(a4.frequency(a4: 415.0), closeTo(415.0, 1e-9));

      final cMinus1 = SpelledPitch(PitchStep.c, 0, -1);
      expect(cMinus1.frequency(), closeTo(8.1757989156, 1e-6));

      final g9 = SpelledPitch(PitchStep.g, 0, 9);
      expect(g9.frequency(), closeTo(12543.8539514, 1e-4));

      // Temperamento justo: E4 puro = 5/4 de C4
      final just = TemperamentEngine.justIntonation;
      final c4Freq = SpelledPitch(
        PitchStep.c,
        0,
        4,
      ).frequency(temperament: just, anchorA4: true);
      final e4Freq = SpelledPitch(
        PitchStep.e,
        0,
        4,
      ).frequency(temperament: just, anchorA4: true);
      expect(e4Freq / c4Freq, closeTo(1.25, 0.001));
      expect(
        a4.frequency(temperament: just, anchorA4: true),
        closeTo(440.0, 1e-9),
      );

      expect(() => a4.frequency(a4: 0.0), throwsArgumentError);
      expect(() => a4.frequency(a4: -440.0), throwsArgumentError);
      expect(() => a4.frequency(a4: double.nan), throwsArgumentError);
    });
  });

  group(
    'SpelledPitch.parse: SPN, solfeo latino, aleman y errores explicitos',
    () {
      test('Parsea SPN incluyendo dobles alteraciones y extremos MIDI', () {
        expect(
          SpelledPitch.parse('C#4'),
          equals(SpelledPitch(PitchStep.c, 1, 4)),
        );
        expect(
          SpelledPitch.parse('Bb3'),
          equals(SpelledPitch(PitchStep.b, -1, 3)),
        );
        expect(
          SpelledPitch.parse('C##4'),
          equals(SpelledPitch(PitchStep.c, 2, 4)),
        );
        expect(
          SpelledPitch.parse('Fx4'),
          equals(SpelledPitch(PitchStep.f, 2, 4)),
        );
        expect(
          SpelledPitch.parse('Cb4'),
          equals(SpelledPitch(PitchStep.c, -1, 4)),
        );
        expect(SpelledPitch.parse('C-1').midi, equals(0));
        expect(SpelledPitch.parse('G9').midi, equals(127));
        expect(SpelledPitch.parse('B4').midi, equals(71));
        expect(SpelledPitch.parse('b4').midi, equals(71));
        expect(
          SpelledPitch.parse('F𝄪4'),
          equals(SpelledPitch(PitchStep.f, 2, 4)),
        );
        expect(
          SpelledPitch.parse('B𝄫3'),
          equals(SpelledPitch(PitchStep.b, -2, 3)),
        );
        expect(
          SpelledPitch.parse('C♮4'),
          equals(SpelledPitch(PitchStep.c, 0, 4)),
        );
      });

      test('Parsea solfeo latino incluyendo bemoles, sostenidos y unicode', () {
        expect(
          SpelledPitch.parse('Do4'),
          equals(SpelledPitch(PitchStep.c, 0, 4)),
        );
        expect(
          SpelledPitch.parse('Do#4'),
          equals(SpelledPitch(PitchStep.c, 1, 4)),
        );
        expect(
          SpelledPitch.parse('Reb3'),
          equals(SpelledPitch(PitchStep.d, -1, 3)),
        );
        expect(
          SpelledPitch.parse('Si4'),
          equals(SpelledPitch(PitchStep.b, 0, 4)),
        );
        expect(SpelledPitch.parse('Dob4').midi, equals(59));
        expect(SpelledPitch.parse('Sol#5').midi, equals(80));
        expect(
          SpelledPitch.parse('Fa♯4'),
          equals(SpelledPitch(PitchStep.f, 1, 4)),
        );
        expect(
          SpelledPitch.parse('Si♭3'),
          equals(SpelledPitch(PitchStep.b, -1, 3)),
        );
      });

      test(
        'Parsea notacion alemana (H, B, Fis4, Es3, -is/-es/-isis/-eses)',
        () {
          final h = SpelledPitch.parse('H');
          expect(h, equals(SpelledPitch(PitchStep.b, 0, 4)));
          expect(h.midi, equals(71));
          expect(h.toGerman(), equals('H4'));

          final bGerman = SpelledPitch.parse(
            'B',
            notation: PitchNotation.german,
          );
          expect(bGerman, equals(SpelledPitch(PitchStep.b, -1, 4)));
          expect(bGerman.midi, equals(70));
          expect(bGerman.toGerman(), equals('B4'));

          final fis4 = SpelledPitch.parse('Fis4');
          expect(fis4, equals(SpelledPitch(PitchStep.f, 1, 4)));
          expect(fis4.midi, equals(66));
          expect(fis4.toGerman(), equals('Fis4'));

          final es3 = SpelledPitch.parse('Es3');
          expect(es3, equals(SpelledPitch(PitchStep.e, -1, 3)));
          expect(es3.midi, equals(51));
          expect(es3.toGerman(), equals('Es3'));

          expect(
            SpelledPitch.parse('As4'),
            equals(SpelledPitch(PitchStep.a, -1, 4)),
          );
          expect(
            SpelledPitch.parse('Ces4'),
            equals(SpelledPitch(PitchStep.c, -1, 4)),
          );
          expect(
            SpelledPitch.parse('Dis4'),
            equals(SpelledPitch(PitchStep.d, 1, 4)),
          );
          expect(
            SpelledPitch.parse('Cisis4'),
            equals(SpelledPitch(PitchStep.c, 2, 4)),
          );
          expect(
            SpelledPitch.parse('Heses4'),
            equals(SpelledPitch(PitchStep.b, -2, 4)),
          );
        },
      );

      test('Respeta aislamiento por modo de notacion', () {
        expect(
          () => SpelledPitch.parse('Do4', notation: PitchNotation.spn),
          throwsA(isA<InvalidPitchFormatException>()),
        );
        expect(
          () => SpelledPitch.parse('H4', notation: PitchNotation.spn),
          throwsA(isA<InvalidPitchFormatException>()),
        );
        expect(
          () => SpelledPitch.parse('C4', notation: PitchNotation.solfege),
          throwsA(isA<InvalidPitchFormatException>()),
        );
        expect(
          () => SpelledPitch.parse('Do4', notation: PitchNotation.german),
          throwsA(isA<InvalidPitchFormatException>()),
        );
        expect(
          () => SpelledPitch.parse('Bb4', notation: PitchNotation.german),
          throwsA(isA<InvalidPitchFormatException>()),
        );
      });

      test(
        'Lanza InvalidPitchFormatException ante toda entrada invalida (nunca C4)',
        () {
          const invalidInputs = [
            '',
            '   ',
            '--',
            'rest',
            'silencio',
            'XYZ',
            'Mi bemol 4',
            'C###4',
            'Cbbb4',
            'C#b4',
            'C♮#4',
            'C10',
            'C-2',
            'G#9',
            'Cb-1',
            'C4abc',
            'Doremifa',
            '123',
          ];
          for (final raw in invalidInputs) {
            expect(
              () => SpelledPitch.parse(raw),
              throwsA(isA<InvalidPitchFormatException>()),
              reason: 'Expected InvalidPitchFormatException for "$raw"',
            );
            expect(
              SpelledPitch.tryParse(raw),
              isNull,
              reason: 'Expected tryParse == null for "$raw"',
            );
          }

          expect(
            () => SpelledPitch.parse('H', defaultOctave: null),
            throwsA(isA<InvalidPitchFormatException>()),
          );
        },
      );
    },
  );

  group('PitchConverter y consistencia de paso diatonico / arquitectura', () {
    test('Ida y vuelta canonica nota <-> MIDI <-> frecuencia <-> cents', () {
      for (int midi = 0; midi <= 127; midi++) {
        final spn = PitchConverter.midiToSpn(midi);
        final solfege = PitchConverter.midiToSolfege(midi);
        final german = PitchConverter.midiToGerman(midi);

        expect(PitchConverter.noteNameToMidi(spn), equals(midi));
        expect(PitchConverter.noteNameToMidi(solfege), equals(midi));
        expect(
          PitchConverter.noteNameToMidi(german, notation: PitchNotation.german),
          equals(midi),
        );

        final freq = PitchConverter.midiToFrequency(midi);
        expect(PitchConverter.frequencyToMidi(freq), equals(midi));
        expect(PitchConverter.centsBetween(freq, freq), closeTo(0.0, 1e-9));
      }
    });

    test(
      'RealSheetMusicPainter usa SpelledPitch.diatonicStep de forma coherente',
      () {
        expect(
          RealSheetMusicPainter.computeNoteStepForClef(
            'Mi4',
            InstrumentClef.treble,
          ),
          equals(0),
        );
        expect(
          RealSheetMusicPainter.computeNoteStepForClef(
            'E4',
            InstrumentClef.treble,
          ),
          equals(0),
        );
        expect(
          RealSheetMusicPainter.computeNoteStepForClef(
            'Do4',
            InstrumentClef.treble,
          ),
          equals(-2),
        );
        expect(
          RealSheetMusicPainter.computeNoteStepForClef(
            'Sol2',
            InstrumentClef.bass,
          ),
          equals(0),
        );
        expect(
          RealSheetMusicPainter.computeNoteStepForClef(
            'Fis4',
            InstrumentClef.treble,
          ),
          equals(1),
        );
      },
    );

    test(
      'lib/core/domain/theory/ es Pure Dart sin dependencias de Flutter, dart:io o features/',
      () {
        final theoryDir = Directory('lib/core/domain/theory');
        expect(theoryDir.existsSync(), isTrue);

        final forbidden = RegExp(
          r"import\s+'(package:flutter/|dart:ui|dart:io|dart:isolate|.*features/|.*/data/|.*/presentation/|.*/infrastructure/|.*/application/)",
        );

        final violations = <String>[];
        for (final entity in theoryDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final lines = entity.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.startsWith('import ') && forbidden.hasMatch(line)) {
              violations.add('${entity.path}:${i + 1}: $line');
            }
          }
        }
        expect(violations, isEmpty);
      },
    );
  });
}
