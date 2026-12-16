import 'dart:typed_data';
import 'parsed_score_result_entity.dart';
import 'pdf_import_options.dart';

abstract class IPdfOptionsImporter {
  Future<ParsedScoreResult> parsePdfWithOptions({
    required Uint8List bytes,
    required String fileName,
    required PdfImportOptions options,
  });
}
