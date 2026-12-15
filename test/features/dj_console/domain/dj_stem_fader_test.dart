import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_stem_isolation_entity.dart';

void main() {
  test('faders preserve mute and reject invalid gains', () {
    const initial = DjStemIsolationEntity();
    final muted = initial.toggleMute(DjStemType.vocals);
    final adjusted = muted.withGain(DjStemType.vocals, 0.35);
    expect(adjusted.gain(DjStemType.vocals), 0.35);
    expect(adjusted.effectiveVocalGain, 0);
    expect(adjusted.toggleMute(DjStemType.vocals).effectiveVocalGain, 0.35);
    expect(adjusted.withGain(DjStemType.bass, 2).bassGain, 1);
    expect(adjusted.withGain(DjStemType.bass, -1).bassGain, 0);
    expect(adjusted.withGain(DjStemType.bass, double.nan), same(adjusted));
  });

  test('changes only the selected stem and deck', () {
    final mixer = DjPerformanceOrchestrator();
    mixer.setStemGain('A', DjStemType.bass, 0.25);
    expect(mixer.deckA.stems.bassGain, 0.25);
    expect(mixer.deckA.stems.vocalGain, 1);
    expect(mixer.deckB.stems.bassGain, 1);
    mixer.toggleStem('A', DjStemType.bass);
    expect(mixer.deckA.stems.effectiveBassGain, 0);
    mixer.toggleStem('A', DjStemType.bass);
    expect(mixer.deckA.stems.effectiveBassGain, 0.25);
  });

  test('configured gains reach the audio isolation processor', () {
    const rate = 44100;
    final input = Float32List.fromList(
      List.generate(4096, (i) => 0.1 * math.sin(2 * math.pi * 110 * i / rate)),
    );
    var stems = const DjStemIsolationEntity();
    for (final type in DjStemType.values) {
      stems = stems.withGain(type, 0);
    }
    final output = DjAudioProcessor(
      sampleRate: rate,
    ).applyStemIsolation(input, stems);
    expect(output.every((sample) => sample == 0), isTrue);
  });
}
