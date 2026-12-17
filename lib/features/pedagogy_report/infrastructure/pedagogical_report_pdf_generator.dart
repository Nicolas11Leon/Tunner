import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../domain/i_pedagogical_report_pdf_generator.dart';
import '../domain/pedagogical_report_models.dart';
import 'pedagogical_pdf_document_compiler.dart';

/// Compilador en Pure Dart de reportes analíticos y certificados de conservatorio
/// al estándar internacional PDF (ISO 32000-1 / PDF 1.4).
/// 100% Offline, sin dependencias externas ni código nativo.
class PedagogicalReportPdfGenerator implements IPedagogicalReportPdfGenerator {
  static const double pageWidth = PedagogicalPdfDocumentCompiler.pageWidth;
  static const double pageHeight = PedagogicalPdfDocumentCompiler.pageHeight;

  const PedagogicalReportPdfGenerator();

  String _sanitize(String text) =>
      PedagogicalPdfDocumentCompiler.sanitize(text);

  /// Compila el reporte y certificado a un array de bytes binarios PDF válidos.
  @override
  Uint8List generateReportPdf({
    required PedagogicalSessionData session,
    required PedagogicalReportConfig config,
  }) {
    final pageStreams = <String>[];

    // Página 1: Informe Pedagógico y Analítica Acústica
    pageStreams.add(_buildPage1Analytics(session, config));

    // Página 2: Certificado Formal de Logro de Conservatorio (si está activado)
    if (config.includeCertificate) {
      pageStreams.add(_buildPage2Certificate(session, config));
    }

    return PedagogicalPdfDocumentCompiler.compileDocument(
      pageStreams,
      title: 'Informe Pedagogico - ${config.studentName}',
      author: 'Tunner Acoustic Studio',
    );
  }

