import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/anacrusis.dart';
import 'package:tunner/core/domain/theory/key_map.dart';
import 'package:tunner/core/domain/theory/musical_duration.dart';
import 'package:tunner/core/domain/theory/scale.dart';
import 'package:tunner/core/domain/theory/time_signature.dart';

void main() {
  test('duraciones y compases conservan sus contratos al serializar', () {
    final duration = MusicalDuration(
      base: NoteDurationBase.eighth,
      dots: 1,
      tuplet: TupletRatio.triplet,
    );
    expect(duration.exactQuarterFraction, (numerator: 1, denominator: 2));
    expect(MusicalDuration.fromJson(duration.toJson()), duration);
    expect(() => TupletRatio(0, 2), throwsArgumentError);
    expect(() => MusicalDuration.fromDenominator(3), throwsArgumentError);
    final meter = TimeSignature.parse('3+2+2/8');
    expect(meter.beatStartTicks, [0, 1440, 2400]);
    expect(TimeSignature.fromJson(meter.toJson()), meter);
    expect(TimeSignature.compoundTime68.beatCount, 2);
    expect(() => TimeSignature.parse('bad'), throwsFormatException);
    expect(() => TimeSignature.validated(4, 3), throwsArgumentError);
    final pickup = Anacrusis.fromDuration(
      MusicalDuration.quarter,
      TimeSignature.commonTime44,
    );
    expect(pickup.missingStartTicks, 2880);
    expect(pickup.measureStartTick(2), 4800);
    expect(Anacrusis.fromJson(pickup.toJson()), pickup);
    expect(
      () => Anacrusis.fromTicks(0, TimeSignature.commonTime44),
      throwsRangeError,
    );
  });

  test('armaduras y escalas conservan ortografía y límites', () {
    final map = KeyMap.fromChanges([
      KeyChange(tick: 960, fifths: 2),
      KeyChange(tick: 960, fifths: -2),
    ]);
    expect(map.fifthsAtTick(0), 0);
    expect(map.fifthsAtTick(960), -2);
    expect(KeyMap.fromJson(map.toJson()), map);
    expect(() => KeyChange(tick: -1, fifths: 0), throwsArgumentError);
    final scale = Scale.parse('C4 major');
    expect(scale.degree(8).octave, 5);
    expect(scale.ascending(octaves: 2, includeOctaveTop: true).length, 15);
    expect(scale.descending().length, 8);
    expect(scale.containsPitchClass(12), isTrue);
    expect(scale.degreeOf(scale.tonic), 1);
    expect(Scale.tryParse('invalid'), isNull);
    expect(() => scale.degree(0), throwsRangeError);
  });
}
