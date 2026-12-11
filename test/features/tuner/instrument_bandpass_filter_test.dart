import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/instrument_bandpass_filter.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

void main() {
  const rate = 48000;
  const config = InstrumentAcousticFilterConfig(
    minFrequencyHz: 74,
    maxFrequencyHz: 1000,
  );
  Float64List tone(double frequency) => Float64List.fromList(
    List.generate(rate, (i) => math.sin(2 * math.pi * frequency * i / rate)),
  );
  double rms(Float64List data) => math.sqrt(
    data.skip(rate ~/ 2).fold<double>(0, (sum, x) => sum + x * x) / (rate ~/ 2),
  );

  test('preserva la banda y atenúa componentes fuera de ella', () {
    double response(double frequency) {
      final samples = tone(frequency);
      final filter = InstrumentBandpassFilter()..configure(config, rate);
      filter.process(samples);
      return rms(samples) / math.sqrt(0.5);
    }

    expect(response(200), greaterThan(0.95));
    expect(response(10), lessThan(0.03));
    expect(response(5000), lessThan(0.05));
  });

  test('estado continuo entre bloques y reinicio al reconfigurar', () {
    final source = tone(200);
    final whole = Float64List.fromList(source);
    final split = Float64List.fromList(source);
    final filter = InstrumentBandpassFilter()..configure(config, rate);
    filter.process(whole);
    filter.configure(config, rate);
    filter.process(Float64List.sublistView(split, 0, 12345));
    filter.process(Float64List.sublistView(split, 12345));
    expect(split, orderedEquals(whole));
  });

  test('modo universal y rangos fuera de Nyquist no alteran muestras', () {
    for (final setting in [
      InstrumentAcousticFilterConfig.universal(),
      const InstrumentAcousticFilterConfig(
        minFrequencyHz: 100,
        maxFrequencyHz: 25000,
      ),
    ]) {
      final samples = tone(200);
      final original = Float64List.fromList(samples);
      (InstrumentBandpassFilter()..configure(setting, rate)).process(samples);
      expect(samples, orderedEquals(original));
    }
  });
  test('pipeline detecta el tono con interferencia subgrave dominante', () {
    final pipeline = PitchAnalysisPipeline(sampleRate: rate)
      ..applyInstrumentFilter(config);
    double? detected;
    for (var block = 0; block < 30; block++) {
      final bytes = Uint8List(1024 * 2);
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i < 1024; i++) {
        final t = (block * 1024 + i) / rate;
        final value =
            0.18 * math.sin(2 * math.pi * 200 * t) +
            0.65 * math.sin(2 * math.pi * 10 * t);
        data.setInt16(i * 2, (value * 32767).round(), Endian.little);
      }
      final output = pipeline.processPcm16(bytes);
      detected = output?.confirmedPitchHz ?? detected;
    }
    expect(detected, isNotNull);
    expect(detected!, closeTo(200, 2));
  });
}
