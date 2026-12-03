import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';

/// Helper de capa de datos para renderizar el mixdown WAV del timeline
/// y recortar segmentos PCM fuera del hilo principal mediante `Isolate.run`
/// (via [runInBackground]; en Flutter web se ejecuta en el mismo hilo).
///
/// Las constantes numericas del mezclador estan derivadas en
/// `DOC-PERF-2026-107`, seccion 4.5 (Derivacion de constantes del mixdown).
class TimelineMixdownIsolateHelper {
  static const int defaultExportSampleRate = 44100;

  /// Duracion minima del WAV exportado: 1000 ms. Evita emitir un archivo de
  /// longitud cero o de pocos frames ante timelines casi vacios y garantiza
  /// una cabecera WAV con al menos 1 s de datos reproducibles por cualquier
  /// reproductor.
  static const int minMixdownDurationMs = 1000;

  /// Duracion del clic de marcador para clips sin PCM: 0.05 s = 50 ms.
  /// A 44100 Hz son 2205 muestras y abarca 22 ciclos completos de 440 Hz
  /// (50 ms * 440 Hz = 22), lo que evita cortes de fase abruptos y deja el
  /// clic claramente audible pero por debajo del umbral de percepcion de
  /// "nota" (< 100 ms).
  static const double placeholderClickSeconds = 0.05;

  /// Frecuencia del clic: 440 Hz, el La4 estandar (A4 = 440 Hz, ISO 16).
  static const double placeholderClickFrequencyHz = 440.0;

  /// Amplitud pico del clic: 0.25 = 2^-2, es decir -12.04 dBFS
  /// (20*log10(0.25)). Deja 12 dB de margen para sumar hasta 4 clics
  /// coincidentes sin superar 1.0 antes del recorte duro.
  static const double placeholderClickPeakAmplitude = 0.25;

  /// Tope de ganancia por clip: 1.5 (+3.52 dB, 20*log10(1.5)). Permite un
  /// empuje de hasta +3.5 dB sobre ganancia unitaria (track.volume *
  /// clip.gain) sin habilitar amplificaciones extremas; el excedente se
  /// controla despues con el recorte duro a +/-1.
  static const double maxClipGain = 1.5;

  /// Limite de recorte duro: +/-1.0, rango normalizado de coma flotante que
  /// mapea a +/-32767 al cuantizar a PCM de 16 bits en [CanonicalWavCodec].
  static const double hardClipLimit = 1.0;

  const TimelineMixdownIsolateHelper._();

  /// Renderiza el mixdown WAV completo de [project] en un Isolate secundario.
  static Future<MediaExportResult> renderWavMixdownAsync({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
  }) {
    // Solo se envia al Isolate el PCM de los activos realmente referenciados
    // por clips de pistas audibles (no `assetsById` completo con rawBytes,
    // picos de forma de onda ni activos ajenos al timeline).
    final pcmByAssetId = collectReferencedPcm(project, assetsById);
    return runInBackground(
      () => renderWavMixdownFromPcm(
        project: project,
        pcmByAssetId: pcmByAssetId,
        fileName: fileName,
        sampleRate: sampleRate,
      ),
    );
  }

  /// Extrae el PCM de los activos referenciados por clips de pistas audibles.
  ///
  /// Los [Float64List] se referencian sin copiar en el hilo llamador; la unica
  /// copia ocurre al cruzar la frontera del Isolate y es proporcional al PCM
  /// realmente mezclado.
  static Map<String, Float64List> collectReferencedPcm(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
  ) {
    final pcm = <String, Float64List>{};
    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) continue;
      for (final clip in track.clips) {
        final samples = assetsById[clip.assetId]?.pcmSamples;
        if (samples != null && samples.isNotEmpty) {
          pcm[clip.assetId] = samples;
        }
      }
    }
    return pcm;
  }

  /// Recorta un buffer WAV desde [fromMs] en un Isolate secundario sin resintetizar el timeline.
  static Future<Uint8List> sliceWavFromMsAsync({
    required Uint8List wavBytes,
    required int fromMs,
  }) {
    if (fromMs <= 0) {
      return Future<Uint8List>.value(wavBytes);
    }
    return runInBackground(() {
      const codec = CanonicalWavCodec();
      final decoded = codec.tryDecode(wavBytes);
      if (decoded == null || decoded.samples.isEmpty) {
        return wavBytes;
      }
      final startSample = math.min(
        decoded.samples.length - 1,
        ((fromMs / 1000.0) * decoded.sampleRate).round().clamp(
          0,
          decoded.samples.length - 1,
        ),
      );
      final sliced = Float64List.sublistView(decoded.samples, startSample);
      return codec.encodeMono16Bit(sliced, sampleRate: decoded.sampleRate);
    });
  }

  /// Implementacion pura ejecutable dentro de un Isolate para mezclar pistas del timeline a WAV 16-bit.
  static MediaExportResult renderWavMixdownSync({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
  }) {
    return renderWavMixdownFromPcm(
      project: project,
      pcmByAssetId: collectReferencedPcm(project, assetsById),
      fileName: fileName,
      sampleRate: sampleRate,
    );
  }

  /// Nucleo puro del mezclador: opera solo sobre PCM por identificador de activo.
  static MediaExportResult renderWavMixdownFromPcm({
    required TimelineProjectEntity project,
    required Map<String, Float64List> pcmByAssetId,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
  }) {
    if (project.isEmpty) {
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message: 'La linea de tiempo esta vacia. Arrastra al menos un clip.',
      );
    }

    final totalMs = math.max(minMixdownDurationMs, project.totalDurationMs);
    final totalSamples = ((totalMs / 1000.0) * sampleRate).ceil();
    final mixBuffer = Float64List(totalSamples);

    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) {
        continue;
      }
      for (final clip in track.clips) {
        final src = pcmByAssetId[clip.assetId];
        final startSample = ((clip.startMs / 1000.0) * sampleRate).round();
        final clipGain = (track.volume * clip.gain).clamp(0.0, maxClipGain);

        if (src != null) {
          final maxLen = math.min(src.length, totalSamples - startSample);
          for (int i = 0; i < maxLen; i++) {
            final dstIdx = startSample + i;
            if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
              mixBuffer[dstIdx] += src[i] * clipGain;
            }
          }
        } else {
          final clickLen = math.min(
            (placeholderClickSeconds * sampleRate).round(),
            totalSamples - startSample,
          );
          for (int i = 0; i < clickLen; i++) {
            final env = 1.0 - (i / math.max(1, clickLen));
            final s = math.sin(
              2.0 * math.pi * placeholderClickFrequencyHz * (i / sampleRate),
            );
            final dstIdx = startSample + i;
            if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
              mixBuffer[dstIdx] +=
                  s * env * placeholderClickPeakAmplitude * clipGain;
            }
          }
        }
      }
    }

    for (int i = 0; i < mixBuffer.length; i++) {
      if (mixBuffer[i].abs() > hardClipLimit) {
        mixBuffer[i] = mixBuffer[i] > 0 ? hardClipLimit : -hardClipLimit;
      }
    }

    const codec = CanonicalWavCodec();
    final wavBytes = codec.encodeMono16Bit(mixBuffer, sampleRate: sampleRate);
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: wavBytes,
      message:
          'Mixdown WAV exportado (${(wavBytes.length / 1024).toStringAsFixed(1)} KB).',
    );
  }
}
