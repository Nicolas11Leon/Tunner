import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

void main() {
  test('configured smoothing is applied and silence clears its history', () {
    const rate = 48000, hop = 512;
    final direct = PitchAnalysisPipeline(sampleRate: rate);
    final stable = PitchAnalysisPipeline(sampleRate: rate);
    direct.applyInstrumentFilter(InstrumentAcousticFilterConfig.universal());
    stable.applyInstrumentFilter(
      InstrumentAcousticFilterConfig.universal().copyWith(
        pitchSmoothingMs: 150,
      ),
    );
    var phase = 0.0;
    Uint8List block(double hz) {
      final bytes = Uint8List(hop * 2);
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i < hop; i++) {
        final sample = hz == 0 ? 0 : (math.sin(phase) * 20000).round();
        data.setInt16(i * 2, sample, Endian.little);
        phase += 2 * math.pi * hz / rate;
      }
      return bytes;
    }

    void feedBoth(double hz, int count) {
      for (var i = 0; i < count; i++) {
        final bytes = block(hz);
        direct.processPcm16(bytes);
        stable.processPcm16(bytes);
      }
    }

    feedBoth(440, 60);
    final shifted = 440 * math.pow(2, 5 / 1200).toDouble();
    feedBoth(shifted, 8);
    final bytes = block(shifted);
    final raw = direct.processPcm16(bytes)!.confirmedPitchHz!;
    final filtered = stable.processPcm16(bytes)!.confirmedPitchHz!;
    expect(filtered, lessThan(raw));
    feedBoth(0, 20);
    double? firstRaw, firstFiltered;
    for (var i = 0; i < 20 && firstRaw == null; i++) {
      final next = block(shifted);
      firstRaw = direct.processPcm16(next)?.confirmedPitchHz;
      firstFiltered = stable.processPcm16(next)?.confirmedPitchHz;
    }
    expect(firstRaw, isNotNull);
    expect(firstFiltered, closeTo(firstRaw!, 1e-9));
  });
}
