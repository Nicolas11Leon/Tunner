import 'dart:typed_data';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/universal_importer/data/pdf_score_parser.dart';
import '../../../features/universal_importer/domain/vector_omr_engine.dart';
import '../../facade/tunner_headless_facade.dart';

class ImportersOmrMcpContext {
  final TunnerHeadlessFacade facade;
  final PdfScoreParser pdfParser;
  final VectorOmrEngine omrEngine;
  Map<String, dynamic>? lastImportResult;

  ImportersOmrMcpContext({
    required this.facade,
    this.pdfParser = const PdfScoreParser(),
    this.omrEngine = const VectorOmrEngine(),
  });

  static TimeSignature? parseTimeSignature(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split('/');
    if (parts.length != 2) return null;
    final numVal = int.tryParse(parts[0].trim());
    final denVal = int.tryParse(parts[1].trim());
    if (numVal == null || denVal == null) return null;
    if (numVal < 1 || numVal > 32) return null;
    if (denVal != 1 &&
        denVal != 2 &&
        denVal != 4 &&
        denVal != 8 &&
        denVal != 16) {
      return null;
    }
    return TimeSignature(numVal, denVal);
  }

  static bool isWavHeader(Uint8List bytes) {
    return bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45;
  }
}
