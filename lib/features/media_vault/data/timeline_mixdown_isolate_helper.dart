import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/audio_resampler.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/offline_master_limiter.dart';
import '../../../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../../audio_synthesizer/data/soundfont_synthesizer_service.dart';
import '../../audio_synthesizer/domain/midi_smf_renderer.dart';
import '../../audio_synthesizer/domain/offline_score_wav_renderer.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../audio_synthesizer/domain/sf2/sf2_models.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';

/// Carga minima por activo referenciado enviada al Isolate de mixdown.
class MixdownAssetInput {
  final Float32List? pcmSamples;
  final int sampleRate;
  final MediaAssetKind kind;
  final Uint8List? rawBytes;

  const MixdownAssetInput({
    this.pcmSamples,
    required this.sampleRate,
    required this.kind,
    this.rawBytes,
  });
}

class _IsolateSoundFontDescriptor {
  final String? filePath;
  final Uint8List? bytes;
  final String? customLibraryPath;
  final Sf2SoundFont? pureSoundFont;
  final int activePatch;

  const _IsolateSoundFontDescriptor({
    this.filePath,
    this.bytes,
    this.customLibraryPath,
    this.pureSoundFont,
    this.activePatch = 0,
  });
}

/// Helper de capa de datos para renderizar el mixdown WAV del timeline
/// y recortar segmentos PCM fuera del hilo principal mediante `Isolate.run`
/// (via [runInBackground]; en Flutter web se ejecuta en el mismo hilo).
///
/// Las constantes numericas del mezclador estan derivadas en
/// `DOC-PERF-2026-107`, seccion 4.5 y `DOC-AUDIO-2026-A2-US-4-9`.
class TimelineMixdownIsolateHelper {
  static const int defaultExportSampleRate = 44100;
  static const String _defaultBundledSoundFontPath =
      'assets/soundfonts/TimGM6mb.sf2';

  /// Duracion minima del WAV exportado: 1000 ms. Evita emitir un archivo de
  /// longitud cero o de pocos frames ante timelines casi vacios y garantiza
  /// una cabecera WAV con al menos 1 s de datos reproducibles por cualquier
  /// reproductor.
  static const int minMixdownDurationMs = 1000;

  /// Duracion del clic de marcador para clips sin PCM ni MIDI: 0.05 s = 50 ms.
  /// A 44100 Hz son 2205 muestras y abarca 22 ciclos completos de 440 Hz
  /// (50 ms * 440 Hz = 22), lo que evita cortes de fase abruptos y deja el
  /// clic claramente audible pero por debajo del umbral de percepcion de
  /// "nota" (< 100 ms).
  static const double placeholderClickSeconds = 0.05;

  /// Frecuencia del clic: 440 Hz, el La4 estandar (A4 = 440 Hz, ISO 16).
  static const double placeholderClickFrequencyHz = 440.0;

  /// Amplitud pico del clic: 0.25 = 2^-2, es decir -12.04 dBFS
  /// (20*log10(0.25)). Deja 12 dB de margen para sumar hasta 4 clics
  /// coincidentes sin superar 1.0 antes del limitador maestro.
  static const double placeholderClickPeakAmplitude = 0.25;

  /// Tope de ganancia por clip: 1.5 (+3.52 dB, 20*log10(1.5)). Permite un
  /// empuje de hasta +3.5 dB sobre ganancia unitaria (track.volume *
  /// clip.gain) sin habilitar amplificaciones extremas; el excedente se
  /// controla despues con [OfflineMasterLimiter].
  static const double maxClipGain = 1.5;

  /// Limite superior normalizado para muestras de salida (+/-1.0).
  static const double hardClipLimit = 1.0;

  const TimelineMixdownIsolateHelper._();

  /// Renderiza el mixdown WAV completo de [project] en un Isolate secundario.
  static Future<MediaExportResult> renderWavMixdownAsync({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat sampleFormat = WavSampleFormat.pcm16,
    bool allowMissingAssetPlaceholder = true,
    void Function(double)? onProgress,
  }) async {
    final inputs = collectReferencedClipInputs(project, assetsById);
    final sf2Desc = _buildSoundFontDescriptor(soundFontService);
    final PolyphonicVoicePool? clonedPool = polyphonicPool?.cloneIsolated(
      sampleRate: sampleRate.toDouble(),
    );

    final progress = onProgress == null ? null : ReceivePort();
    final sendPort = progress?.sendPort;
    final subscription = progress?.listen((value) {
      if (value is double) onProgress?.call(value);
    });
    try {
      return await runInBackground(
        () => _renderWavMixdownFromInputsInWorker(
          project: project,
          inputsByAssetId: inputs,
          fileName: fileName,
          sampleRate: sampleRate,
          resampleQuality: resampleQuality,
          sf2Descriptor: sf2Desc,
          polyphonicPool: clonedPool,
          sampleFormat: sampleFormat,
          allowMissingAssetPlaceholder: allowMissingAssetPlaceholder,
          progressPort: sendPort,
        ),
      );
    } finally {
      await subscription?.cancel();
      progress?.close();
    }
  }