  // ==========================================
  // PAGINA 1: INFORME ANALITICO
  // ==========================================
  String _buildPage1Analytics(
    PedagogicalSessionData session,
    PedagogicalReportConfig config,
  ) {
    final b = StringBuffer();

    // 1. Franja de Cabecera Superior (Azul / Índigo oscuro: #111827 / #1E293B)
    b.writeln('q');
    b.writeln('0.07 0.09 0.15 rg');
    b.writeln('0 760 595.28 81.89 re f');
    b.writeln('0.22 0.74 0.97 RG 3 w');
    b.writeln('0 760 m 595.28 760 l S');

    b.writeln('BT');
    b.writeln('/F2 20 Tf');
    b.writeln('1 1 1 rg');
    b.writeln('35 798 Td');
    b.writeln('(${_sanitize("TUNNER ACOUSTIC STUDIO")}) Tj');
    b.writeln('ET');

    b.writeln('BT');
    b.writeln('/F1 11 Tf');
    b.writeln('0.7 0.85 0.95 rg');
    b.writeln('35 778 Td');
    b.writeln(
      '(${_sanitize("INFORME ANALITICO DE PROGRESO PEDAGOGICO Y ACUSTICO")}) Tj',
    );
    b.writeln('ET');
    b.writeln('Q');

    // 2. Bloque de Metadatos del Estudiante (y=700 a y=745)
    b.writeln('q');
    b.writeln('0.95 0.96 0.98 rg');
    b.writeln('35 700 525.28 48 re f');
    b.writeln('0.85 0.88 0.92 RG 1 w');
    b.writeln('35 700 525.28 48 re S');

    b.writeln('BT');
    b.writeln('/F2 10 Tf');
    b.writeln('0.15 0.2 0.3 rg');
    b.writeln('45 732 Td');
    b.writeln('(${_sanitize("Estudiante: ${config.studentName}")}) Tj');
    b.writeln('/F1 9 Tf');
    b.writeln('0.3 0.35 0.4 rg');
    b.writeln('0 -14 Td');
    b.writeln(
      '(${_sanitize("Instrumento: ${config.instrument}  |  Institucion: ${config.institution}")}) Tj',
    );
    b.writeln('ET');

    final dateStr =
        '${session.sessionDate.year}-${session.sessionDate.month.toString().padLeft(2, '0')}-${session.sessionDate.day.toString().padLeft(2, '0')}';
    final durStr =
        '${session.duration.inMinutes}m ${(session.duration.inSeconds % 60)}s';
    b.writeln('BT');
    b.writeln('/F2 9 Tf');
    b.writeln('0.15 0.2 0.3 rg');
    b.writeln('380 732 Td');
    b.writeln('(${_sanitize("Fecha: $dateStr  |  Duracion: $durStr")}) Tj');
    b.writeln('/F2 9 Tf');
    b.writeln('0.05 0.6 0.3 rg');
    b.writeln('0 -14 Td');
    b.writeln('(${_sanitize("Nivel de Logro: ${session.masteryLevel}")}) Tj');
    b.writeln('ET');
    b.writeln('Q');

    // 3. Tarjetas KPI de Rendimiento (y=620 a y=685)
    const cardW = 124.0;
    const cardH = 65.0;
    const cardGap = 9.7;
    const startX = 35.0;
    const cardY = 620.0;

    PedagogicalPdfDocumentCompiler.drawKpiCard(
      b,
      x: startX,
      y: cardY,
      w: cardW,
      h: cardH,
      title: 'Afinacion <= 5c',
      value: '${session.tuningAccuracyPercentage.toStringAsFixed(1)}%',
      subtitle:
          '${session.inTuneNotesCount}/${session.totalEvaluatedNotes} notas',
      accentR: 0.0,
      accentG: 0.75,
      accentB: 0.45,
    );

    PedagogicalPdfDocumentCompiler.drawKpiCard(
      b,
      x: startX + (cardW + cardGap),
      y: cardY,
      w: cardW,
      h: cardH,
      title: 'Desviacion Media',
      value:
          '${session.averageCentsDeviation >= 0 ? "+" : ""}${session.averageCentsDeviation.toStringAsFixed(1)} c',
      subtitle:
          'Estabilidad: ${session.centsStabilityDelta.toStringAsFixed(1)} c',
      accentR: 0.05,
      accentG: 0.6,
      accentB: 0.9,
    );

    final spectralValue =
        session.hasSpectralTelemetry && session.spectralCentroidHz != null
        ? '${session.spectralCentroidHz!.toStringAsFixed(0)} Hz'
        : 'No medido';
    final spectralSubtitle = session.hasSpectralTelemetry
        ? (session.thdPercentage != null
              ? 'THD: ${session.thdPercentage!.toStringAsFixed(1)}%'
              : 'THD: No medido')
        : 'Sin telemetria espectral';

    PedagogicalPdfDocumentCompiler.drawKpiCard(
      b,
      x: startX + 2 * (cardW + cardGap),
      y: cardY,
      w: cardW,
      h: cardH,
      title: 'Centroide / THD',
      value: spectralValue,
      subtitle: spectralSubtitle,
      accentR: 0.9,
      accentG: 0.55,
      accentB: 0.1,
    );

    if (config.includeRhythmJitter) {
      final jitterValue = session.rhythmJitterMs != null
          ? '${session.rhythmJitterMs!.toStringAsFixed(1)} ms'
          : 'No medido';
      final tempoSubtitle = session.hasTempoTelemetry
          ? 'Tempo: ${session.rhythmMeanBpm!.toStringAsFixed(0)} BPM'
          : 'Tempo: No medido';
      PedagogicalPdfDocumentCompiler.drawKpiCard(
        b,
        x: startX + 3 * (cardW + cardGap),
        y: cardY,
        w: cardW,
        h: cardH,
        title: 'Jitter de Pulso',
        value: jitterValue,
        subtitle: tempoSubtitle,
        accentR: 0.6,
        accentG: 0.3,
        accentB: 0.85,
      );
    }

    // 4. Lienzo Vectorial de Micro-Entonacion (y=415 a y=595, alto=180)
    if (config.includeIntonationGraph) {
      _drawIntonationChart(
        b,
        session: session,
        x: 35.0,
        y: 415.0,
        w: 525.28,
        h: 180.0,
      );
    }

    // 5. Histograma de Armonicos Espectrales (y=280 a y=395, alto=115)
    if (config.includeHarmonicsRadar) {
      _drawHarmonicsHistogram(
        b,
        session: session,
        x: 35.0,
        y: 280.0,
        w: 525.28,
        h: 115.0,
      );
    }

    // 6. Diagnostico Pedagogico y Pautas de Estudio (y=55 a y=260, alto=205)
    _drawDiagnosticBox(
      b,
      session: session,
      x: 35.0,
      y: 55.0,
      w: 525.28,
      h: 205.0,
    );

    // Pie de pagina analitico
    b.writeln('BT');
    b.writeln('/F1 8 Tf');
    b.writeln('0.5 0.55 0.6 rg');
    b.writeln('35 30 Td');
    b.writeln(
      '(${_sanitize("Tunner Studio v1.0 | Acreditacion Acustica Digital | Pagina 1 de ${config.includeCertificate ? '2' : '1'}")}) Tj',
    );
    b.writeln('ET');

    return b.toString();
  }

