import 'dart:typed_data';

import 'pedagogical_report_models.dart';

/// Puerto de dominio para la generacion de reportes analiticos PDF.
abstract interface class IPedagogicalReportPdfGenerator {
  Uint8List generateReportPdf({
    required PedagogicalSessionData session,
    required PedagogicalReportConfig config,
  });
}
