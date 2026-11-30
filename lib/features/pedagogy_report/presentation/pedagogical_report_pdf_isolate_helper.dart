import 'dart:isolate';
import 'dart:typed_data';

import '../domain/pedagogical_report_models.dart';
import '../domain/pedagogical_report_pdf_generator.dart';

/// Helper de presentacion para compilar reportes pedagogicos PDF fuera del hilo UI mediante [Isolate.run].
class PedagogicalReportPdfIsolateHelper {
  const PedagogicalReportPdfIsolateHelper._();

  /// Genera los bytes PDF del reporte pedagogico en un Isolate secundario.
  static Future<Uint8List> generateReportPdfAsync({
    required PedagogicalSessionData session,
    required PedagogicalReportConfig config,
  }) {
    return Isolate.run(() {
      const generator = PedagogicalReportPdfGenerator();
      return generator.generateReportPdf(session: session, config: config);
    });
  }
}
