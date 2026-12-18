import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/exotic_modes_scale_library.dart';

void main() {
  test(
    'ExoticModesScaleLibrary includes Greek & exotic modes with guitar fingering',
    () {
      expect(ExoticModesScaleLibrary.catalog.length, greaterThanOrEqualTo(10));
      final dorian = ExoticModesScaleLibrary.catalog.firstWhere(
        (s) => s.id == 'dorian',
      );
      expect(dorian.midiNotesInOctave(62), [62, 64, 65, 67, 69, 71, 72]);

      final positions = dorian.guitarFingering(2, maxFret: 5);
      expect(positions, isNotEmpty);
    },
  );
}