  // ==========================================
  // PAGINA 2: CERTIFICADO DE CONSERVATORIO
  // ==========================================
  String _buildPage2Certificate(
    PedagogicalSessionData session,
    PedagogicalReportConfig config,
  ) {
    final b = StringBuffer();

    b.writeln('q');
    b.writeln('0.985 0.985 0.975 rg');
    b.writeln('0 0 595.28 841.89 re f');

    b.writeln('0.75 0.6 0.2 RG 3 w');
    b.writeln('25 25 545.28 791.89 re S');

    b.writeln('0.1 0.15 0.25 RG 1 w');
    b.writeln('32 32 531.28 777.89 re S');

    PedagogicalPdfDocumentCompiler.drawOrnamentalCorner(b, 32, 32, 1, 1);
    PedagogicalPdfDocumentCompiler.drawOrnamentalCorner(b, 563.28, 32, -1, 1);
    PedagogicalPdfDocumentCompiler.drawOrnamentalCorner(b, 32, 809.89, 1, -1);
    PedagogicalPdfDocumentCompiler.drawOrnamentalCorner(
      b,
      563.28,
      809.89,
      -1,
      -1,
    );
    b.writeln('Q');

    b.writeln('BT');
    b.writeln('/F2 13 Tf');
    b.writeln('0.4 0.45 0.5 rg');
    b.writeln('160 740 Td');
    b.writeln('(${_sanitize("TUNNER CONSERVATORY ACADEMY OF MUSIC")}) Tj');
    b.writeln('ET');

    b.writeln('BT');
    b.writeln('/F1 10 Tf');
    b.writeln('0.6 0.5 0.2 rg');
    b.writeln('215 722 Td');
    b.writeln(
      '(${_sanitize("CATEDRA DE ACUSTICA Y ENTRENAMIENTO AUDITIVO")}) Tj',
    );
    b.writeln('ET');

    b.writeln('q');
    b.writeln('0.75 0.6 0.2 RG 0.75 0.6 0.2 rg 1.5 w');
    b.writeln('180 705 m 415 705 l S');
    PedagogicalPdfDocumentCompiler.appendCirclePath(
      b,
      297.64,
      705.0,
      4.0,
      op: 'f',
    );
    b.writeln('Q');

    b.writeln('BT');
    b.writeln('/F2 26 Tf');
    b.writeln('0.1 0.15 0.28 rg');
    b.writeln('105 655 Td');
    b.writeln('(${_sanitize("CERTIFICADO DE APROVECHAMIENTO")}) Tj');
    b.writeln('ET');

    b.writeln('BT');
    b.writeln('/F1 13 Tf');
    b.writeln('0.45 0.5 0.55 rg');
    b.writeln('180 630 Td');
    b.writeln('(${_sanitize("Y EXCELENCIA DE ENTONACION ACUSTICA")}) Tj');
    b.writeln('ET');

    b.writeln('BT');
    b.writeln('/F1 11 Tf');
    b.writeln('0.3 0.35 0.4 rg');
    b.writeln('80 575 Td');
    b.writeln(
      '(${_sanitize("Por cuanto se ha acreditado el riguroso cumplimiento de los estandares de afinacion,")}) Tj',
    );
    b.writeln('0 -16 Td');
    b.writeln(
      '(${_sanitize("estabilidad microtonal y regularidad timbrica en sesiones de practica deliberada,")}) Tj',
    );
    b.writeln('0 -16 Td');
    b.writeln(
      '(${_sanitize("se confiere con distincion formal el presente certificado a:")}) Tj',
    );
    b.writeln('ET');

    b.writeln('BT');
    b.writeln('/F2 24 Tf');
    b.writeln('0.05 0.25 0.5 rg');
    b.writeln('110 485 Td');
    b.writeln('(${_sanitize(config.studentName.toUpperCase())}) Tj');
    b.writeln('ET');

    b.writeln('q');
    b.writeln('0.75 0.6 0.2 RG 2 w');
    b.writeln('100 475 m 495 475 l S');
    b.writeln('Q');

    final certJitter = session.rhythmJitterMs != null
        ? '${session.rhythmJitterMs!.toStringAsFixed(1)} ms jitter'
        : 'Pulso: No medido';
    final certCentroid =
        session.hasSpectralTelemetry && session.spectralCentroidHz != null
        ? '${session.spectralCentroidHz!.toStringAsFixed(0)} Hz'
        : 'No medido';

    b.writeln('BT');
    b.writeln('/F1 11 Tf');
    b.writeln('0.25 0.3 0.35 rg');
    b.writeln('80 430 Td');
    b.writeln(
      '(${_sanitize("En reconocimiento a la maestria demostrada en la disciplina de: ${config.instrument}")}) Tj',
    );
    b.writeln('0 -20 Td');
    b.writeln('/F2 12 Tf');
    b.writeln('0.05 0.55 0.3 rg');
    b.writeln(
      '(${_sanitize("Nivel Evaluado: ${session.masteryLevel.toUpperCase()}")}) Tj',
    );
    b.writeln('/F1 10 Tf');
    b.writeln('0.4 0.45 0.5 rg');
    b.writeln('0 -18 Td');
    b.writeln(
      '(${_sanitize("Precision en Cents: ${session.tuningAccuracyPercentage.toStringAsFixed(1)}%  |  Tolerancia: +-5 cents  |  Desviacion: ${session.averageCentsDeviation.toStringAsFixed(1)} c")}) Tj',
    );
    b.writeln('0 -16 Td');
    b.writeln(
      '(${_sanitize("Estabilidad de Pulso: $certJitter  |  Centroide: $certCentroid")}) Tj',
    );
    b.writeln('ET');

    PedagogicalPdfDocumentCompiler.drawAcousticSeal(b, 150.0, 230.0);

    b.writeln('q');
    b.writeln('0.3 0.35 0.4 RG 1.5 w');
    b.writeln('340 220 m 490 220 l S');
    b.writeln('Q');

    b.writeln('BT');
    b.writeln('/F2 9.5 Tf');
    b.writeln('0.15 0.2 0.25 rg');
    b.writeln('355 204 Td');
    b.writeln('(${_sanitize(config.teacherName)}) Tj');
    b.writeln('/F1 8.5 Tf');
    b.writeln('0.45 0.5 0.55 rg');
    b.writeln('0 -13 Td');
    b.writeln('(${_sanitize(config.institution)}) Tj');
    b.writeln('0 -13 Td');
    b.writeln('(${_sanitize("Firma Autorizada de Conservatorio")}) Tj');
    b.writeln('ET');

    final dateStr =
        '${session.sessionDate.year}-${session.sessionDate.month.toString().padLeft(2, '0')}-${session.sessionDate.day.toString().padLeft(2, '0')}';
    final digest = sha256
        .convert(
          utf8.encode(
            '${config.studentName}|${session.sessionTitle}|${session.sessionDate.toIso8601String()}|${session.tuningAccuracyPercentage.toStringAsFixed(2)}|${session.inTuneNotesCount}',
          ),
        )
        .toString()
        .substring(0, 16)
        .toUpperCase();
    final tokenHash = 'TN-$digest';

    b.writeln('BT');
    b.writeln('/F1 8 Tf');
    b.writeln('0.5 0.55 0.6 rg');
    b.writeln('70 85 Td');
    b.writeln(
      '(${_sanitize("Credencial Acustica Digital: $tokenHash   |   Expedido el: $dateStr")}) Tj',
    );
    b.writeln('0 -12 Td');
    b.writeln(
      '(${_sanitize("Tunner Open-Source Architecture | Pure Dart Offline Engine | Pagina 2 de 2")}) Tj',
    );
    b.writeln('ET');

    return b.toString();
  }

