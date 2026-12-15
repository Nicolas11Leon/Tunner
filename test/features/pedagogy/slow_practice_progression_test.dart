import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/slow_practice_progression.dart';

void main() {
  test(
    'avanza tras tres ejecuciones limpias consecutivas hasta el objetivo',
    () {
      final progression = SlowPracticeProgression(120);
      expect(progression.bpm, 72);
      progression.recordRun(clean: true);
      progression.recordRun(clean: false);
      expect(progression.cleanRuns, 0);
      for (final bpm in [84, 96, 108, 120]) {
        progression.recordRun(clean: true);
        progression.recordRun(clean: true);
        expect(progression.recordRun(clean: true), bpm);
      }
      expect(progression.atTarget, isTrue);
      expect(progression.recordRun(clean: false), 120);
    },
  );

  test('respeta el mínimo del transporte y rechaza objetivos inválidos', () {
    expect(SlowPracticeProgression(20).bpm, 20);
    expect(() => SlowPracticeProgression(19), throwsRangeError);
    expect(() => SlowPracticeProgression(301), throwsRangeError);
  });
}
