import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/pdf_import_options.dart';
import '../domain/pdf_repeat_expander.dart';
import '../domain/parsed_score_result_entity.dart';
import '../domain/vector_omr_engine.dart';
import 'package:dart_pdf_reader/dart_pdf_reader.dart' as pdf;

part 'pdf_page_reader.dart';

part 'pdf_graphics_models.dart';
part 'pdf_graphics_tokenizer.dart';
part 'pdf_graphics_operators.dart';
part 'pdf_graphics_paths.dart';

/// 100% Offline, sin dependencias nativas externas.
/// Extrae flujos de dibujo gráficos vectoriales (q, Q, cm, m, l, re, c, v, y, h, S, s, f, F, B)
/// de objetos PDF, descomprime flujos FlateDecode (ZLib) de forma acotada por chunks
/// y delega a [VectorOmrEngine] para reconstruir pentagramas, compases y notas musicales
/// en un [HierarchicalScore].
class PdfScoreParser implements IScoreParserService {
  /// Tope por defecto por cada flujo `/FlateDecode` individual (16 MB).
  static const int defaultMaxStreamDecompressedBytes = 16 * 1024 * 1024;

  /// Tope acumulado por defecto para todos los flujos descomprimidos de un PDF (64 MB).
  static const int defaultMaxTotalDecompressedBytes = 64 * 1024 * 1024;

  final VectorOmrEngine _omrEngine;
  final int maxStreamDecompressedBytes;
  final int maxTotalDecompressedBytes;

  const PdfScoreParser({
    VectorOmrEngine omrEngine = const VectorOmrEngine(),
    this.maxStreamDecompressedBytes = defaultMaxStreamDecompressedBytes,
    this.maxTotalDecompressedBytes = defaultMaxTotalDecompressedBytes,
  }) : _omrEngine = omrEngine;