  // ==========================================
  // GRAFICOS VECTORIALES AUXILIARES
  // ==========================================

  void _drawIntonationChart(
    StringBuffer b, {
    required PedagogicalSessionData session,
    required double x,
    required double y,
    required double w,
    required double h,
  }) {
    b.writeln('q');
    b.writeln('0.985 0.988 0.995 rg');
    b.writeln('$x $y $w $h re f');
    b.writeln('0.82 0.86 0.9 RG 1 w');
    b.writeln('$x $y $w $h re S');

    b.writeln('BT');
    b.writeln('/F2 9.5 Tf');
    b.writeln('0.15 0.2 0.3 rg');
    b.writeln('${x + 12} ${y + h - 16} Td');
    b.writeln(
      '(${_sanitize("ESTABILIDAD DE MICRO-ENTONACION (DESVIACION EN CENTS vs TIEMPO)")}) Tj',
    );
    b.writeln('ET');

    final plotX = x + 35.0;
    final plotY = y + 20.0;
    final plotW = w - 45.0;
    final plotH = h - 45.0;
    final midY = plotY + (plotH / 2.0);

    final centsScale = (plotH / 2.0) / 50.0;
    final band5H = 10.0 * centsScale;
    b.writeln('0.88 0.97 0.91 rg');
    b.writeln('$plotX ${midY - (5.0 * centsScale)} $plotW $band5H re f');

    b.writeln('0.98 0.95 0.88 rg');
    b.writeln('0.8 0.7 0.4 RG 0.5 w');
    b.writeln(
      '$plotX ${midY + (15.0 * centsScale)} m ${plotX + plotW} ${midY + (15.0 * centsScale)} l S',
    );
    b.writeln(
      '$plotX ${midY - (15.0 * centsScale)} m ${plotX + plotW} ${midY - (15.0 * centsScale)} l S',
    );

    b.writeln('0.4 0.75 0.5 RG 1 w');
    b.writeln('$plotX $midY m ${plotX + plotW} $midY l S');

    b.writeln('BT');
    b.writeln('/F1 7 Tf');
    b.writeln('0.45 0.5 0.55 rg');
    b.writeln('1 0 0 1 ${x + 8} ${midY + (45.0 * centsScale) - 3} Tm');
    b.writeln('(${_sanitize("+50c")}) Tj');
    b.writeln('1 0 0 1 ${x + 8} ${midY - 3} Tm');
    b.writeln('(${_sanitize("  0c")}) Tj');
    b.writeln('1 0 0 1 ${x + 8} ${midY - (45.0 * centsScale) - 3} Tm');
    b.writeln('(${_sanitize("-50c")}) Tj');
    b.writeln('ET');

    final samples = session.timedPitchSamples;
    if (samples.length >= 2) {
      final maxTime = samples.last.timeSec > 0 ? samples.last.timeSec : 1.0;
      b.writeln('0.05 0.55 0.9 RG 1.5 w');

      for (int i = 0; i < samples.length; i++) {
        final s = samples[i];
        final px = plotX + ((s.timeSec / maxTime) * plotW);
        final py = (midY + (s.cents * centsScale)).clamp(plotY, plotY + plotH);
        if (i == 0) {
          b.writeln('$px $py m');
        } else {
          b.writeln('$px $py l');
        }
      }
      b.writeln('S');
    }

    b.writeln('Q');
  }

