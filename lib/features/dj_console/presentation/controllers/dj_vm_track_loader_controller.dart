import 'dart:async';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../instrument/domain/procedural_instrument_synthesizer.dart';
import '../../../song_library/domain/song_decomposer_service.dart';
import '../../domain/dj_audio_processor.dart';
import '../../domain/dj_beatgrid.dart';
import '../../domain/dj_loop_region_port.dart';
import '../../domain/dj_track_analysis_cache.dart';
import '../../domain/dj_transition_sfx_synthesizer.dart';
import '../../domain/bpm_beat_tracker_engine.dart';
import '../../domain/dj_harmonic_camelot_engine.dart';
import 'dj_vm_context.dart';

class DjVmTrackLoaderController {
  final DjVmContext ctx;

  const DjVmTrackLoaderController(this.ctx);

  double loadTrackWithBeatTracking(
    String deckId, {
    required String title,
    required String artist,
    required Float32List audioSamples,
    int sampleRate = 44100,
  }) {
    ctx.isExplicitDemoMode = false;
    final estimatedBpm = BpmBeatTrackerEngine.estimateBpm(
      samples: audioSamples,
      sampleRate: sampleRate,
    );
    final estimatedKey = DjHarmonicCamelotEngine.estimateCamelotKeyFromSamples(
      audioSamples,
      sampleRate: sampleRate,
    );
    final spectralSummary =
        DjTransitionSfxSynthesizer.computeSpectralWaveformSummary(
          audioSamples,
          sampleRate: sampleRate,
        );
    if (deckId == 'A') {
      ctx.deckSamplesA = audioSamples;
      ctx.waveformA = spectralSummary;
    } else {
      ctx.deckSamplesB = audioSamples;
      ctx.waveformB = spectralSummary;
    }
    final durationMs = ((audioSamples.length / sampleRate) * 1000.0).round();
    ctx.orchestrator.loadTrack(
      deckId,
      title: title,
      artist: artist,
      bpm: estimatedBpm,
      durationMs: durationMs,
      camelotKey: estimatedKey.code,
    );
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      audioSamples,
      sampleRate: sampleRate,
    );
    unawaited(
      ctx.deckAudioPlayer.loadDeckTrack(
        deckId,
        wavBytes: wavBytes,
        title: title,
        bpm: estimatedBpm,
      ),
    );
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
    return estimatedBpm;
  }

  /// Versión asíncrona de [loadTrackWithBeatTracking] que ejecuta estimación de BPM,
  /// detección armónica Camelot, resumen espectral y codificación WAV en un Isolate secundario.
  /// Si es `false`, el analisis se ejecuta en el isolate principal. Util en
  /// pruebas de widgets (FakeAsync), donde `Isolate.run` no progresa.
  static bool runAnalysisInIsolate = true;

  Future<double> loadTrackWithBeatTrackingAsync(
    String deckId, {
    required String title,
    required String artist,
    required Float32List audioSamples,
    int sampleRate = 44100,
    double? explicitBpm,
    String? filePath,
    DjTrackAnalysisEntry? cached,
    int? loadGeneration,
  }) async {
    ctx.isExplicitDemoMode = false;
    ({
      double bpm,
      String? camelotCode,
      List<SpectralWaveformBucket> spectralSummary,
      Uint8List wavBytes,
    })
    analyze() {
      final estimatedBpm =
          cached?.bpm ??
          BpmBeatTrackerEngine.estimateBpm(
            samples: audioSamples,
            sampleRate: sampleRate,
          );
      final estimatedKey = cached == null
          ? DjHarmonicCamelotEngine.estimateCamelotKeyOrNull(
              audioSamples,
              sampleRate: sampleRate,
            )?.code
          : cached.camelotCode;
      final spectralSummary =
          (cached != null && cached.waveform.length != 96
              ? cached.waveform
              : null) ??
          DjTransitionSfxSynthesizer.computeSpectralWaveformSummary(
            audioSamples,
            sampleRate: sampleRate,
          );
      final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
        audioSamples,
        sampleRate: sampleRate,
      );
      return (
        bpm: estimatedBpm,
        camelotCode: estimatedKey,
        spectralSummary: spectralSummary,
        wavBytes: wavBytes,
      );
    }

    final analysis = runAnalysisInIsolate
        ? await Isolate.run(analyze)
        : analyze();

    if (ctx.isDisposed ||
        (loadGeneration != null &&
            loadGeneration !=
                (deckId == 'A'
                    ? ctx.deckLoadGenerationA
                    : ctx.deckLoadGenerationB))) {
      return analysis.bpm;
    }

    final resolvedBpm =
        cached?.bpm ??
        ((explicitBpm != null && explicitBpm > 0) ? explicitBpm : analysis.bpm);

    if (deckId == 'A') {
      ctx.deckSamplesA = audioSamples;
      ctx.waveformA = analysis.spectralSummary;
    } else {
      ctx.deckSamplesB = audioSamples;
      ctx.waveformB = analysis.spectralSummary;
    }
    final durationMs = ((audioSamples.length / sampleRate) * 1000.0).round();
    ctx.orchestrator.loadTrack(
      deckId,
      title: title,
      artist: artist,
      bpm: resolvedBpm,
      durationMs: durationMs,
      camelotKey: analysis.camelotCode ?? '8B',
      audioPath: filePath,
    );
    if (cached != null) {
      ctx.orchestrator.setBeatGrid(
        deckId,
        DjBeatGrid(bpm: cached.bpm, offsetMs: cached.offsetMs),
      );
    }
    if ((cached == null || cached.waveform.length == 96) &&
        filePath != null &&
        filePath.isNotEmpty) {
      unawaited(
        ctx.saveTrackAnalysis(
          filePath,
          DjTrackAnalysisEntry(
            bpm: resolvedBpm,
            offsetMs: cached?.offsetMs ?? 0,
            camelotCode: analysis.camelotCode,
            durationMs: durationMs,
            waveform: analysis.spectralSummary,
          ),
        ),
      );
    }
    if (filePath != null) ctx.restoreHotCues?.call(deckId);
    await ctx.deckAudioPlayer.loadDeckTrack(
      deckId,
      wavBytes: analysis.wavBytes,
      title: title,
      bpm: resolvedBpm,
    );
    if (!ctx.isDisposed) {
      ctx.syncAudioVolumes();
      ctx.notifyListeners();
    }
    return resolvedBpm;
  }

  /// Exporta y carga una obra completa o una particella instrumental individual
  /// ([InstrumentPartEntity]) directamente en el Deck [deckId] de la Consola de Beats.
  double loadSongPartToDeck(
    String deckId, {
    required SongPackage package,
    InstrumentPartEntity? part,
    int durationMs = 16000,
    bool includeBeatGroove = true,
  }) {
    final samples = part != null
        ? ctx.audioProcessor.synthesizeInstrumentPartTrack(
            package,
            part,
            deckId: deckId,
            durationMs: durationMs,
            includeBeatGroove: includeBeatGroove,
          )
        : ctx.audioProcessor.synthesizeSongPackageTrack(
            package,
            deckId: deckId,
            durationMs: durationMs,
          );

    final trackTitle = part != null
        ? '${package.title} — ${part.instrumentName}'
        : package.title;

    return loadTrackWithBeatTracking(
      deckId,
      title: trackTitle,
      artist: package.composer,
      audioSamples: samples,
    );
  }

  /// Carga una canción curada de la biblioteca oficial en la pletina especificada,
  /// sintetizando su partitura polifónica y extrayendo su cuadrícula de compás rítmico.
  void loadCuratedSong(String deckId, String songQuery) {
    final query = songQuery.toLowerCase();
    final curated = SongDecomposerService.getCuratedLibrary();
    final song = curated.firstWhere(
      (s) =>
          s.id.toLowerCase().contains(query) ||
          s.title.toLowerCase().contains(query),
      orElse: () => curated.first,
    );
    final samples = ctx.audioProcessor.synthesizeSongPackageTrack(
      song,
      deckId: deckId,
      durationMs: 16000,
    );
    loadTrackWithBeatTracking(
      deckId,
      title: song.title,
      artist: song.composer,
      audioSamples: samples,
    );
  }

  /// Carga una pista de preset o canción por nombre o identificador textual.
  void loadPresetTrack(String deckId, String trackName) {
    loadCuratedSong(deckId, trackName);
  }

  /// Carga directa de pista con metadatos de canal (Score, WAV, Mic) y síntesis espectral reactiva.
  void loadTrackSimple(
    String deckId, {
    required String title,
    required double bpm,
    String camelotKey = '8B',
    String artist = 'Estudio',
    bool reloadAudioPlayer = true,
  }) {
    ctx.isExplicitDemoMode = false;
    ctx.orchestrator.loadTrack(
      deckId,
      title: title,
      artist: artist,
      bpm: bpm,
      durationMs: 180000,
      camelotKey: camelotKey,
    );
    if (deckId == 'A') {
      ctx.waveformA = DjTransitionSfxSynthesizer.generateSyntheticTrackWaveform(
        bpm: bpm,
      );
    } else {
      ctx.waveformB = DjTransitionSfxSynthesizer.generateSyntheticTrackWaveform(
        bpm: bpm,
      );
    }
    if (reloadAudioPlayer) {
      unawaited(
        ctx.deckAudioPlayer.loadDeckTrack(deckId, title: title, bpm: bpm),
      );
    }
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  static String? _inferCompressedExtension(
    String? filePath,
    String? title,
    Uint8List? bytes,
  ) {
    for (final candidate in [filePath, title]) {
      if (candidate != null && candidate.contains('.')) {
        final ext = candidate.split('.').last.trim().toLowerCase();
        if (ext.isNotEmpty && ext != 'wav') return ext;
      }
    }
    if (bytes != null && bytes.length >= 4) {
      if ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
          (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0)) {
        return 'mp3';
      }
      if (bytes[0] == 0x66 &&
          bytes[1] == 0x4C &&
          bytes[2] == 0x61 &&
          bytes[3] == 0x43) {
        return 'flac';
      }
      if (bytes[0] == 0x4F &&
          bytes[1] == 0x67 &&
          bytes[2] == 0x67 &&
          bytes[3] == 0x53) {
        return 'ogg';
      }
    }
    return null;
  }

  static double _energy(double value) =>
      value.isFinite ? value.clamp(0.0, 1.0) : 0.0;

  /// Carga explícita de archivo local o buffer WAV en el motor de audio y orquestador.
  Future<void> loadDeckTrack({
    required String deckId,
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    String? artist,
    double? bpm,
  }) async {
    ctx.isExplicitDemoMode = false;
    final finalTitle =
        title ??
        (filePath != null ? filePath.split('/').last : 'Track $deckId');
    final isDeckA = deckId.toUpperCase() == 'A';
    final normalizedDeck = isDeckA ? 'A' : 'B';
    ctx.loopRollSnapshots.remove(normalizedDeck);
    ctx.nativeLoopRegions.remove(normalizedDeck);
    final player = ctx.deckAudioPlayer;
    if (player is IDjLoopRegionPlayer) {
      (player as IDjLoopRegionPlayer).setDeckLoopRegion(
        normalizedDeck,
        null,
        null,
      );
    }
    final generation = isDeckA
        ? ++ctx.deckLoadGenerationA
        : ++ctx.deckLoadGenerationB;
    final cached = filePath == null || filePath.isEmpty
        ? null
        : await ctx.loadTrackAnalysis(filePath);
    if (ctx.isDisposed ||
        generation !=
            (isDeckA ? ctx.deckLoadGenerationA : ctx.deckLoadGenerationB)) {
      return;
    }

    if (filePath != null &&
        filePath.isNotEmpty &&
        await ctx.deckAudioPlayer.supportsLocalFilePath(filePath)) {
      await ctx.deckAudioPlayer.loadDeckTrack(
        deckId,
        filePath: filePath,
        title: finalTitle,
        bpm: bpm,
      );
      final analysis = cached == null || cached.waveform.length == 96
          ? await ctx.deckAudioPlayer.analyzeLocalFile(filePath)
          : null;
      final isCurrentGeneration = isDeckA
          ? generation == ctx.deckLoadGenerationA
          : generation == ctx.deckLoadGenerationB;
      if (!isCurrentGeneration || ctx.isDisposed) return;

      final resolvedBpm = cached?.bpm ?? bpm ?? analysis?.bpm ?? 120.0;
      final durationMs =
          cached?.durationMs ?? analysis?.duration.inMilliseconds ?? 180000;
      final summary =
          (analysis == null ? cached?.waveform : null) ??
          [
            if (analysis != null)
              for (var i = 0; i + 2 < analysis.waveformBands.length; i += 3)
                SpectralWaveformBucket(
                  lowEnergy: _energy(analysis.waveformBands[i]),
                  midEnergy: _energy(analysis.waveformBands[i + 1]),
                  highEnergy: _energy(analysis.waveformBands[i + 2]),
                ),
          ];
      final key = cached?.camelotCode ?? analysis?.camelotCode;
      ctx.orchestrator.loadTrack(
        deckId,
        title: finalTitle,
        artist: artist ?? 'Archivo Local',
        bpm: resolvedBpm,
        durationMs: durationMs,
        camelotKey: key ?? '8B',
        audioPath: filePath,
      );
      if (cached != null) {
        ctx.orchestrator.setBeatGrid(
          deckId,
          DjBeatGrid(bpm: cached.bpm, offsetMs: cached.offsetMs),
        );
      }
      if (analysis != null) {
        unawaited(
          ctx.saveTrackAnalysis(
            filePath,
            DjTrackAnalysisEntry(
              bpm: resolvedBpm,
              offsetMs: cached?.offsetMs ?? 0,
              camelotCode: key,
              durationMs: durationMs,
              waveform: summary,
            ),
          ),
        );
      }
      ctx.restoreHotCues?.call(deckId);
      if (summary.isNotEmpty) {
        if (isDeckA) {
          ctx.waveformA = summary;
          ctx.deckSamplesA = null;
        } else {
          ctx.waveformB = summary;
          ctx.deckSamplesB = null;
        }
      }
      ctx.syncAudioVolumes();
      if (!ctx.isDisposed) ctx.notifyListeners();
      return;
    }

    Uint8List? bytes = wavBytes;
    if ((bytes == null || bytes.isEmpty) && filePath != null) {
      try {
        final normalizedRel = filePath.startsWith('/')
            ? filePath.substring(1)
            : filePath;
        bytes = await ctx.fileSystemRepository.readFile(normalizedRel);
      } catch (_) {}
      if (bytes == null || bytes.isEmpty) {
        try {
          final gateway = ctx.fileGateway;
          if (gateway is IStudioFileBytesReader) {
            bytes = await (gateway as IStudioFileBytesReader).readFileBytes(
              filePath,
            );
          }
        } catch (_) {}
      }
    }

    if (bytes != null && bytes.isNotEmpty) {
      var pcm = CanonicalWavCodec.decodeMonoFloat32OrEmpty(bytes);
      if (pcm.isEmpty) {
        final ext = _inferCompressedExtension(filePath, finalTitle, bytes);
        if (ext != null &&
            ctx.audioTranscoder.isSupportedCompressedExtension(ext)) {
          final targetSr = 44100;
          final transcodedWav = await ctx.audioTranscoder
              .transcodeToWav16BitPcm(
                bytes,
                fileExtension: ext,
                targetSampleRate: targetSr,
                channels: 2,
              );
          if (transcodedWav != null && transcodedWav.isNotEmpty) {
            bytes = transcodedWav;
            pcm = CanonicalWavCodec.decodeMonoFloat32OrEmpty(bytes);
          }
        }
      }
      if (pcm.isNotEmpty) {
        await loadTrackWithBeatTrackingAsync(
          deckId,
          title: finalTitle,
          artist: artist ?? 'Archivo Local',
          audioSamples: pcm,
          explicitBpm: bpm,
          filePath: filePath,
          cached: cached,
          loadGeneration: generation,
        );
        return;
      }
    }

    final finalBpm = bpm ?? 124.0;
    if ((filePath == null || filePath.isEmpty) &&
        (bytes == null || bytes.isEmpty)) {
      final fallbackSamples = DjAudioProcessor().synthesizePresetTrack(
        finalTitle,
        bpm: finalBpm,
        deckId: deckId,
        durationMs: 8000,
      );
      await loadTrackWithBeatTrackingAsync(
        deckId,
        title: finalTitle,
        artist: artist ?? 'Estudio',
        audioSamples: fallbackSamples,
        explicitBpm: finalBpm,
      );
      return;
    }

    await ctx.deckAudioPlayer.loadDeckTrack(
      deckId,
      filePath: filePath,
      wavBytes: bytes,
      title: finalTitle,
      bpm: finalBpm,
    );
    loadTrackSimple(
      deckId,
      title: finalTitle,
      bpm: finalBpm,
      artist: artist ?? 'Estudio',
      reloadAudioPlayer: false,
    );
    ctx.syncAudioVolumes();
  }
}
