import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/logging/domain/i_studio_logger.dart';
import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../domain/dj_cue_preview_port.dart';

typedef DjCuePreviewEngineFactory =
    IDjCuePreviewEngine Function({required int sampleRate});

/// Owns the short-lived playback engine for samples routed to the Cue device.
class DjCuePreviewPlayer implements IDjCuePreviewPlayer {
  static const int maxPreviewDurationMs = 10000;

  final String? Function() _cueOutputDeviceId;
  final DjCuePreviewEngineFactory _engineFactory;
  final IStudioLogger _logger;
  IDjCuePreviewEngine? _activeEngine;
  Timer? _stopTimer;

  DjCuePreviewPlayer({
    required String? Function() cueOutputDeviceId,
    DjCuePreviewEngineFactory? engineFactory,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _cueOutputDeviceId = cueOutputDeviceId,
       _engineFactory = engineFactory ?? _createNativeEngine,
       _logger = logger;

  static IDjCuePreviewEngine _createNativeEngine({required int sampleRate}) =>
      _NativeDjCuePreviewEngine(sampleRate: sampleRate);

  @override
  Future<bool> previewCueTrack(
    Float32List samples, {
    required int sampleRate,
  }) async {
    stopCuePreview();
    if (samples.isEmpty || sampleRate <= 0) return false;

    final outputId = _cueOutputDeviceId();
    if (outputId == null || outputId.isEmpty) return false;

    IDjCuePreviewEngine? engine;
    try {
      engine = _engineFactory(sampleRate: sampleRate);
      if (!engine.isAvailable ||
          !engine.hasMiniaudio ||
          !engine.playbackDeviceIds.contains(outputId)) {
        engine.dispose();
        return false;
      }
      if (engine.selectOutputDevice(outputId) < 0) {
        engine.dispose();
        return false;
      }

      final frameLimit = math.max(
        1,
        sampleRate * maxPreviewDurationMs ~/ Duration.millisecondsPerSecond,
      );
      final frameCount = math.min(samples.length, frameLimit);
      final preview = Float32List.sublistView(samples, 0, frameCount);
      if (engine.playSample(preview, sampleRate: sampleRate) < 0 ||
          engine.startPlayback() < 0) {
        engine.dispose();
        return false;
      }

      _activeEngine = engine;
      final durationMs =
          (frameCount * Duration.millisecondsPerSecond / sampleRate).ceil();
      _stopTimer = Timer(Duration(milliseconds: durationMs), stopCuePreview);
      return true;
    } catch (error, stackTrace) {
      engine?.dispose();
      _logger.warning(
        'DjCuePreviewPlayer',
        'No se pudo iniciar la preescucha por Cue.',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  @override
  void stopCuePreview() {
    _stopTimer?.cancel();
    _stopTimer = null;
    final engine = _activeEngine;
    _activeEngine = null;
    if (engine == null) return;
    engine.stopPlayback();
    engine.dispose();
  }
}

class _NativeDjCuePreviewEngine implements IDjCuePreviewEngine {
  final NativeAudioEngineFfi _engine;

  _NativeDjCuePreviewEngine({required int sampleRate})
    : _engine = NativeAudioEngineFfi(sampleRate: sampleRate, blockSize: 256);

  @override
  bool get isAvailable => _engine.isNativeAvailable;

  @override
  bool get hasMiniaudio => _engine.hasMiniaudio;

  @override
  Set<String> get playbackDeviceIds => _engine
      .listPlaybackDevices()
      .map((device) => device.id)
      .where((id) => id != 'default_output' && id != 'cue_headphones')
      .toSet();

  @override
  int selectOutputDevice(String deviceId) =>
      _engine.selectOutputDevice(deviceId);

  @override
  int playSample(Float32List samples, {required int sampleRate}) =>
      _engine.playPcmClip(
        left: samples,
        sourceSampleRate: sampleRate,
        category: TunnerClipCategory.channel,
      );

  @override
  int startPlayback() => _engine.startPlayback();

  @override
  void stopPlayback() => _engine.stopDuplex();

  @override
  void dispose() => _engine.dispose();
}
