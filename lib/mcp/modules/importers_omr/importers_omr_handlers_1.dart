import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/transcription/domain/audio_to_score_transcription_engine.dart';
import '../../../features/universal_importer/domain/parsed_score_result_entity.dart';
import '../../../features/universal_importer/domain/vector_omr_engine.dart';
import '../../protocol/mcp_primitives.dart';
import 'importers_omr_context.dart';
import 'importers_omr_handlers_2.dart';

class ImportersOmrMcpHandlers1 {
  final ImportersOmrMcpContext ctx;
  final ImportersOmrMcpHandlers2 handlers2;

  const ImportersOmrMcpHandlers1(this.ctx, this.handlers2);

  Future<McpToolResult> handleImportScore(Map<String, dynamic> args) async {
    final fileName = (args['fileName'] as String?)?.trim() ?? '';
    if (fileName.isEmpty) {
      return McpToolResult.error(
        'Parameter "fileName" must be a non-empty string.',
      );
    }

    final bytes = await handlers2.loadInputBytes(
      filePath: args['filePath'] as String?,
      contentBase64: args['contentBase64'] as String?,
      textContent: args['textContent'] as String?,
    );
    if (bytes == null || bytes.isEmpty) {
      return McpToolResult.error(
        'Provide non-empty input via "filePath", "contentBase64", or "textContent".',
      );
    }

    final bpmOverride = (args['bpm'] as num?)?.toInt();
    final rawTs = args['timeSignature'] as String?;
    final loadAsActive = args['loadAsActive'] as bool? ?? true;

    ParsedScoreResult result;
    try {
      final isWav =
          fileName.toLowerCase().endsWith('.wav') ||
          ImportersOmrMcpContext.isWavHeader(bytes);
      if (isWav) {
        OfflineWavDecoder.validateStrict(
          bytes,
          allowExtendedPcmBitDepths: true,
        );
      }
      if (isWav && (bpmOverride != null || rawTs != null)) {
        final ts =
            ImportersOmrMcpContext.parseTimeSignature(rawTs) ??
            TimeSignature.commonTime44;
        result = ctx.facade.root.scoreImporterService
            .transcribeAudioToScoreResult(
              bytes: bytes,
              fileName: fileName,
              bpm: (bpmOverride ?? 120).clamp(20, 300),
              timeSignature: ts,
            );
      } else {
        result = await ctx.facade.root.scoreImporterService.parseScoreData(
          bytes: bytes,
          fileName: fileName,
        );
      }
    } on FormatException catch (e) {
      return McpToolResult.error('Failed to parse "$fileName": ${e.message}');
    }

    var score = result.package.score;
    if (bpmOverride != null) {
      score = score.copyWith(baseBpm: bpmOverride.clamp(20, 300));
    }

    if (loadAsActive) {
      final importId = ctx.facade.scoreSession.allocateScoreId(
        prefix: 'import',
      );
      ctx.facade.setActiveScore(
        score,
        scoreId: importId,
        composer: result.package.composer,
        songPackage: result.package.copyWith(id: importId, score: score),
        transitionLabel: 'tunner_import_score',
      );
    }

    final summary = {
      'hasResult': true,
      'format': result.format,
      'title': result.package.title,
      'composer': result.package.composer,
      'bpm': score.baseBpm,
      'totalMeasures': result.totalMeasures,
      'totalNotes': result.totalNotes,
      'warnings': result.warnings,
      'loadedAsActive': loadAsActive,
    };
    ctx.lastImportResult = summary;

    return McpToolResult.json({...summary, 'score': score.toMap()});
  }

  Future<McpToolResult> handleImportPdfOmr(Map<String, dynamic> args) async {
    final fileName = (args['fileName'] as String?)?.trim().isNotEmpty == true
        ? (args['fileName'] as String).trim()
        : 'document.pdf';
    final bytes = await handlers2.loadInputBytes(
      filePath: args['filePath'] as String?,
      contentBase64: args['contentBase64'] as String?,
      textContent: null,
    );
    if (bytes == null || bytes.isEmpty) {
      return McpToolResult.error(
        'Provide a vector PDF via "filePath" or "contentBase64".',
      );
    }

    final bpmOverride = (args['bpm'] as num?)?.toInt();
    final loadAsActive = args['loadAsActive'] as bool? ?? true;

    ParsedScoreResult result;
    try {
      result = await ctx.pdfParser.parseScoreData(
        bytes: bytes,
        fileName: fileName,
      );
    } on FormatException catch (e) {
      return McpToolResult.error(
        'Vector OMR failed for "$fileName": ${e.message}',
      );
    }

    var score = result.package.score;
    if (bpmOverride != null) {
      score = score.copyWith(baseBpm: bpmOverride.clamp(20, 300));
    }

    if (loadAsActive) {
      final omrId = ctx.facade.scoreSession.allocateScoreId(prefix: 'omr');
      ctx.facade.setActiveScore(
        score,
        scoreId: omrId,
        composer: result.package.composer,
        songPackage: result.package.copyWith(id: omrId, score: score),
        transitionLabel: 'tunner_import_pdf_omr',
      );
    }

    final summary = {
      'hasResult': true,
      'format': result.format,
      'title': score.title,
      'bpm': score.baseBpm,
      'detectedClef': score.primaryClef.name,
      'detectedKeySignatureFifths': score.primaryKeySignatureFifths,
      'detectedTimeSignature':
          (score.measures.isNotEmpty
                  ? score.measures.first.timeSignature
                  : TimeSignature.commonTime44)
              .toString(),
      'totalMeasures': result.totalMeasures,
      'totalNotes': result.totalNotes,
      'warnings': result.warnings,
      'loadedAsActive': loadAsActive,
    };
    ctx.lastImportResult = summary;

    return McpToolResult.json({...summary, 'score': score.toMap()});
  }