  void _drawHarmonicsHistogram(
    StringBuffer b, {
    required PedagogicalSessionData session,
    required double x,
    required double y,
    required double w,
    required double h,
  }) {
    b.writeln('q');
    b.writeln('0.985 0.988 0.995 rg');
    b.writeln('$x $y $w $h re f');
    b.writeln('0.82 0.86 0.9 RG 1 w');
    b.writeln('$x $y $w $h re S');

    b.writeln('BT');
    b.writeln('/F2 9.5 Tf');
    b.writeln('0.15 0.2 0.3 rg');
    b.writeln('${x + 12} ${y + h - 16} Td');
    b.writeln(
      '(${_sanitize("DISTRIBUCION DE ENERGIA ARMONICA (SERIE DE FOURIER h1 - h8)")}) Tj',
    );
    b.writeln('ET');

    final ratios = session.harmonicRatios;
    if (!session.hasSpectralTelemetry || ratios.isEmpty) {
      b.writeln('BT');
      b.writeln('/F1 9 Tf');
      b.writeln('0.45 0.5 0.55 rg');
      b.writeln('${x + 12} ${y + (h / 2) - 4} Td');
      b.writeln(
        '(${_sanitize("Sin telemetria espectral medida en esta sesion")}) Tj',
      );
      b.writeln('ET');
      b.writeln('Q');
      return;
    }

    final count = math.min(8, ratios.length);
    final plotX = x + 30.0;
    final plotY = y + 20.0;
    final plotW = w - 50.0;
    final plotH = h - 45.0;
    final barW = (plotW / 8.0) * 0.55;
    final stepX = plotW / 8.0;

    for (int i = 0; i < count; i++) {
      final ratio = ratios[i].clamp(0.0, 1.0);
      final bx = plotX + (i * stepX) + (stepX - barW) / 2.0;
      final bh = math.max(2.0, ratio * plotH);

      b.writeln('0.2 0.6 0.85 rg');
      b.writeln('$bx $plotY $barW $bh re f');

      b.writeln('BT');
      b.writeln('/F1 7.5 Tf');
      b.writeln('0.4 0.45 0.5 rg');
      b.writeln('${bx + 2} ${plotY - 11} Td');
      b.writeln('(${_sanitize("h${i + 1}")}) Tj');
      b.writeln('ET');
    }

    b.writeln('Q');
  }

