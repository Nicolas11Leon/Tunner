import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/musical_duration.dart';
import 'package:tunner/core/domain/theory/tempo_map.dart';

void main() {
  group('TempoEvent validation and serialization', () {
    test('rejects negative ticks and non-finite or non-positive BPM', () {
      expect(() => TempoEvent(tick: -1, bpm: 120), throwsArgumentError);
      expect(() => TempoEvent(tick: 0, bpm: 0), throwsArgumentError);
      expect(() => TempoEvent(tick: 0, bpm: -1), throwsArgumentError);
      expect(() => TempoEvent(tick: 0, bpm: double.nan), throwsArgumentError);
      expect(
        () => TempoEvent(tick: 0, bpm: double.infinity),
        throwsArgumentError,
      );
    });

    test('defaults malformed JSON and round trips beat-unit tempo', () {
      final fallback = TempoEvent.fromJson(const {
        'tick': 2.9,
        'curve': 'unsupported',
        'beatUnit': 'not an object',
      });
      expect(fallback.tick, 2);
      expect(fallback.bpm, 120);
      expect(fallback.curve, TempoCurveType.step);
      expect(fallback.beatUnit, MusicalDuration.quarter);

      final dottedBeat = TempoEvent(
        tick: 960,
        bpm: 80,
        curve: TempoCurveType.linear,
        beatUnit: MusicalDuration.dottedQuarter,
      );
      final restored = TempoEvent.fromJson(dottedBeat.toJson());
      expect(restored, dottedBeat);
      expect(restored.hashCode, dottedBeat.hashCode);
      expect(restored.quarterBpm, 120);
      expect(restored.microsecondsPerQuarter, 500000);
      expect(dottedBeat, isNot(fallback));
      expect(dottedBeat, isNot(Object()));
    });
  });

  group('TempoMap normalization and conversion edges', () {
    test('creates anchors, sorts ticks, and keeps the last duplicate', () {
      final duplicate = TempoEvent(
        tick: 960,
        bpm: 90,
        beatUnit: MusicalDuration.dottedQuarter,
      );
      final map = TempoMap.fromEvents([
        TempoEvent(tick: 960, bpm: 60, beatUnit: MusicalDuration.eighth),
        duplicate,
        TempoEvent(tick: 480, bpm: 100),
      ], defaultBpm: 110);

      expect(map.events.map((event) => event.tick), [0, 480, 960]);
      expect(map.events.first.bpm, 110);
      expect(map.events.last, duplicate);
      expect(map.events.first.beatUnit, MusicalDuration.quarter);
      expect(
        () => map.events.add(TempoEvent(tick: 1920, bpm: 90)),
        throwsUnsupportedError,
      );
    });

    test('uses first event tempo when the anchor default is non-positive', () {
      final first = TempoEvent(
        tick: 480,
        bpm: 72,
        beatUnit: MusicalDuration.eighth,
      );
      final map = TempoMap.fromEvents([first], defaultBpm: 0);

      expect(map.events.first.tick, 0);
      expect(map.events.first.bpm, 72);
      expect(map.events.first.beatUnit, MusicalDuration.eighth);
      expect(map.bpmAtTick(-1), 72);
      expect(map.quarterBpmAtTick(0), 36);
      expect(map.microsecondsPerQuarterAtTick(0), 1666667);
    });

    test('treats non-finite times as zero and inverts constant segments', () {
      final map = TempoMap.constant(120);

      expect(map.ticksToMs(-1), 0);
      expect(map.spanToMs(960, 0), 0);
      expect(map.msToTicks(-1), 0);
      expect(map.msToTicks(double.nan), 0);
      expect(map.msToTicks(double.infinity), 0);
      expect(map.msToTicks(250), 480);
      expect(map.msToTicks(1000), 1920);
      expect(TempoMap.bpmFromMicrosecondsPerQuarter(0), 120);
      expect(TempoMap.bpmFromMicrosecondsPerQuarter(-1), 120);
      expect(TempoMap.bpmFromMicrosecondsPerQuarter(500000), 120);
    });

    test('keeps a zero-slope linear span finite and round-trippable', () {
      final map = TempoMap.fromEvents([
        TempoEvent(tick: 0, bpm: 100, curve: TempoCurveType.linear),
        TempoEvent(tick: 960, bpm: 100),
      ]);

      expect(map.bpmAtTick(480), 100);
      expect(map.quarterBpmAtTick(480), 100);
      expect(map.ticksToMs(960), closeTo(600, 1e-9));
      expect(map.msToTicks(300), 480);
    });

    test('tolerates incomplete JSON and compares maps by event sequence', () {
      final empty = TempoMap.fromJson(const {
        'events': ['invalid'],
      });
      expect(empty.events.single.bpm, 120);
      expect(empty, TempoMap.constant(120));
      expect(empty.hashCode, TempoMap.constant(120).hashCode);
      expect(empty, isNot(TempoMap.constant(100)));
      expect(empty, isNot(Object()));

      final withExtra = TempoMap.fromJson({
        'events': [
          <String, dynamic>{'tick': 960, 'bpm': 90},
          <String, dynamic>{'tick': 0, 'bpm': 120},
          7,
        ],
      });
      expect(TempoMap.fromJson(withExtra.toJson()), withExtra);
    });

    test('rounds an accelerating ramp through both integration directions', () {
      final ramp = TempoMap.fromEvents([
        TempoEvent(tick: 0, bpm: 60, curve: TempoCurveType.linear),
        TempoEvent(tick: 960, bpm: 120),
      ]);
      final midpointMs = ramp.ticksToMs(480);
      expect(midpointMs, closeTo(405.4651081, 1e-5));
      expect(ramp.msToTicks(midpointMs), 480);
      expect(ramp.msToTicks(ramp.ticksToMs(960)), 960);
      expect(ramp.spanToMs(240, 720).isFinite, isTrue);
    });
  });
}
