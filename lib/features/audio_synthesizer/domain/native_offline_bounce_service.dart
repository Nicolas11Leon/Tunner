import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_offline_audio_bounce_port.dart';

/// Servicio de dominio para exportacion offline rapida (bounce) directamente
/// desde el grafo C11 sin interferir con la reproduccion en tiempo real.
class NativeOfflineBounceService {
  final IOfflineAudioBouncePort _port;

  const NativeOfflineBounceService(this._port);

  /// Renderiza un bloque offline de la mezcla maestra (`trackMask == 0`) o
  /// de un stem aislado (`trackMask = 1 << trackIndex`).
  int renderBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    int? frameCount,
    int trackMask = 0,
  }) {
    if (!_port.isNativeAvailable || _port.isDuplexRunning) {
      return _port.isDuplexRunning ? -4 : -1;
    }
    return _port.renderOfflineBlock(
      leftOut: leftOut,
      rightOut: rightOut,
      frameCount: frameCount,
      trackMask: trackMask,
    );
  }

  /// Exporta la mezcla maestra a un archivo WAV mas rapido que tiempo real.
  OfflineBounceResult bounceMasterToWav({
    required String wavPath,
    required Duration duration,
    int blockFrames = 0,
    WavSampleFormat format = WavSampleFormat.ieeeFloat32,
  }) {
    return _bounce(
      wavPath: wavPath,
      duration: duration,
      blockFrames: blockFrames,
      trackMask: 0,
      format: format,
    );
  }

  /// Exporta un stem individual (`trackIndex`) o combinacion de pistas a WAV
  /// mas rapido que tiempo real manteniendo exactamente los mismos FX y master.
  OfflineBounceResult bounceTrackStemToWav({
    required String wavPath,
    required int trackIndex,
    required Duration duration,
    int blockFrames = 0,
    WavSampleFormat format = WavSampleFormat.ieeeFloat32,
  }) {
    if (trackIndex < 0 || trackIndex >= 16) {
      return OfflineBounceResult(
        success: false,
        outputPath: wavPath,
        sampleRate: _port.sampleRate,
        totalFrames: 0,
        trackMask: 0,
        format: format,
        elapsed: Duration.zero,
        errorCode: -1,
      );
    }
    return _bounce(
      wavPath: wavPath,
      duration: duration,
      blockFrames: blockFrames,
      trackMask: 1 << trackIndex,
      format: format,
    );
  }

  OfflineBounceResult _bounce({
    required String wavPath,
    required Duration duration,
    required int blockFrames,
    required int trackMask,
    required WavSampleFormat format,
  }) {
    final sr = _port.sampleRate;
    final totalFrames = ((duration.inMicroseconds * sr) / 1000000.0).round();
    if (!_port.isNativeAvailable ||
        wavPath.isEmpty ||
        sr <= 0 ||
        totalFrames <= 0) {
      return OfflineBounceResult(
        success: false,
        outputPath: wavPath,
        sampleRate: sr,
        totalFrames: totalFrames,
        trackMask: trackMask,
        format: format,
        elapsed: Duration.zero,
        errorCode: -1,
      );
    }
    if (_port.isDuplexRunning) {
      return OfflineBounceResult(
        success: false,
        outputPath: wavPath,
        sampleRate: sr,
        totalFrames: totalFrames,
        trackMask: trackMask,
        format: format,
        elapsed: Duration.zero,
        errorCode: -4,
      );
    }

    final sw = Stopwatch()..start();
    final rc = _port.bounceToWav(
      wavPath: wavPath,
      totalFrames: totalFrames,
      blockFrames: blockFrames,
      trackMask: trackMask,
      format: format,
    );
    sw.stop();

    return OfflineBounceResult(
      success: rc == 0,
      outputPath: wavPath,
      sampleRate: sr,
      totalFrames: totalFrames,
      trackMask: trackMask,
      format: format,
      elapsed: sw.elapsed,
      errorCode: rc,
    );
  }
}
