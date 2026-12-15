import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/domain/dj_stem_isolation_entity.dart';

Float32List signal(int length) => Float32List.fromList(
  List.generate(length, (i) => 0.3 * math.sin(2 * math.pi * 440 * i / 44100)),
);

void main() {
  test('EQ bypass transitions and deck resets retain finite samples', () {
    final processor = DjAudioProcessor();
    final input = signal(1024);
    for (final deck in ['A', 'B']) {
      final flat = processor.apply3BandEqForDeck(deck, input);
      expect(flat, orderedEquals(input));
      final cut = processor.apply3BandEqForDeck(
        deck,
        input,
        eqLow: 0,
        eqMid: 0.4,
        eqHigh: 1.5,
      );
      expect(cut.every((x) => x.isFinite), isTrue);
      processor.apply3BandEqForDeck(deck, input, bypassed: true);
      processor.apply3BandEqForDeck(deck, input, bypassed: true);
      processor.apply3BandEqForDeck(deck, input, bypassed: false);
      processor.resetDeckFilterState(deck);
      expect(processor.apply3BandEqForDeck(deck, input), orderedEquals(input));
      expect(processor.apply3BandEqForDeck(deck, Float32List(0)), isEmpty);
    }
  });

  test('bipolar sweeps, bypass and reset work on both decks', () {
    final processor = DjAudioProcessor();
    final input = signal(512);
    for (final deck in ['A', 'B']) {
      expect(
        processor.applyBipolarFilterForDeck(deck, input, 0),
        orderedEquals(input),
      );
      for (final position in [-1.0, -0.3, 0.4, 1.0]) {
        final output = processor.applyBipolarFilterForDeck(
          deck,
          input,
          position,
        );
        expect(output.every((x) => x.isFinite), isTrue);
      }
      processor.applyBipolarFilterForDeck(deck, input, 0, bypassed: true);
      processor.resetDeckFilterState(deck);
      expect(
        processor.applyBipolarFilterForDeck(deck, Float32List(0), 1),
        isEmpty,
      );
    }
  });

  test('persistent delay carries an impulse across blocks and resets', () {
    final delay = StatefulDelayLine(maxDelaySamples: 16);
    final first = delay.process(
      input: Float32List.fromList([1, 0]),
      delaySamples: 3,
      dryWet: 1,
      feedback: 0.5,
    );
    final second = delay.process(
      input: Float32List(5),
      delaySamples: 3,
      dryWet: 1,
      feedback: 0.5,
    );
    expect(first, orderedEquals([0, 0]));
    expect(second, orderedEquals([0, 1, 0, 0, 0.5]));
    delay.reset();
    expect(
      delay.process(input: Float32List(8), delaySamples: 3, dryWet: 1),
      everyElement(0),
    );
    expect(
      delay.process(input: Float32List.fromList([1]), delaySamples: 0),
      orderedEquals([1]),
    );
    final processor = DjAudioProcessor();
    expect(
      processor.applyDelay(
        Float32List.fromList([1, 0, 0]),
        delaySamples: 2,
        dryWet: 1,
      ),
      orderedEquals([0, 0, 1]),
    );
  });

  test('mix handles unequal decks, isolation, reverb and limiting', () {
    final processor = DjAudioProcessor();
    final output = processor.mixBuffers(
      bufferA: signal(1024),
      bufferB: signal(512),
      gainA: 4,
      gainB: 2,
      eqLowA: 0.7,
      filterB: 0.6,
      stemsA: const DjStemIsolationEntity(isVocalMuted: true),
      delayActiveA: true,
      delaySamplesA: 32,
      usePersistentDelay: false,
      reverbSendA: 0.5,
    );
    expect(output.length, 1024);
    expect(output.every((x) => x.isFinite && x.abs() <= 1), isTrue);
    final split = processor.encodeSplitCueStereo(
      masterMono: Float32List.fromList([2, 0.25]),
      cueMono: Float32List.fromList([-2]),
    );
    expect(split.length, 4);
    expect(split[0], lessThanOrEqualTo(1));
    expect(split[1], greaterThanOrEqualTo(-1));
    expect(split[2], 0.25);
    expect(split[3], 0);
    expect(
      processor.applyStemIsolation(
        Float32List(0),
        const DjStemIsolationEntity(),
      ),
      isEmpty,
    );
  });

  test('preset synthesis is deterministic and bounded across styles', () {
    final processor = DjAudioProcessor(sampleRate: 8000);
    for (final title in [
      'cyber',
      'house',
      'funk',
      'afro',
      'lo-fi',
      'unknown',
    ]) {
      final a = processor.synthesizePresetTrack(
        title,
        bpm: 240,
        deckId: 'A',
        durationMs: 1000,
      );
      final b = processor.synthesizePresetTrack(
        title,
        bpm: 240,
        deckId: 'A',
        durationMs: 1000,
      );
      expect(a.length, 8000);
      expect(a, orderedEquals(b));
      expect(a.any((x) => x != 0), isTrue);
      expect(a.every((x) => x.isFinite && x.abs() <= 1), isTrue);
    }
  });
}
