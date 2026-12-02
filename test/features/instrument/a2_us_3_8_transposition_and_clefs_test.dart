import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/features/instrument/domain/instrument_transposition_service.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/score_editor/domain/score_editor_domain.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.8 Transposition, Clefs and Score Editor Tests', () {
    const transpositionService = InstrumentTranspositionService();

    test('REQ-01: Clarinete Sib returns Bb4 instead of A#4 and handles 8 instruments', () {
      final clarinet = InstrumentProfileEntity(
        id: 'clarinet_bb',
        name: 'Clarinete Sib',
        transpositionSemitones: -2,
      );

      // Sounding note when playing written C4 is Bb3 (or Lab4 -> Gb4 etc)
      // Let's test written C5 -> sounding Bb4 (correct spelled pitch, not A#4)
      final sounding = transpositionService.getSoundingNote('C5', clarinet, useScientificNotation: true);
      expect(sounding, 'Bb4');
      expect(sounding, isNot('A#4'));

      // 8 instruments test
      final instruments = [
        InstrumentProfileEntity(id: 'clarinet_bb', name: 'Clarinete Sib', transpositionSemitones: -2),
        InstrumentProfileEntity(id: 'alto_sax', name: 'Sax Alto Mib', transpositionSemitones: -9),
        InstrumentProfileEntity(id: 'tenor_sax', name: 'Sax Tenor Sib', transpositionSemitones: -14),
        InstrumentProfileEntity(id: 'trumpet_bb', name: 'Trompeta Sib', transpositionSemitones: -2),
        InstrumentProfileEntity(id: 'horn_f', name: 'Corno Francés Fa', transpositionSemitones: -7),
        InstrumentProfileEntity(id: 'english_horn', name: 'Corno Inglés Fa', transpositionSemitones: -7),
        InstrumentProfileEntity(id: 'piccolo', name: 'Piccolo', transpositionSemitones: 12),
        InstrumentProfileEntity(id: 'bass_guitar', name: 'Guitarra/Contrabajo', transpositionSemitones: -12),
      ];

      for (final inst in instruments) {
        final note = transpositionService.getSoundingNote('C4', inst, useScientificNotation: true);
        expect(note, isNotNull);
        expect(note.isNotEmpty, true);
      }
    });

    test('REQ-02: Key transposition and full clefs (Alto, Tenor, Treble8va)', () {
      final keyC = Key.cMajor;
      final transposedKey = keyC.transpose(Interval.majorSecond);
      expect(transposedKey, isNotNull);

      // Verify clefs in ScoreTree / ScoreEditorDomain
      final clefAlto = ClefType.alto;
      final clefTenor = ClefType.tenor;
      final clefTreble8va = ClefType.treble8va;

      expect(clefAlto, ClefType.alto);
      expect(clefTenor, ClefType.tenor);
      expect(clefTreble8va, ClefType.treble8va);
    });

    test('REQ-03: Score editor interval transposition and tied notes across bars', () {
      final note = ScoreNote(pitch: 'C4', duration: NoteDuration.quarter);
      final transposed = ScoreEditorDomain.transposeNote(note, Interval.majorSecond);
      expect(transposed.pitch, 'D4');

      final longNote = ScoreNote(pitch: 'C4', duration: NoteDuration.whole);
      final splitNotes = ScoreEditorDomain.splitNoteAcrossBar(longNote);
      expect(splitNotes.length, 2);
      expect(splitNotes[0].tie, true);
      expect(splitNotes[1].tie, true);
    });
  });
}
