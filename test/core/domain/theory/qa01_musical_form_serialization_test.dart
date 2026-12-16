import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/song_form.dart';
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';

void main() {
  group('InstrumentPartEntity serialization', () {
    final score = HierarchicalScore(title: 'Piano study', measures: const []);
    final part = InstrumentPartEntity(
      partId: 'part-1',
      instrumentId: 'clarinet-bb',
      instrumentName: 'Clarinet in B-flat',
      clef: InstrumentClef.treble,
      transpositionSemitones: -2,
      role: EnsembleVoiceRole.innerHarmony,
      score: score,
    );

    test('round trips every field and nested score', () {
      final restored = InstrumentPartEntity.fromMap(part.toMap());

      expect(restored.partId, part.partId);
      expect(restored.instrumentId, part.instrumentId);
      expect(restored.instrumentName, part.instrumentName);
      expect(restored.clef, InstrumentClef.treble);
      expect(restored.transpositionSemitones, -2);
      expect(restored.role, EnsembleVoiceRole.innerHarmony);
      expect(restored.score.title, 'Piano study');
      expect(restored.score.totalMeasures, 0);
    });

    test('uses documented defaults for absent or unknown values', () {
      final restored = InstrumentPartEntity.fromMap({
        'clef': 'unknown-clef',
        'role': 'unknown-role',
      });

      expect(restored.partId, 'part');
      expect(restored.instrumentId, 'flute');
      expect(restored.instrumentName, 'Instrumento');
      expect(restored.clef, InstrumentClef.treble);
      expect(restored.transpositionSemitones, 0);
      expect(restored.role, EnsembleVoiceRole.sopranoLead);
      expect(restored.score.title, '');
    });

    test('copyWith replaces selected values and preserves the rest', () {
      final copied = part.copyWith(
        partId: 'part-2',
        instrumentId: 'flute',
        instrumentName: 'Flute',
        clef: InstrumentClef.alto,
        transpositionSemitones: 0,
        role: EnsembleVoiceRole.sopranoLead,
      );

      expect(copied.partId, 'part-2');
      expect(copied.instrumentId, 'flute');
      expect(copied.instrumentName, 'Flute');
      expect(copied.clef, InstrumentClef.alto);
      expect(copied.transpositionSemitones, 0);
      expect(copied.role, EnsembleVoiceRole.sopranoLead);
      expect(identical(copied.score, score), isTrue);
    });

    test('copyWith without overrides preserves all values', () {
      final copied = part.copyWith();

      expect(copied.partId, part.partId);
      expect(copied.instrumentId, part.instrumentId);
      expect(copied.instrumentName, part.instrumentName);
      expect(copied.clef, part.clef);
      expect(copied.transpositionSemitones, part.transpositionSemitones);
      expect(copied.role, part.role);
      expect(identical(copied.score, part.score), isTrue);
    });
  });

  group('SongForm serialization', () {
    test('round trips sections, voltas, and navigation command', () {
      final form = SongForm(
        sections: const [
          Section(
            name: 'Bridge',
            startMeasure: 9,
            endMeasure: 12,
            repetitionCount: 2,
            voltas: [
              VoltaRule(voltaNumbers: [1, 3], startMeasure: 11, endMeasure: 12),
            ],
          ),
        ],
        navigationCommand: NavigationCommand.toCoda,
      );

      final restored = SongForm.fromJson(form.toJson());
      expect(restored.navigationCommand, NavigationCommand.toCoda);
      expect(restored.sections, hasLength(1));
      expect(restored.sections.single.name, 'Bridge');
      expect(restored.sections.single.repetitionCount, 2);
      expect(restored.sections.single.voltas.single.voltaNumbers, [1, 3]);
      expect(restored.sections.single.voltas.single.startMeasure, 11);
    });

    test('round trips empty volta lists and sections', () {
      const form = SongForm(
        sections: [Section(name: 'Outro', startMeasure: 13, endMeasure: 13)],
      );

      final restored = SongForm.fromJson(form.toJson());
      expect(restored.navigationCommand, NavigationCommand.none);
      expect(restored.sections.single.voltas, isEmpty);
      expect(restored.sections.single.repetitionCount, 1);
      expect(SongForm.fromJson(const {}).sections, isEmpty);
    });

    test('applies defaults to partial maps and unknown navigation values', () {
      final form = SongForm.fromJson({
        'sections': [
          <String, dynamic>{
            'voltas': [
              <String, dynamic>{
                'voltaNumbers': [2.0],
              },
            ],
          },
        ],
        'navigationCommand': 'unknown',
      });

      expect(form.navigationCommand, NavigationCommand.none);
      expect(form.sections.single.name, '');
      expect(form.sections.single.startMeasure, 1);
      expect(form.sections.single.endMeasure, 1);
      expect(form.sections.single.repetitionCount, 1);
      expect(form.sections.single.voltas.single.voltaNumbers, [2]);
      expect(form.sections.single.voltas.single.startMeasure, 1);
      expect(form.sections.single.voltas.single.endMeasure, 1);
      expect(SongForm.fromJson(const {}).sections, isEmpty);
      expect(VoltaRule.fromJson(const {}).voltaNumbers, isEmpty);
      expect(Section.fromJson(const {}).voltas, isEmpty);
    });
  });
}