  @override
  bool canParse(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return true;
    }
    // Firma binaria estándar de archivo PDF (%PDF- en bytes 0x25, 0x50, 0x44, 0x46)
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return true;
    }
    return false;
  }

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
    PdfImportOptions options = const PdfImportOptions(),
  }) async {
    if (bytes.isEmpty) {
      throw const FormatException('El archivo PDF provisto está vacío.');
    }

    // Validar cabecera PDF en los primeros 1024 bytes
    final headerSlice = bytes.take(1024).toList();
    final headerStr = latin1.decode(headerSlice, allowInvalid: true);
    if (!headerStr.contains('%PDF-')) {
      throw const FormatException(
        'El archivo no cuenta con una cabecera PDF válida (%PDF-).',
      );
    }

    final warnings = <String>[];
    final document = await _PdfPageReader.open(
      bytes,
      maxStreamBytes: maxStreamDecompressedBytes,
      maxTotalBytes: maxTotalDecompressedBytes,
    );
    options.validate(document.pageCount);
    final title = document.title ?? _fileTitle(fileName);

    final allMeasures = <MeasureEntity>[];
    int nextMeasureIdx = 0;
    int detectedBpm = 120;
    bool anyPrimitives = false;
    TimeSignature? carriedTimeSignature;
    int maxStaffCount = 1;

    final firstPage = options.firstPage ?? 1;
    final lastPage = options.lastPage ?? document.pageCount;
    for (var page = firstPage; page <= lastPage; page++) {
      final tokens = await document.content(page - 1);
      final pageLines = <OmrLine>[];
      final pageRects = <OmrRect>[];
      final pageTexts = <OmrTextElement>[];
      final pageGlyphs = <OmrGlyphPrimitive>[];
      _parseGraphicOperators(
        tokens,
        pageLines,
        pageRects,
        texts: pageTexts,
        glyphs: pageGlyphs,
      );
      if (pageLines.isEmpty && pageRects.isEmpty) {
        warnings.add('Página $page sin trazos musicales.');
        continue;
      }
      anyPrimitives = true;

      try {
        final analysis = _omrEngine.analyzeGeometricElements(
          lines: pageLines,
          rects: pageRects,
          texts: pageTexts,
          glyphs: pageGlyphs,
          title: title,
          fallbackTimeSignature: carriedTimeSignature,
          options: options.sanitized().omrOptions,
        );
        final pageScore = analysis.score;
        if (pageScore.staffCount > maxStaffCount) {
          maxStaffCount = pageScore.staffCount;
        }
        final confidence = analysis.confidence;
        if (options.omrOptions.requireReviewBelowThreshold &&
            confidence != null &&
            confidence.score <
                options.omrOptions.sanitized().confidenceThreshold) {
          final details = confidence.reasons.isEmpty
              ? 'faltó evidencia geométrica suficiente'
              : confidence.reasons.join(' ');
          warnings.add(
            'Página $page: revisar reconocimiento OMR (${(confidence.score * 100).round()}% evidencia estructural). $details',
          );
        }
        detectedBpm = pageScore.baseBpm;
        carriedTimeSignature = analysis.detectedTimeSignature;
        for (final m in pageScore.measures) {
          allMeasures.add(
            m.copyWith(index: nextMeasureIdx++, sourcePdfPage: page),
          );
        }
      } on FormatException catch (e) {
        warnings.add('Página $page: ${e.message}');
      }
    }

    if (!anyPrimitives) {
      throw const FormatException(
        'No se encontraron instrucciones gráficas vectoriales ni pentagramas válidos en el PDF.',
      );
    }

    if (allMeasures.isEmpty) {
      throw const FormatException(
        'El documento PDF no contiene pentagramas vectoriales válidos de 5 líneas.',
      );
    }

    if (options.repeatPolicy == PdfRepeatPolicy.preserve) {
      int? openPage;
      for (final measure in allMeasures) {
        if (measure.repeatStart) openPage = measure.sourcePdfPage;
        if (measure.repeatEnd) openPage = null;
      }
      if (openPage != null) {
        warnings.add('Página $openPage: repetición sin cierre.');
      }
    }
    if (options.repeatPolicy == PdfRepeatPolicy.expand) {
      final expanded = expandPdfRepeats(allMeasures);
      allMeasures
        ..clear()
        ..addAll(expanded);
    }

    // 3. Consolidar partitura multipágina real
    final keyChanges = <theory.KeyChange>[];
    int runningTick = 0;
    for (final m in allMeasures) {
      if (keyChanges.isEmpty ||
          keyChanges.last.fifths != m.keySignatureFifths) {
        keyChanges.add(
          theory.KeyChange(tick: runningTick, fifths: m.keySignatureFifths),
        );
      }
      runningTick += m.timeSignature.totalTicks960;
    }

    final score = HierarchicalScore(
      title: title,
      baseBpm: detectedBpm,
      keyMap: theory.KeyMap.fromChanges(
        keyChanges,
        defaultFifths: allMeasures.first.keySignatureFifths,
      ),
      measures: allMeasures,
      staffCount: maxStaffCount,
    );

    int totalNotes = 0;
    for (final m in score.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    // 4. Empaquetar resultado en estructura SongPackage canónica
    final pkg = SongPackage(
      id: 'omr_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      composer: 'Transcripción PDF (OMR)',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: score.baseBpm,
      score: score,
      tracks: const [
        AudioTrack(
          id: 'track_omr_score',
          title: 'Partitura OMR',
          instrumentIcon: 'music_note',
          volume: 1.0,
          isMuted: false,
          isSolo: false,
        ),
      ],
    );

    return ParsedScoreResult(
      package: pkg,
      format: 'PDF (Vector OMR)',
      totalMeasures: score.measures.length,
      totalNotes: totalNotes,
      warnings: warnings,
    );
  }

  String _fileTitle(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    final base = (dotIndex > 0) ? fileName.substring(0, dotIndex) : fileName;
    final clean = base.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return clean.isNotEmpty ? clean : 'Partitura PDF';
  }
}
