import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

void main() {
  const rate = 48000, hop = 512, frequency = 27.5;
  for (final noise in [false, true]) {
    for (final timeMs in [0.0, 50.0, 150.0, 500.0]) {
      final pipeline = PitchAnalysisPipeline(sampleRate: rate);
      pipeline.applyInstrumentFilter(
        InstrumentAcousticFilterConfig.universal().copyWith(
          pitchSmoothingMs: timeMs,
        ),
      );
      final random = math.Random(42);
      var phase = 0.0, firstSample = -1, crossing = -1, frames = 0;
      var low = double.infinity, high = -double.infinity;
      final timer = Stopwatch();
      for (var start = 0; start + hop <= rate * 5; start += hop) {
        final bytes = Uint8List(hop * 2);
        final data = ByteData.sublistView(bytes);
        for (var i = 0; i < hop; i++) {
          final index = start + i;
          final hz = index < 3 * rate
              ? frequency
              : frequency * math.pow(2, 5 / 1200);
          final value =
              0.6 *
              (math.sin(phase) +
                  (noise
                      ? 0.0316227766 *
                            math.sqrt(1.5) *
                            (2 * random.nextDouble() - 1)
                      : 0));
          data.setInt16(
            i * 2,
            (value * 32767).round().clamp(-32768, 32767),
            Endian.little,
          );
          phase += 2 * math.pi * hz / rate;
        }
        timer.start();
        final out = pipeline.processPcm16(bytes);
        timer.stop();
        frames++;
        final pitch = out?.confirmedPitchHz;
        if (pitch == null) continue;
        final end = start + hop;
        if (firstSample < 0) firstSample = end;
        final cents = 1200 * math.log(pitch / frequency) / math.ln2;
        if (end >= rate && end < rate * 3) {
          low = math.min(low, cents);
          high = math.max(high, cents);
        }
        if (end >= rate * 3 && crossing < 0 && cents >= 4.5) crossing = end;
      }
      stdout.writeln(
        'noise=$noise timeMs=$timeMs acquisition_ms=${firstSample * 1000 / rate} maxabs=${math.max(low.abs(), high.abs())} spread=${high - low} t90_ms=${(crossing - rate * 3) * 1000 / rate} us_per_hop=${timer.elapsedMicroseconds / frames}',
      );
    }
  }
}
