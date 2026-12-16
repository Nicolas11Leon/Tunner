import 'dart:typed_data';

import 'autotune_config_entity.dart';

abstract interface class IVocalAutoTuneWorker {
  bool get isClosed;
  Future<Float64List?> process({
    required Float64List samples,
    required double pitchHz,
    required int sampleRate,
    required AutoTuneConfigEntity config,
  });
  void dispose();
}
