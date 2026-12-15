import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/vocal_autotune/domain/autotune_config_entity.dart';
import 'package:tunner/features/vocal_autotune/domain/vocal_autotune_processor.dart';
import 'package:tunner/features/vocal_autotune/domain/vocal_autotune_worker.dart';

void main() {
  final samples = Float64List.fromList(
    List.generate(2048, (i) => 0.4 * math.sin(2 * math.pi * 445 * i / 48000)),
  );
  const config = AutoTuneConfigEntity(isEnabled: true, retuneSpeedMs: 0);

  test('procesa en orden y aplica cambios de configuración', () async {
    final worker = VocalAutoTuneWorker();
    addTearDown(worker.dispose);
    final expected = VocalAutoTuneProcessor(config: config).processAudioBlock(
      pcmSamples: samples,
      detectedPitchHz: 445,
      sampleRate: 48000,
    );
    final result = await worker.process(
      samples: samples,
      pitchHz: 445,
      sampleRate: 48000,
      config: config,
    );
    expect(result, isNotNull);
    expect(result, orderedEquals(expected));
    final bypass = config.copyWith(isEnabled: false);
    final unchanged = await worker.process(
      samples: samples,
      pitchHz: 445,
      sampleRate: 48000,
      config: bypass,
    );
    expect(unchanged, orderedEquals(samples));
  });

  test('descarta bloques obsoletos y libera solicitudes al cerrar', () async {
    final worker = VocalAutoTuneWorker();
    final first = worker.process(
      samples: samples,
      pitchHz: 445,
      sampleRate: 48000,
      config: config,
    );
    final second = worker.process(
      samples: samples,
      pitchHz: 445,
      sampleRate: 48000,
      config: config,
    );
    expect(await first, isNull);
    worker.dispose();
    expect(await second, isNull);
    expect(
      await worker.process(
        samples: samples,
        pitchHz: 445,
        sampleRate: 48000,
        config: config,
      ),
      isNull,
    );
  });
}
