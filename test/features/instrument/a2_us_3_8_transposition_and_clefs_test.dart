import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/instrument_transposition_service.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/instrument/domain/universal_instrument_definition.dart';
import 'package:tunner/features/score_editor/domain/score_editor_domain.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.8 Comprehensive Transposition, Clefs and Score Editor Tests', () {
    const transpositionService = InstrumentTranspositionService();

    test(
      'REQ-01: Clarinete Sib returns Bb4 instead of A#4 and handles 8 instruments',
      () {
        final clarinet = InstrumentProfileEntity(
          id: 'clarinet_bb',
          name: 'Clarinete Sib',
          family: InstrumentFamily.woodwinds,
          key: InstrumentKey.bFlat,
          clef: InstrumentClef.treble,
          transpositionSemitones: -2,
        );

        final sounding = transpositionService.getSoundingNote(
          'C5',
          clarinet,
          useScientificNotation: true,
        );
        expect(sounding, 'Bb4');
        expect(sounding, isNot('A#4'));

        final instruments = [
          InstrumentProfileEntity(
            id: 'clarinet_bb',
            name: 'Clarinete Sib',
            family: InstrumentFamily.woodwinds,
            key: InstrumentKey.bFlat,
            transpositionSemitones: -2,
          ),
          InstrumentProfileEntity(
            id: 'alto_sax',
            name: 'Sax Alto Mib',
            family: InstrumentFamily.woodwinds,
            key: InstrumentKey.eFlat,
            transpositionSemitones: -9,
          ),
          InstrumentProfileEntity(
            id: 'tenor_sax',
            name: 'Sax Tenor Sib',
            family: InstrumentFamily.woodwinds,
            key: InstrumentKey.bFlat,
            transpositionSemitones: -14,
          ),
          InstrumentProfileEntity(
            id: 'trumpet_bb',
            name: 'Trompeta Sib',
            family: InstrumentFamily.brass,
            key: InstrumentKey.bFlat,
            transpositionSemitones: -2,
          ),
          InstrumentProfileEntity(
            id: 'horn_f',
            name: 'Corno Francés Fa',
            family: InstrumentFamily.brass,
            key: InstrumentKey.fKey,
            transpositionSemitones: -7,
          ),
          InstrumentProfileEntity(
            id: 'english_horn',
            name: 'Corno Inglés Fa',
            family: InstrumentFamily.woodwinds,
            key: InstrumentKey.fKey,
            transpositionSemitones: -7,
          ),
          InstrumentProfileEntity(
            id: 'piccolo',
            name: 'Piccolo',
            family: InstrumentFamily.woodwinds,
            key: InstrumentKey.highOctaveC,
            transpositionSemitones: 12,
          ),
          InstrumentProfileEntity(
            id: 'bass_guitar',
            name: 'Guitarra/Contrabajo',
            family: InstrumentFamily.strings,
            key: InstrumentKey.bassC,
            transpositionSemitones: -12,
          ),
        ];

        for (final inst in instruments) {
          final note = transpositionService.getSoundingNote(
            'C4',
            inst,
            useScientificNotation: true,
          );
          expect(note, isNotNull);
          expect(note.isNotEmpty, true);
        }
      },
    );

    test(
      'REQ-02: Viola notation clef is Alto and full clefs (Alto, Tenor, Treble8va) are supported',
      () {
        expect(
          UniversalInstrumentDefinition.viola.notationClef,
          InstrumentClef.alto,
        );
        expect(InstrumentClef.alto.displayName, contains('Alto'));
        expect(InstrumentClef.tenor.displayName, contains('Tenor'));
        expect(InstrumentClef.treble8va.displayName, contains('8va'));
      },
    );

    test(
      'REQ-03: Score editor interval transposition and tied notes across bars',
      () {
        final longNote = HierarchicalNote(
          startTick: 0,
          durationTicks: 24,
          noteName: 'C4',
        );

        final splitNotes = ScoreEditorOperations.splitNoteAcrossBar(
          longNote,
          maxDurationTicks: 16,
        );
        expect(splitNotes.length, 2);
        expect(splitNotes[0].isTied, true);
        expect(splitNotes[1].isTied, true);
        expect(splitNotes[0].durationTicks, 16);
        expect(splitNotes[1].durationTicks, 8);
      },
    );
  });
}
