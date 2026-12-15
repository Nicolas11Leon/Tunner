import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/audio_resampler.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../../core/logging/infrastructure/studio_stderr_logger.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../audio_synthesizer/domain/midi_smf_renderer.dart';
import '../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../../audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../../dj_console/domain/bpm_beat_tracker_engine.dart';
import '../../dj_console/domain/dj_harmonic_camelot_engine.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../universal_importer/data/universal_score_importer_service.dart';
import '../../universal_importer/domain/canonical_abc_exporter.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';
import '../../universal_importer/domain/canonical_musicxml_exporter.dart';
import '../domain/i_media_io_port.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'vault_audio_encoder.dart';
import 'vault_timeline_audio_exporter.dart';

/// Unified 100% offline Import/Export orchestrator for the Multimedia Vault.
/// Supports WAV PCM, MIDI, MusicXML, MXL, ABC, PDF, CUE sheets, and
/// `.tunner.json` portable project bundles.
class UniversalMediaIoService
    implements IMediaIoService, IProgressMediaIoService {
  static const int defaultExportSampleRate = 44100;

  static const int cueFramesPerSecond = 75;

  final VaultAudioEncoder _audioEncoder;
  VaultTimelineAudioExporter get _exporter => VaultTimelineAudioExporter(
    encoder: _audioEncoder,
    resampleQuality: _resampleQuality,
    soundFontService: _soundFontService,
    sampleRate: defaultExportSampleRate,
  );
  final CanonicalWavCodec _wavCodec;
  final UniversalScoreImporterService _scoreImporter;
  final IAudioTranscoderPort _audioTranscoder;
  final ISoundFontSynthesizerService? _soundFontService;
  final ResampleQuality _resampleQuality;
  final IStudioLogger _logger;
  final bool runInIsolate;

  const UniversalMediaIoService({
    VaultAudioEncoder audioEncoder = const VaultAudioEncoder(),
    CanonicalWavCodec wavCodec = const CanonicalWavCodec(),
    UniversalScoreImporterService scoreImporter =
        const UniversalScoreImporterService(),
    IAudioTranscoderPort audioTranscoder = const NoOpAudioTranscoderPort(),
    ISoundFontSynthesizerService? soundFontService,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    IStudioLogger logger = StudioStderrLogger.instance,
    this.runInIsolate = true,
  }) : _audioEncoder = audioEncoder,
       _wavCodec = wavCodec,
       _scoreImporter = scoreImporter,
       _audioTranscoder = audioTranscoder,
       _soundFontService = soundFontService,
       _resampleQuality = resampleQuality,
       _logger = logger;

  @override
  Future<MediaImportResult> importBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      return const MediaImportResult(
        success: false,
        message: 'El archivo esta vacio.',
      );
    }

    final lower = fileName.toLowerCase();
    final ext = lower.contains('.') ? lower.split('.').last : '';
    final baseTitle = _stripExtension(fileName);
    final now = DateTime.now().toUtc();

    if (lower.endsWith('.tunner.json') || ext == 'json') {
      return _importTunnerJson(fileName, bytes);
    }

    if (ext == 'wav' || _audioTranscoder.isSupportedCompressedExtension(ext)) {
      Uint8List wavBytes = bytes;
      if (ext != 'wav') {
        final transcoded = await _audioTranscoder.transcodeToWav16BitPcm(
          bytes,
          fileExtension: ext,
        );
        if (transcoded == null || transcoded.isEmpty) {
          return MediaImportResult(
            success: false,
            message: 'No se pudo decodificar el archivo .$ext a PCM.',
          );
        }
        wavBytes = transcoded;
      }

      final wavCodec = _wavCodec;
      MediaImportResult computeImport() {
        final decoded = wavCodec.tryDecode(wavBytes);
        if (decoded == null) {
          return const MediaImportResult(
            success: false,
            message:
                'Encabezado WAV invalido o formato PCM no soportado (requiere PCM 16/24-bit o IEEE Float 32-bit).',
          );
        }
        final peaks = wavCodec.extractPeaks(decoded.samples);
        final float32Samples = Float32List.fromList(decoded.samples);
        final double estimatedBpm = decoded.samples.length >= 2048
            ? BpmBeatTrackerEngine.estimateBpm(
                samples: float32Samples,
                sampleRate: decoded.sampleRate,
              ).clamp(40.0, 240.0)
            : 120.0;
        final String estimatedCamelot = decoded.samples.length >= 512
            ? DjHarmonicCamelotEngine.estimateCamelotKeyFromSamples(
                float32Samples,
                sampleRate: decoded.sampleRate,
              ).code
            : '8A';
        final asset = MediaAssetEntity(
          id: 'asset_${now.microsecondsSinceEpoch}',
          title: baseTitle,
          fileName: fileName,
          extensionName: ext,
          kind: MediaAssetKind.audioTrack,
          durationMs: (decoded.durationSeconds * 1000.0).round(),
          bpm: estimatedBpm,
          camelotKey: estimatedCamelot,
          sampleRate: decoded.sampleRate,
          tags: <String>[ext, ext == 'wav' ? 'lossless' : 'audio'],
          createdAt: now,
          pcmSamples: float32Samples,
          rawBytes: wavBytes,
          waveformPeaks: peaks,
        );
        final durationMs = (decoded.durationSeconds * 1000.0).round();
        return MediaImportResult(
          success: true,
          importedAssets: <MediaAssetEntity>[asset],
          message: 'Audio ${ext.toUpperCase()} importado ($durationMs ms).',
        );
      }

      return runInIsolate ? await Isolate.run(computeImport) : computeImport();
    }

    if (_isScoreOrMidiExtension(ext)) {
      if (_scoreImporter.canParse(fileName, bytes)) {
        try {
          final parsed = await _scoreImporter.parseScoreData(
            bytes: bytes,
            fileName: fileName,
          );
          final kind = (ext == 'mid' || ext == 'midi')
              ? MediaAssetKind.midiSequence
              : MediaAssetKind.sheetMusic;
          int durationMs = TimelineProjectEntity.defaultNonAudioClipDurationMs;
          if (kind == MediaAssetKind.midiSequence &&
              MidiSmfRenderer.isSmfMidiBytes(bytes)) {
            final extracted = MidiSmfRenderer.extractMidiEvents(bytes);
            if (extracted.events.isNotEmpty) {
              durationMs = (extracted.durationSeconds * 1000.0).round().clamp(
                250,
                600000,
              );
            }
          }
          final asset = MediaAssetEntity(
            id: 'asset_${now.microsecondsSinceEpoch}',
            title: parsed.package.title.isNotEmpty
                ? parsed.package.title
                : baseTitle,
            fileName: fileName,
            extensionName: ext,
            kind: kind,
            durationMs: durationMs,
            bpm: parsed.package.defaultBpm > 0
                ? parsed.package.defaultBpm.toDouble()
                : 120.0,
            tags: <String>[ext, 'score'],
            createdAt: now,
            rawBytes: bytes,
          );
          return MediaImportResult(
            success: true,
            importedAssets: <MediaAssetEntity>[asset],
            message: 'Partitura/MIDI "${asset.title}" importada correctamente.',
          );
        } catch (e, st) {
          // Fallback to raw asset registration if score parser rejects malformed tags.
          _logger.warning(
            'UniversalMediaIoService',
            'Parser de partitura rechazo "$fileName", registrando como activo raw: $e',
            error: e,
            stackTrace: st,
          );
        }
      }

      final kind = (ext == 'mid' || ext == 'midi')
          ? MediaAssetKind.midiSequence
          : MediaAssetKind.sheetMusic;
      final fallbackAsset = MediaAssetEntity(
        id: 'asset_${now.microsecondsSinceEpoch}',
        title: baseTitle,
        fileName: fileName,
        extensionName: ext,
        kind: kind,
        durationMs: TimelineProjectEntity.defaultNonAudioClipDurationMs,
        tags: <String>[ext],
        createdAt: now,
        rawBytes: bytes,
      );
      return MediaImportResult(
        success: true,
        importedAssets: <MediaAssetEntity>[fallbackAsset],
        message: 'Archivo "$fileName" registrado en la Boveda Multimedia.',
      );
    }

    return MediaImportResult(
      success: false,
      message:
          'Formato ".$ext" no soportado. Usa WAV, MIDI, MusicXML, MXL, ABC, PDF o JSON.',
    );
  }

  @override
  Future<MediaImportResult> importAudioStream({
    required String fileName,
    required Stream<List<int>> chunks,
    required String storageRelativePath,
    required IStudioWorkspaceFileStreamRepository storage,
  }) async {
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    if (ext != 'wav' && ext != 'flac') {
      return MediaImportResult(
        success: false,
        message:
            'El stream file-backed admite WAV y FLAC; .$ext usa el fallback por bytes.',
      );
    }
    final now = DateTime.now().toUtc();
    final id = storageRelativePath
        .split('/')
        .last
        .replaceAll(RegExp(r'\.[^.]+$'), '');
    try {
      await storage.saveStream(
        relativePath: storageRelativePath,
        chunks: chunks,
      );
      final absolutePath = await storage.resolveExistingFilePath(
        storageRelativePath,
      );
      final analysis = await analyzeLocalFileTempoInBackground(absolutePath);
      if (analysis == null || analysis.durationFrames == 0) {
        await storage.removeFile(storageRelativePath);
        return const MediaImportResult(
          success: false,
          message: 'No se pudo analizar el archivo de audio seleccionado.',
        );
      }
      final peaks = <double>[];
      for (var i = 0; i < analysis.waveformSummary.length; i += 3) {
        peaks.add(
          math
              .max(
                analysis.waveformSummary[i],
                math.max(
                  analysis.waveformSummary[i + 1],
                  analysis.waveformSummary[i + 2],
                ),
              )
              .toDouble(),
        );
      }
      final asset = MediaAssetEntity(
        id: id,
        title: _stripExtension(fileName),
        fileName: fileName,
        extensionName: ext,
        kind: MediaAssetKind.audioTrack,
        durationMs: analysis.duration.inMilliseconds,
        bpm: analysis.bpm?.clamp(40.0, 240.0).toDouble() ?? 120.0,
        sampleRate: analysis.sampleRate,
        tags: <String>[ext, 'audio', 'file-backed'],
        createdAt: now,
        storageRelativePath: storageRelativePath,
        waveformPeaks: peaks,
      );
      return MediaImportResult(
        success: true,
        importedAssets: <MediaAssetEntity>[asset],
        message:
            'Audio ${ext.toUpperCase()} importado por streaming (${asset.durationMs} ms).',
      );
    } catch (error, stackTrace) {
      try {
        await storage.removeFile(storageRelativePath);
      } catch (_) {
        // Preserve the original failure; storage implementations clean partials.
      }
      _logger.warning(
        'UniversalMediaIoService',
        'Falló la importación file-backed de "$fileName": $error',
        error: error,
        stackTrace: stackTrace,
      );
      return MediaImportResult(
        success: false,
        message: 'No se pudo importar "$fileName" desde el workspace local.',
      );
    }
  }

  @override
  Future<MediaExportResult> exportTimeline({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required MediaExportFormat format,
  }) async {
    final safeBase = project.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final baseName = safeBase.isEmpty ? 'tunner_project' : safeBase;

    switch (format) {
      case MediaExportFormat.wavMixdown:
      case MediaExportFormat.wav24Mixdown:
      case MediaExportFormat.flacMixdown:
      case MediaExportFormat.mp3Mixdown:
        return _exporter.export(project, assetsById, format, baseName);
      case MediaExportFormat.cueSheet:
        return _exportCueSheet(project, assetsById, '$baseName.cue');
      case MediaExportFormat.tunnerBundleJson:
        return _exportBundleJson(project, assetsById, '$baseName.tunner.json');
      case MediaExportFormat.midi:
        return _exportSimpleMidi(project, assetsById, '$baseName.mid');
      case MediaExportFormat.musicXml:
        return _exportMusicXml(project, assetsById, '$baseName.musicxml');
      case MediaExportFormat.abcNotation:
        return _exportAbc(project, assetsById, '$baseName.abc');
    }
  }

  @override
  Future<MediaExportResult> exportTimelineWithProgress({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required MediaExportFormat format,
    required void Function(double) onProgress,
  }) {
    if (format.isAudioMixdown) {
      final safeBase = project.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      return _exporter.export(
        project,
        assetsById,
        format,
        safeBase.isEmpty ? 'tunner_project' : safeBase,
        onProgress,
      );
    }
    return exportTimeline(
      project: project,
      assetsById: assetsById,
      format: format,
    );
  }

  MediaExportResult _exportCueSheet(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
    String fileName,
  ) {
    final clips = <_TrackClipPair>[];
    for (final track in project.tracks) {
      for (final clip in track.clips) {
        clips.add(_TrackClipPair(track.name, clip));
      }
    }
    clips.sort((a, b) => a.clip.startMs.compareTo(b.clip.startMs));

    if (clips.isEmpty) {
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message:
            'No hay clips en la linea de tiempo para generar el archivo CUE.',
      );
    }

    final sb = StringBuffer()
      ..writeln('TITLE "${project.title}"')
      ..writeln('REM BPM ${project.masterBpm.toStringAsFixed(1)}')
      ..writeln('FILE "${fileName.replaceAll('.cue', '.wav')}" WAVE');

    for (int i = 0; i < clips.length; i++) {
      final entry = clips[i];
      final asset = assetsById[entry.clip.assetId];
      final trackNum = (i + 1).toString().padLeft(2, '0');
      final indexTime = _formatCueTimestamp(entry.clip.startMs);
      sb
        ..writeln('  TRACK $trackNum AUDIO')
        ..writeln('    TITLE "${entry.clip.label}"')
        ..writeln('    PERFORMER "Tunner (${entry.trackName})"')
        ..writeln('    REM CAMELOT ${asset?.camelotKey ?? '8A'}')
        ..writeln('    INDEX 01 $indexTime');
    }

    final bytes = Uint8List.fromList(utf8.encode(sb.toString()));
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: bytes,
      message: 'Setlist CUE exportado con ${clips.length} marcadores.',
    );
  }

  MediaExportResult _exportBundleJson(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
    String fileName,
  ) {
    final payload = <String, dynamic>{
      'format': 'tunner_multimedia_bundle',
      'version': '1.0',
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'timeline': project.toJson(),
      'assets': assetsById.values
          .map((a) => a.toMetadataJson(includeRawBytes: true))
          .toList(growable: false),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: bytes,
      message: 'Proyecto Tunner JSON exportado (${assetsById.length} activos).',
    );
  }

  Future<HierarchicalScore> _buildScoreFromTimeline(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
  ) async {
    final extractedMeasures = <MeasureEntity>[];
    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) continue;
      for (final clip in track.clips) {
        final asset = assetsById[clip.assetId];
        if (asset?.rawBytes != null &&
            _scoreImporter.canParse(asset!.fileName, asset.rawBytes!)) {
          try {
            final parsed = await _scoreImporter.parseScoreData(
              bytes: asset.rawBytes!,
              fileName: asset.fileName,
            );
            if (parsed.package.score.measures.isNotEmpty) {
              extractedMeasures.addAll(parsed.package.score.measures);
              continue;
            }
          } catch (_) {
            // Fallback a eventos sintetizados desde metadatos del clip.
          }
        }

        // Si el clip es de audio o no tiene partitura parseable, generar nota musical
        // acorde a su clave Camelot y duracion en el timeline.
        final camelot = DjHarmonicCamelotEngine.findByCode(
          asset?.camelotKey ?? '8A',
        );
        const noteNames = <String>[
          'C4',
          'C#4',
          'D4',
          'Eb4',
          'E4',
          'F4',
          'F#4',
          'G4',
          'Ab4',
          'A4',
          'Bb4',
          'B4',
        ];
        final noteName = noteNames[camelot.rootPitchClass % noteNames.length];
        extractedMeasures.add(
          MeasureEntity(
            index: extractedMeasures.length,
            timeSignature: TimeSignature.commonTime44,
            notes: <HierarchicalNote>[
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: TimeSignature.commonTime44.totalTicks,
                noteName: noteName,
              ),
            ],
          ),
        );
      }
    }

    if (extractedMeasures.isEmpty) {
      extractedMeasures.add(
        MeasureEntity(
          index: 0,
          timeSignature: TimeSignature.commonTime44,
          notes: <HierarchicalNote>[
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: TimeSignature.commonTime44.totalTicks,
            ),
          ],
        ),
      );
    }

    final reindexed = List<MeasureEntity>.generate(
      extractedMeasures.length,
      (i) => extractedMeasures[i].copyWith(index: i),
    );
    return HierarchicalScore(
      title: project.title,
      baseBpm: project.masterBpm.round().clamp(40, 240),
      measures: reindexed,
    );
  }

  Future<MediaExportResult> _exportSimpleMidi(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
    String fileName,
  ) async {
    final score = await _buildScoreFromTimeline(project, assetsById);
    final midiBytes = const CanonicalMidiExporter().exportScore(
      score: score,
      trackName: project.title,
    );
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: midiBytes,
      message:
          'Archivo MIDI SMF exportado (${score.totalMeasures} compases, ${project.masterBpm.toStringAsFixed(0)} BPM).',
    );
  }

  Future<MediaExportResult> _exportMusicXml(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
    String fileName,
  ) async {
    final score = await _buildScoreFromTimeline(project, assetsById);
    final xml = const CanonicalMusicXmlExporter().exportScore(
      score: score,
      title: project.title,
    );
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(xml)),
      message:
          'Partitura MusicXML exportada (${score.totalMeasures} compases).',
    );
  }

  Future<MediaExportResult> _exportAbc(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assetsById,
    String fileName,
  ) async {
    final score = await _buildScoreFromTimeline(project, assetsById);
    final abc = const CanonicalAbcExporter().exportScore(
      score: score,
      title: project.title,
    );
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(abc)),
      message: 'Notacion ABC exportada (${score.totalMeasures} compases).',
    );
  }

  MediaImportResult _importTunnerJson(String fileName, Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        return const MediaImportResult(
          success: false,
          message: 'Estructura JSON invalida.',
        );
      }
      TimelineProjectEntity? restoredTimeline;
      final rawTimeline = decoded['timeline'];
      if (rawTimeline is Map<String, dynamic>) {
        restoredTimeline = TimelineProjectEntity.fromJson(rawTimeline);
      }
      final rawAssets = decoded['assets'];
      if (rawAssets is List) {
        final imported = rawAssets
            .whereType<Map<String, dynamic>>()
            .map((json) {
              var entity = MediaAssetEntity.fromMetadataJson(json);
              if (entity.pcmSamples == null &&
                  entity.rawBytes != null &&
                  entity.extensionName.toLowerCase() == 'wav') {
                final wav = _wavCodec.tryDecode(entity.rawBytes!);
                if (wav != null) {
                  entity = entity.copyWith(
                    pcmSamples: Float32List.fromList(wav.samples),
                    waveformPeaks: entity.waveformPeaks.isEmpty
                        ? _wavCodec.extractPeaks(wav.samples)
                        : entity.waveformPeaks,
                  );
                }
              }
              return entity;
            })
            .toList(growable: false);
        return MediaImportResult(
          success: true,
          importedAssets: imported,
          restoredTimeline: restoredTimeline,
          message: 'Paquete JSON importado (${imported.length} activos).',
        );
      }
      return const MediaImportResult(
        success: false,
        message: 'El JSON no contiene una lista de activos "assets".',
      );
    } catch (e, st) {
      _logger.warning(
        'UniversalMediaIoService',
        'Error decodificando JSON "$fileName": $e',
        error: e,
        stackTrace: st,
      );
      return MediaImportResult(
        success: false,
        message: 'No se pudo decodificar el archivo JSON "$fileName".',
      );
    }
  }

  String _formatCueTimestamp(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    final remMs = ms % 1000;
    final frames = ((remMs * cueFramesPerSecond) ~/ 1000)
        .clamp(0, 74)
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds:$frames';
  }

  bool _isScoreOrMidiExtension(String ext) {
    return ext == 'mid' ||
        ext == 'midi' ||
        ext == 'musicxml' ||
        ext == 'xml' ||
        ext == 'mxl' ||
        ext == 'abc' ||
        ext == 'pdf';
  }

  String _stripExtension(String fileName) {
    final idx = fileName.lastIndexOf('.');
    return idx > 0 ? fileName.substring(0, idx) : fileName;
  }
}

class _TrackClipPair {
  final String trackName;
  final TimelineClipEntity clip;

  const _TrackClipPair(this.trackName, this.clip);
}
