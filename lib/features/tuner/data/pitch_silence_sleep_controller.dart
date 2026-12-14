import 'dart:isolate';
import 'dart:math' as math;

import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../domain/pitch_analysis_pipeline.dart';
import '../domain/tuner_dsp_constants.dart';

enum _SilenceAction { process, sleep, skip }

/// Evita transferir PCM al Isolate cuando ya se acumularon 2 s de silencio.
/// El tiempo se deriva del conteo de muestras, no del reloj de pared.
class PitchSilenceSleepController {
  static const String sleepCommand = '__tunner_dsp_silence_sleep__';

  int _quietDurationMicros = 0;
  bool _sleepRequested = false;

  bool dispatch(
    AudioPcmFrame frame,
    SendPort workerPort, {
    double digitalGain = 1.0,
  }) {
    final action = _evaluate(frame, digitalGain);
    if (action == _SilenceAction.sleep) workerPort.send(sleepCommand);
    return action == _SilenceAction.process;
  }

  void reset() {
    _quietDurationMicros = 0;
    _sleepRequested = false;
  }

  static bool handleWorkerMessage(
    Object? message,
    PitchAnalysisPipeline pipeline,
  ) {
    if (message != sleepCommand) return false;
    pipeline.resetForSilence();
    return true;
  }

  _SilenceAction _evaluate(AudioPcmFrame frame, double digitalGain) {
    final gainDb = digitalGain.isFinite && digitalGain > 0
        ? 20 * math.log(digitalGain) / math.ln10
        : 0.0;
    if (!frame.rmsDb.isFinite ||
        frame.rmsDb + gainDb >= TunerDspConstants.workerSilenceThresholdDbfs) {
      reset();
      return _SilenceAction.process;
    }

    final channels = frame.channels;
    final sampleRate = frame.sampleRate;
    if (channels <= 0 || sampleRate <= 0) {
      reset();
      return _SilenceAction.process;
    }

    final sampleFrames = frame.rawBytes.lengthInBytes ~/ (2 * channels);
    _quietDurationMicros +=
        (sampleFrames * Duration.microsecondsPerSecond / sampleRate).round();
    if (_quietDurationMicros <
        TunerDspConstants.workerSilenceSleepAfterMicros) {
      return _SilenceAction.process;
    }
    if (_sleepRequested) return _SilenceAction.skip;
    _sleepRequested = true;
    return _SilenceAction.sleep;
  }
}