  Future<McpToolResult> handleOmrProcessGeometry(
    Map<String, dynamic> args,
  ) async {
    final rawLines = args['lines'];
    if (rawLines is! List) {
      return McpToolResult.error('Parameter "lines" must be an array.');
    }
    final rawRects = args['rects'] as List? ?? const [];
    final title = (args['title'] as String?)?.trim().isNotEmpty == true
        ? (args['title'] as String).trim()
        : 'Vector OMR Score';
    final bpm = ((args['bpm'] as num?)?.toInt() ?? 120).clamp(20, 300);
    final tsOverride = ImportersOmrMcpContext.parseTimeSignature(
      args['timeSignature'] as String?,
    );
    final loadAsActive = args['loadAsActive'] as bool? ?? true;

    final lines = <OmrLine>[];
    for (final item in rawLines) {
      if (item is! Map<String, dynamic>) continue;
      lines.add(
        OmrLine(
          x1: (item['x1'] as num?)?.toDouble() ?? 0.0,
          y1: (item['y1'] as num?)?.toDouble() ?? 0.0,
          x2: (item['x2'] as num?)?.toDouble() ?? 0.0,
          y2: (item['y2'] as num?)?.toDouble() ?? 0.0,
        ),
      );
    }

    final rects = <OmrRect>[];
    for (final item in rawRects) {
      if (item is! Map<String, dynamic>) continue;
      rects.add(
        OmrRect(
          x: (item['x'] as num?)?.toDouble() ?? 0.0,
          y: (item['y'] as num?)?.toDouble() ?? 0.0,
          width: (item['width'] as num?)?.toDouble() ?? 0.0,
          height: (item['height'] as num?)?.toDouble() ?? 0.0,
          isFilled: item['isFilled'] as bool? ?? true,
        ),
      );
    }

    final OmrAnalysisResult analysis;
    try {
      analysis = ctx.omrEngine.analyzeGeometricElements(
        lines: lines,
        rects: rects,
        title: title,
        bpm: bpm,
        fallbackTimeSignature: tsOverride,
      );
    } on FormatException catch (e) {
      return McpToolResult.error('Vector OMR geometry error: ${e.message}');
    }
    final score = analysis.score;

    if (loadAsActive) {
      final geomId = ctx.facade.scoreSession.allocateScoreId(
        prefix: 'omr_geom',
      );
      ctx.facade.setActiveScore(
        score,
        scoreId: geomId,
        transitionLabel: 'tunner_omr_process_geometry',
      );
    }

    int totalNotes = 0;
    for (final m in score.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    final summary = {
      'hasResult': true,
      'format': 'VectorOMRGeometry',
      'title': score.title,
      'bpm': score.baseBpm,
      'detectedClef': analysis.detectedClef.name,
      'detectedKeySignatureFifths': analysis.detectedKeySignatureFifths,
      'detectedTimeSignature': analysis.detectedTimeSignature.toString(),
      'totalMeasures': score.totalMeasures,
      'totalNotes': totalNotes,
      'warnings': const <String>[],
      'loadedAsActive': loadAsActive,
    };
    ctx.lastImportResult = summary;

    return McpToolResult.json({...summary, 'score': score.toMap()});
  }

  Future<McpToolResult> handleTranscribeWav(Map<String, dynamic> args) async {
    final bytes = await handlers2.loadInputBytes(
      filePath: args['filePath'] as String?,
      contentBase64: args['audioBase64'] as String?,
      textContent: null,
    );
    if (bytes == null || bytes.isEmpty) {
      return McpToolResult.error(
        'Provide WAV audio via "filePath" or "audioBase64".',
      );
    }

    try {
      OfflineWavDecoder.validateStrict(bytes, allowExtendedPcmBitDepths: true);
    } on FormatException catch (e) {
      return McpToolResult.error('Invalid or truncated WAV file: ${e.message}');
    }

    final title = (args['title'] as String?)?.trim().isNotEmpty == true
        ? (args['title'] as String).trim()
        : 'Audio Transcription';
    final bpm = ((args['bpm'] as num?)?.toInt() ?? 120).clamp(20, 300);
    final ts =
        ImportersOmrMcpContext.parseTimeSignature(
          args['timeSignature'] as String?,
        ) ??
        TimeSignature.commonTime44;
    final minClarity = ((args['minClarity'] as num?)?.toDouble() ?? 0.40).clamp(
      0.1,
      1.0,
    );
    final silenceRms = ((args['silenceRms'] as num?)?.toDouble() ?? 0.005)
        .clamp(0.0, 0.5);
    final includePitchContour = args['includePitchContour'] as bool? ?? false;
    final loadAsActive = args['loadAsActive'] as bool? ?? true;
    final a4Ref = (args['a4Ref'] as num?)?.toDouble() ?? 440.0;

    final engine = AudioToScoreTranscriptionEngine(
      minClarity: minClarity,
      silenceRms: silenceRms,
    );
    final HierarchicalScore score;
    try {
      score = engine.transcribeAudioFile(
        audioBytes: bytes,
        title: title,
        bpm: bpm,
        timeSignature: ts,
        a4Ref: a4Ref,
      );
    } on FormatException catch (e) {
      return McpToolResult.error('Failed to transcribe WAV file: ${e.message}');
    }

    int totalNotes = 0;
    for (final m in score.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    if (totalNotes == 0) {
      return McpToolResult.error(
        'No pitched musical notes could be transcribed from WAV audio (audio is silent, unpitched, or too short).',
        details: {
          'format': 'AudioWAV',
          'totalMeasures': score.totalMeasures,
          'totalNotes': 0,
        },
      );
    }

    if (loadAsActive) {
      final transcribeId = ctx.facade.scoreSession.allocateScoreId(
        prefix: 'transcribe',
      );
      ctx.facade.setActiveScore(
        score,
        scoreId: transcribeId,
        transitionLabel: 'tunner_transcribe_wav',
      );
    }

    Map<String, dynamic>? pitchContourSummary;
    if (includePitchContour) {
      try {
        final contour = ctx.facade.offlinePitchContourAnalyzer.analyzeWavBytes(
          bytes,
        );
        pitchContourSummary = {
          'sampleRate': contour.sampleRate,
          'durationSeconds': contour.durationSeconds,
          'voicedFrameCount': contour.voicedFrameCount,
          'totalFrameCount': contour.samples.length,
          'medianPitchHz': contour.medianPitchHz,
          'meanPitchHz': contour.meanPitchHz,
          'averageAbsoluteCentsDeviation':
              contour.averageAbsoluteCentsDeviation,
          'dominantNote': contour.dominantNote?.name,
        };
      } catch (e) {
        pitchContourSummary = {'error': e.toString()};
      }
    }

    const warnings = [
      'Monophonic MPM offline transcription executed on WAV audio.',
    ];
    final summary = {
      'hasResult': true,
      'format': 'AudioWAV',
      'title': score.title,
      'bpm': score.baseBpm,
      'totalMeasures': score.totalMeasures,
      'totalNotes': totalNotes,
      'warnings': warnings,
      'loadedAsActive': loadAsActive,
    };
    ctx.lastImportResult = summary;

    return McpToolResult.json({
      ...summary,
      'pitchContour': ?pitchContourSummary,
      'score': score.toMap(),
    });
  }

  McpToolDefinition buildTranscribeAudioTool() {
    return McpToolDefinition(
      name: 'tunner_transcribe_audio',
      description:
          'Transcribes monophonic WAV audio (voice, hum, whistle, or instrument) into a quantized HierarchicalScore (PPQ=960) with automatic tempo (IOI) and key (Krumhansl-Schmuckler) estimation, per-note confidence, and uncertainSpans.',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'wavPath': {
            'type': 'string',
            'description':
                'Workspace-relative or absolute path to the WAV audio file.',
          },
          'wavBase64': {
            'type': 'string',
            'description':
                'Base64-encoded WAV audio bytes (alternative to wavPath).',
          },
          'mode': {
            'type': 'string',
            'enum': ['voice', 'hum', 'whistle', 'instrument'],
            'description':
                'Acoustic source profile: voice, hum, whistle, or instrument (default instrument).',
          },
          'bpm': {
            'type': 'integer',
            'minimum': 20,
            'maximum': 320,
            'description':
                'Optional manual tempo in BPM. Omit to auto-estimate tempo from inter-onset intervals.',
          },
          'a4ReferenceHz': {
            'type': 'number',
            'minimum': 350.0,
            'maximum': 500.0,
            'description':
                'Optional A4 tuning reference in Hz (default 440.0).',
          },
          'timeSignature': {
            'type': 'string',
            'description':
                'Optional time signature such as 4/4, 3/4, or 6/8 (default 4/4).',
          },
          'title': {
            'type': 'string',
            'description': 'Optional title for the transcribed score.',
          },
          'allowTriplets': {
            'type': 'boolean',
            'description':
                'Whether to enable triplet subdivisions on the PPQ=960 grid.',
          },
          'confidenceThreshold': {
            'type': 'number',
            'minimum': 0.0,
            'maximum': 1.0,
            'description':
                'Optional confidence threshold below which notes are listed in uncertainSpans.',
          },
          'loadAsActive': {
            'type': 'boolean',
            'description':
                'Whether to load the resulting HierarchicalScore into ScoreSession (default true).',
          },
        },
      },
      handler: handlers2.handleTranscribeAudio,
    );
  }
}