  void _drawDiagnosticBox(
    StringBuffer b, {
    required PedagogicalSessionData session,
    required double x,
    required double y,
    required double w,
    required double h,
  }) {
    b.writeln('q');
    b.writeln('0.96 0.975 0.985 rg');
    b.writeln('$x $y $w $h re f');
    b.writeln('0.8 0.85 0.9 RG 1 w');
    b.writeln('$x $y $w $h re S');

    b.writeln('BT');
    b.writeln('/F2 10 Tf');
    b.writeln('0.12 0.18 0.28 rg');
    b.writeln('${x + 14} ${y + h - 18} Td');
    b.writeln(
      '(${_sanitize("DIAGNOSTICO PEDAGOGICO FORMATIVO Y PAUTAS TECNICAS")}) Tj',
    );
    b.writeln('ET');

    final diagnosticLines = PedagogicalPdfDocumentCompiler.wrapLines(
      session.pedagogicalDiagnostic,
      maxChars: 85,
    );
    double cursorY = y + h - 36;
    const double lineStep = 12.0;
    final double minY = y + 10.0;

    b.writeln('BT');
    b.writeln('/F1 8.5 Tf');
    b.writeln('0.25 0.3 0.35 rg');
    for (int i = 0; i < diagnosticLines.length && cursorY >= minY; i++) {
      b.writeln('1 0 0 1 ${x + 14} $cursorY Tm');
      b.writeln('(${_sanitize(diagnosticLines[i])}) Tj');
      cursorY -= lineStep;
    }

    cursorY -= 8.0;
    if (cursorY >= minY) {
      b.writeln('/F2 8.5 Tf');
      b.writeln('0.15 0.2 0.3 rg');
      b.writeln('1 0 0 1 ${x + 14} $cursorY Tm');
      b.writeln('(${_sanitize("Prescripciones de Estudio Focalizado:")}) Tj');
      cursorY -= 14.0;
    }

    b.writeln('/F1 8 Tf');
    b.writeln('0.3 0.35 0.4 rg');
    for (
      int i = 0;
      i < session.recommendations.length && cursorY >= minY;
      i++
    ) {
      final recLines = PedagogicalPdfDocumentCompiler.wrapLines(
        '- ${session.recommendations[i]}',
        maxChars: 85,
      );
      for (int j = 0; j < recLines.length && cursorY >= minY; j++) {
        final lineText = j == 0 ? recLines[j] : '  ${recLines[j]}';
        b.writeln('1 0 0 1 ${x + 14} $cursorY Tm');
        b.writeln('(${_sanitize(lineText)}) Tj');
        cursorY -= lineStep;
      }
      cursorY -= 2.0;
    }
    b.writeln('ET');
    b.writeln('Q');
  }
}
