import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/acoustic_rigor_profile.dart';
import 'package:tunner/features/tuner/domain/pitch_stability_filter.dart';
import 'package:tunner/features/tuner/presentation/pitch_stability_controls.dart';
import 'package:flutter/material.dart';

void main() {
  test('default and invalid settings recover direct mode', () {
    expect(AcousticRigorProfile.fromJson({}).pitchSmoothingMs, 0);
    for (final value in [-1.0, 501.0, double.nan, double.infinity]) {
      expect(
        AcousticRigorProfile.fromJson({
          'pitchSmoothingMs': value,
        }).pitchSmoothingMs,
        0,
      );
    }
    final saved = const AcousticRigorProfile().copyWith(pitchSmoothingMs: 150);
    expect(AcousticRigorProfile.fromJson(saved.toJson()).pitchSmoothingMs, 150);
  });
  test(
    'smoothing tracks small changes and resets for larger jumps or loss',
    () {
      final filter = PitchStabilityFilter();
      const base = 440.0;
      double atCents(double cents) => base * math.pow(2, cents / 1200);
      expect(
        filter.process(base, timeMs: 100, hop: 480, sampleRate: 48000),
        base,
      );
      final small = filter.process(
        atCents(5),
        timeMs: 100,
        hop: 480,
        sampleRate: 48000,
      );
      expect(small, greaterThan(base));
      expect(small, lessThan(atCents(5)));
      expect(
        filter.process(atCents(50), timeMs: 100, hop: 480, sampleRate: 48000),
        atCents(50),
      );
      filter.reset();
      expect(
        filter.process(base, timeMs: 100, hop: 480, sampleRate: 48000),
        base,
      );
      expect(
        filter.process(atCents(5), timeMs: 0, hop: 480, sampleRate: 48000),
        atCents(5),
      );
    },
  );
  testWidgets('preset control allows choosing response and custom time', (
    tester,
  ) async {
    double chosen = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PitchStabilityControls(
            valueMs: 0,
            onChanged: (v) => chosen = v,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Estable'));
    expect(chosen, 150);
    expect(find.byKey(const Key('pitch_stability_slider')), findsOneWidget);
  });
}