  /// Extrae el PCM de los activos referenciados por clips de pistas audibles.
  ///
  /// Los [Float64List] se referencian sin copiar en el hilo llamador; la unica
  /// copia ocurre al cruzar la frontera del Isolate y es proporcional al PCM
  /// realmente mezclado.
  static Map<String, Float32List> collectReferencedPcm(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
  ) {
    final pcm = <String, Float32List>{};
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

  /// Extrae PCM, frecuencia de muestreo y bytes MIDI/WAV unicamente de los
  /// activos referenciados por pistas audibles.
  static Map<String, MixdownAssetInput> collectReferencedClipInputs(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
  ) {
    final inputs = <String, MixdownAssetInput>{};
    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) continue;
      for (final clip in track.clips) {
        if (inputs.containsKey(clip.assetId)) continue;
        final asset = assetsById[clip.assetId];
        if (asset == null) continue;
        final hasPcm = asset.pcmSamples != null && asset.pcmSamples!.isNotEmpty;
        final isMidiRaw =
            asset.kind == MediaAssetKind.midiSequence &&
            MidiSmfRenderer.isSmfMidiBytes(asset.rawBytes);
        final needsRawBytes = !hasPcm || isMidiRaw;
        inputs[clip.assetId] = MixdownAssetInput(
          pcmSamples: asset.pcmSamples,
          sampleRate: asset.sampleRate > 0
              ? asset.sampleRate
              : defaultExportSampleRate,
          kind: asset.kind,
          rawBytes: needsRawBytes ? asset.rawBytes : null,
        );
      }
    }
    return inputs;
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
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    bool allowMissingAssetPlaceholder = true,
  }) {
    return _renderWavMixdownFromInputs(
      project: project,
      inputsByAssetId: collectReferencedClipInputs(project, assetsById),
      fileName: fileName,
      sampleRate: sampleRate,
      resampleQuality: resampleQuality,
      soundFontService: soundFontService,
      polyphonicPool: polyphonicPool,
      allowMissingAssetPlaceholder: allowMissingAssetPlaceholder,
    );
  }

  /// Nucleo puro del mezclador: opera solo sobre PCM por identificador de activo.
  static MediaExportResult renderWavMixdownFromPcm({
    required TimelineProjectEntity project,
    required Map<String, Float32List> pcmByAssetId,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
  }) {
    final inputs = <String, MixdownAssetInput>{
      for (final entry in pcmByAssetId.entries)
        entry.key: MixdownAssetInput(
          pcmSamples: entry.value,
          sampleRate: sampleRate,
          kind: MediaAssetKind.audioTrack,
        ),
    };
    return _renderWavMixdownFromInputs(
      project: project,
      inputsByAssetId: inputs,
      fileName: fileName,
      sampleRate: sampleRate,
      resampleQuality: resampleQuality,
    );
  }

  static _IsolateSoundFontDescriptor? _buildSoundFontDescriptor(
    ISoundFontSynthesizerService? service,
  ) {
    if (service == null) return null;
    if (service is SoundFontSynthesizerService) {
      if (service.isUsingNativeTinySoundFont) {
        return _IsolateSoundFontDescriptor(
          filePath: service.nativeSourceFilePath,
          bytes: service.nativeSourceBytes,
          customLibraryPath: service.nativeCustomLibraryPath,
          activePatch: service.activePatch,
        );
      }
      if (service.activeSoundFont.sampleHeaders.isNotEmpty) {
        return _IsolateSoundFontDescriptor(
          pureSoundFont: service.activeSoundFont,
          activePatch: service.activePatch,
        );
      }
    }
    return null;
  }

  static MediaExportResult _renderWavMixdownFromInputsInWorker({
    required TimelineProjectEntity project,
    required Map<String, MixdownAssetInput> inputsByAssetId,
    required String fileName,
    required int sampleRate,
    required ResampleQuality resampleQuality,
    _IsolateSoundFontDescriptor? sf2Descriptor,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat sampleFormat = WavSampleFormat.pcm16,
    bool allowMissingAssetPlaceholder = true,
    SendPort? progressPort,
  }) {
    final bool hasMidiClip = inputsByAssetId.values.any(
      (input) =>
          input.kind == MediaAssetKind.midiSequence &&
          MidiSmfRenderer.isSmfMidiBytes(input.rawBytes),
    );

    SoundFontSynthesizerService? ownedSf2;
    try {
      if (sf2Descriptor != null) {
        if (sf2Descriptor.bytes != null && sf2Descriptor.bytes!.isNotEmpty) {
          ownedSf2 = SoundFontSynthesizerService.fromSoundFontBytes(
            sf2Descriptor.bytes!,
            sampleRate: sampleRate,
            customLibraryPath: sf2Descriptor.customLibraryPath,
          );
        } else if (sf2Descriptor.filePath != null &&
            sf2Descriptor.filePath!.isNotEmpty) {
          ownedSf2 = SoundFontSynthesizerService.fromSoundFontFile(
            sf2Descriptor.filePath!,
            sampleRate: sampleRate,
            customLibraryPath: sf2Descriptor.customLibraryPath,
          );
        } else if (sf2Descriptor.pureSoundFont != null) {
          ownedSf2 = SoundFontSynthesizerService(
            initialBank: sf2Descriptor.pureSoundFont,
          )..selectPatch(sf2Descriptor.activePatch);
        }
      } else if (hasMidiClip) {
        final bundledSf2 = File(_defaultBundledSoundFontPath);
        if (bundledSf2.existsSync()) {
          try {
            ownedSf2 = SoundFontSynthesizerService.fromSoundFontFile(
              bundledSf2.path,
              sampleRate: sampleRate,
            );
          } catch (_) {
            ownedSf2 = null;
          }
        }
      }

      return _renderWavMixdownFromInputs(
        project: project,
        inputsByAssetId: inputsByAssetId,
        fileName: fileName,
        sampleRate: sampleRate,
        resampleQuality: resampleQuality,
        soundFontService: ownedSf2,
        polyphonicPool: polyphonicPool,
        sampleFormat: sampleFormat,
        allowMissingAssetPlaceholder: allowMissingAssetPlaceholder,
        progressPort: progressPort,
      );
    } finally {
      ownedSf2?.dispose();
    }
  }

  static MediaExportResult _renderWavMixdownFromInputs({
    required TimelineProjectEntity project,
    required Map<String, MixdownAssetInput> inputsByAssetId,
    required String fileName,
    required int sampleRate,
    required ResampleQuality resampleQuality,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat sampleFormat = WavSampleFormat.pcm16,
    bool allowMissingAssetPlaceholder = true,
    SendPort? progressPort,
  }) {
    if (project.isEmpty) {
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message: 'La linea de tiempo esta vacia. Arrastra al menos un clip.',
      );
    }

    final int targetRate = sampleRate > 0
        ? sampleRate
        : defaultExportSampleRate;
    final totalMs = math.max(minMixdownDurationMs, project.totalDurationMs);
    final totalSamples = ((totalMs / 1000.0) * targetRate).ceil();
    final mixBuffer = Float64List(totalSamples);

    const codec = CanonicalWavCodec();
    const midiRenderer = MidiSmfRenderer();
    final resampledCache = <String, Float32List>{};

    Float32List? resolveAssetAudioAtTargetRate(String assetId) {
      if (resampledCache.containsKey(assetId)) {
        return resampledCache[assetId];
      }
      final input = inputsByAssetId[assetId];
      if (input == null) return null;

      // 1. Secuencia MIDI SMF con bytes reales -> sintetizar con instrumentos reales
      if (input.kind == MediaAssetKind.midiSequence &&
          MidiSmfRenderer.isSmfMidiBytes(input.rawBytes) &&
          (input.pcmSamples == null || input.pcmSamples!.isEmpty)) {
        final StereoRenderBuffer midiStereo = midiRenderer.renderMidiToStereo(
          midiBytes: input.rawBytes!,
          sampleRate: targetRate,
          fallbackBpm: project.masterBpm,
          soundFontService: soundFontService,
          polyphonicPool: polyphonicPool,
        );
        final int frames = midiStereo.frameCount;
        final mono = Float32List(frames);
        for (int i = 0; i < frames; i++) {
          mono[i] = 0.5 * (midiStereo.left[i] + midiStereo.right[i]);
        }
        resampledCache[assetId] = mono;
        return mono;
      }

      // 2. PCM ya presente en memoria -> remuestrear desde input.sampleRate -> targetRate
      if (input.pcmSamples != null && input.pcmSamples!.isNotEmpty) {
        final Float32List resampled = input.sampleRate == targetRate
            ? input.pcmSamples!
            : Float32List.fromList(
                AudioResampler.resample(
                  input.pcmSamples!,
                  sourceRate: input.sampleRate,
                  targetRate: targetRate,
                  quality: resampleQuality,
                ),
              );
        resampledCache[assetId] = resampled;
        return resampled;
      }

      // 3. Archivo WAV en rawBytes sin decodificar -> decodificar y remuestrear
      if (input.rawBytes != null && input.rawBytes!.length >= 44) {
        final decoded = codec.tryDecode(input.rawBytes!);
        if (decoded != null && decoded.samples.isNotEmpty) {
          final Float32List resampled = decoded.sampleRate == targetRate
              ? Float32List.fromList(decoded.samples)
              : Float32List.fromList(
                  AudioResampler.resample(
                    decoded.samples,
                    sourceRate: decoded.sampleRate,
                    targetRate: targetRate,
                    quality: resampleQuality,
                  ),
                );
          resampledCache[assetId] = resampled;
          return resampled;
        }
      }

      return null;
    }

    if (!allowMissingAssetPlaceholder) {
      final missingAssetIds = <String>{};
      for (final track in project.tracks) {
        if (!project.isTrackAudible(track)) continue;
        for (final clip in track.clips) {
          final src = resolveAssetAudioAtTargetRate(clip.assetId);
          if (src == null || src.isEmpty) {
            missingAssetIds.add(clip.assetId);
          }
        }
      }
      if (missingAssetIds.isNotEmpty) {
        return MediaExportResult(
          success: false,
          fileName: fileName,
          bytes: Uint8List(0),
          message:
              'Recursos de audio ausentes para mezcla final: ${missingAssetIds.join(', ')}',
        );
      }
    }

    final totalClips = project.tracks
        .where(project.isTrackAudible)
        .fold<int>(0, (count, track) => count + track.clips.length);
    var completedClips = 0;
    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) {
        continue;
      }
      for (final clip in track.clips) {
        try {
          final src = resolveAssetAudioAtTargetRate(clip.assetId);
          final startSample = ((clip.startMs / 1000.0) * targetRate).round();
          final magnitude = (track.volume * clip.gain).clamp(0.0, maxClipGain);
          final clipGain = clip.polarityInverted ? -magnitude : magnitude;
          final fades = clip.fades;
          final msPerSample = 1000.0 / targetRate;

          if (src != null && src.isNotEmpty) {
            final int srcTrimStart = ((clip.trimStartMs / 1000.0) * targetRate)
                .round()
                .clamp(0, src.length);
            final int srcTrimEnd = clip.trimEndMs != null
                ? ((clip.trimEndMs! / 1000.0) * targetRate).round().clamp(
                    srcTrimStart,
                    src.length,
                  )
                : src.length;
            final int availableTrimmed = srcTrimEnd - srcTrimStart;
            if (availableTrimmed <= 0) continue;

            final int clipMaxSamples = clip.durationMs > 0
                ? ((clip.durationMs / 1000.0) * targetRate).round()
                : availableTrimmed;
            final int playableLen = math.min(availableTrimmed, clipMaxSamples);
            final int maxLen = math.min(
              playableLen,
              totalSamples - startSample,
            );

            for (int i = 0; i < maxLen; i++) {
              final dstIdx = startSample + i;
              if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
                final envelope = fades.isActive
                    ? fades.gainAt(i * msPerSample, clip.durationMs.toDouble())
                    : 1.0;
                mixBuffer[dstIdx] +=
                    src[srcTrimStart + i] * clipGain * envelope;
              }
            }
          } else {
            final clickLen = math.min(
              (placeholderClickSeconds * targetRate).round(),
              totalSamples - startSample,
            );
            for (int i = 0; i < clickLen; i++) {
              final env = 1.0 - (i / math.max(1, clickLen));
              final s = math.sin(
                2.0 * math.pi * placeholderClickFrequencyHz * (i / targetRate),
              );
              final dstIdx = startSample + i;
              if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
                mixBuffer[dstIdx] +=
                    s *
                    env *
                    placeholderClickPeakAmplitude *
                    clipGain *
                    (fades.isActive
                        ? fades.gainAt(i * msPerSample, clickLen * msPerSample)
                        : 1.0);
              }
            }
          }
        } finally {
          completedClips++;
          if (totalClips > 0) progressPort?.send(completedClips / totalClips);
        }
      }
    }

    // Limitador maestro de fase cero en lugar de recorte duro.
    OfflineMasterLimiter.processMonoInPlace(mixBuffer, sampleRate: targetRate);

    final wavBytes = CanonicalWavCodec.encodeMono(
      mixBuffer,
      sampleRate: targetRate,
      format: sampleFormat,
    );
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: wavBytes,
      message:
          'Mixdown WAV exportado (${(wavBytes.length / 1024).toStringAsFixed(1)} KB).',
    );
  }
}
