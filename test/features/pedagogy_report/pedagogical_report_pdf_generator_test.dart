import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy_report/domain/pedagogical_report_models.dart';
import 'package:tunner/features/pedagogy_report/infrastructure/pedagogical_report_pdf_generator.dart';

void main() {
  group('PedagogicalReportModels Unit Tests', () {
    test('PedagogicalSessionData.sample creates consistent domain data', () {
      final session = PedagogicalSessionData.sample(
        accuracy: 94.0,
        avgCents: 0.8,
        stabilityDelta: 3.2,
        centroid: 910.0,
        bpm: 104.0,
        jitter: 9.8,
      );

      expect(session.tuningAccuracyPercentage, 94.0);
      expect(session.averageCentsDeviation, 0.8);
      expect(session.centsStabilityDelta, 3.2);
      expect(session.spectralCentroidHz, 910.0);
      expect(session.rhythmMeanBpm, 104.0);
      expect(session.rhythmJitterMs, 9.8);
      expect(session.masteryLevel, 'Virtuoso / Conservatorio');
      expect(session.timedPitchSamples.length, 61);
      expect(session.recommendations.isNotEmpty, true);
    });

    test('PedagogicalSessionData JSON serialization and roundtrip', () {
      final sample = PedagogicalSessionData.sample();
      final jsonMap = sample.toJson();
      final restored = PedagogicalSessionData.fromJson(jsonMap);

      expect(restored.sessionTitle, sample.sessionTitle);
      expect(
        restored.tuningAccuracyPercentage,
        sample.tuningAccuracyPercentage,
      );
      expect(restored.averageCentsDeviation, sample.averageCentsDeviation);
      expect(restored.masteryLevel, sample.masteryLevel);
      expect(
        restored.timedPitchSamples.length,
        sample.timedPitchSamples.length,
      );
      expect(restored.recommendations.length, sample.recommendations.length);
    });

    test('PedagogicalReportConfig copyWith and serialization', () {
      const config = PedagogicalReportConfig(
        studentName: 'Ana Maria Lopez',
        instrument: 'Violin',
        institution: 'Conservatorio Nacional',
      );

      final updated = config.copyWith(
        instrument: 'Viola',
        includeCertificate: false,
      );

      expect(updated.studentName, 'Ana Maria Lopez');
      expect(updated.instrument, 'Viola');
      expect(updated.institution, 'Conservatorio Nacional');
      expect(updated.includeCertificate, false);

      final jsonMap = updated.toJson();
      final fromJson = PedagogicalReportConfig.fromJson(jsonMap);
      expect(fromJson.studentName, updated.studentName);
      expect(fromJson.instrument, updated.instrument);
      expect(fromJson.includeCertificate, false);
    });
  });

  group('PedagogicalReportPdfGenerator ISO 32000-1 Compliance Tests', () {
    const generator = PedagogicalReportPdfGenerator();

    test('Generates valid 2-page PDF document when certificate is enabled', () {
      final session = PedagogicalSessionData.sample();
      const config = PedagogicalReportConfig(
        studentName: 'Carlos Ramirez',
        instrument: 'Flauta Traversa',
        institution: 'Academia Filarmonica',
        includeCertificate: true,
      );

      final pdfBytes = generator.generateReportPdf(
        session: session,
        config: config,
      );

      expect(pdfBytes.isNotEmpty, true);
      expect(pdfBytes.length, greaterThan(3000));

      final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);

      // Verificación de cabecera PDF 1.4
      expect(rawPdf.startsWith('%PDF-1.4'), true);

      // Verificación de estructura de catálogo y páginas
      expect(rawPdf.contains('/Type /Catalog'), true);
      expect(rawPdf.contains('/Type /Pages'), true);
      expect(rawPdf.contains('/Count 2'), true);

      // Verificación de metadatos Info
      expect(
        rawPdf.contains('/Title (Informe Pedagogico - Carlos Ramirez)'),
        true,
      );
      expect(
        rawPdf.contains(
          '/Producer (Tunner Pedagogical Report Generator ISO 32000-1)',
        ),
        true,
      );

      // Verificación de tabla xref y trailer
      expect(rawPdf.contains('xref'), true);
      expect(rawPdf.contains('trailer'), true);
      expect(rawPdf.contains('/Root 1 0 R'), true);
      expect(rawPdf.trim().endsWith('%%EOF'), true);
    });

    test('Generates single-page PDF document when certificate is disabled', () {
      final session = PedagogicalSessionData.sample();
      const config = PedagogicalReportConfig(
        studentName: 'Lucia Gomez',
        includeCertificate: false,
      );

      final pdfBytes = generator.generateReportPdf(
        session: session,
        config: config,
      );

      final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);

      // Con certificado deshabilitado, el árbol debe tener exactamente 1 página
      expect(rawPdf.contains('/Count 1'), true);
      expect(rawPdf.trim().endsWith('%%EOF'), true);
    });

    test(
      'Sanitizes accents and special characters without corrupting PDF stream',
      () {
        final session = PedagogicalSessionData.sample();
        const config = PedagogicalReportConfig(
          studentName: 'Andrés Peña (Violín & Flauta)',
          institution: 'Conservatorio de Música',
        );

        final pdfBytes = generator.generateReportPdf(
          session: session,
          config: config,
        );

        final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);
        // Las tildes deben haber sido transliteradas de forma segura y los paréntesis escapados
        expect(rawPdf.contains('Andres Pena \\(Violin & Flauta\\)'), true);
        expect(rawPdf.contains('Conservatorio de Musica'), true);
      },
    );

    test(
      'Report with no telemetry renders unmeasured labels instead of fabricated 120 BPM or spectral metrics',
      () {
        final session = PedagogicalSessionData(
          sessionTitle: 'Sesion sin telemetria',
          sessionDate: DateTime.utc(2026, 12, 17),
          duration: const Duration(minutes: 3),
          totalEvaluatedNotes: 10,
          inTuneNotesCount: 8,
          tuningAccuracyPercentage: 80.0,
          averageCentsDeviation: 3.5,
          centsStabilityDelta: 2.1,
          spectralCentroidHz: null,
          thdPercentage: null,
          harmonicRatios: const [],
          rhythmMeanBpm: null,
          rhythmJitterMs: null,
          timedPitchSamples: const [],
          masteryLevel: 'Avanzado',
          pedagogicalDiagnostic: 'Diagnostico base.',
          recommendations: const ['Rec 1'],
        );

        final pdfBytes = generator.generateReportPdf(
          session: session,
          config: const PedagogicalReportConfig(studentName: 'Estudiante Test'),
        );
        final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);

        expect(session.hasTempoTelemetry, isFalse);
        expect(session.hasSpectralTelemetry, isFalse);
        expect(rawPdf.contains('120 BPM'), isFalse);
        expect(rawPdf.contains('Tempo: No medido'), isTrue);
        expect(rawPdf.contains('No medido'), isTrue);
        expect(rawPdf.contains('Sin telemetria espectral'), isTrue);
        expect(
          rawPdf.contains('Sin telemetria espectral medida en esta sesion'),
          isTrue,
        );
      },
    );

    test('Report with real measured 120 BPM renders 120 BPM as measured', () {
      final session = PedagogicalSessionData(
        sessionTitle: 'Sesion 120 BPM real',
        sessionDate: DateTime.utc(2026, 12, 17),
        duration: const Duration(minutes: 4),
        totalEvaluatedNotes: 20,
        inTuneNotesCount: 18,
        tuningAccuracyPercentage: 90.0,
        averageCentsDeviation: 1.5,
        centsStabilityDelta: 1.0,
        spectralCentroidHz: null,
        thdPercentage: null,
        harmonicRatios: const [],
        rhythmMeanBpm: 120.0,
        rhythmJitterMs: 8.5,
        timedPitchSamples: const [],
        masteryLevel: 'Virtuoso / Conservatorio',
        pedagogicalDiagnostic: 'Pulso estable a 120 BPM.',
        recommendations: const ['Continuar'],
      );

      final pdfBytes = generator.generateReportPdf(
        session: session,
        config: const PedagogicalReportConfig(studentName: 'Estudiante 120'),
      );
      final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);

      expect(session.hasTempoTelemetry, isTrue);
      expect(rawPdf.contains('Tempo: 120 BPM'), isTrue);
      expect(rawPdf.contains('8.5 ms'), isTrue);
    });

    test(
      'Legacy report JSON with omitted telemetry fields distinguishes absent vs measured',
      () {
        final legacyJson = <String, dynamic>{
          'sessionTitle': 'Legacy Session',
          'sessionDate': '2025-05-01T10:00:00.000Z',
          'durationSeconds': 120,
          'totalEvaluatedNotes': 12,
          'inTuneNotesCount': 9,
          'tuningAccuracyPercentage': 75.0,
          'averageCentsDeviation': 4.0,
          'centsStabilityDelta': 3.0,
          'masteryLevel': 'Intermedio',
          'pedagogicalDiagnostic': 'Legacy diagnostic',
          'recommendations': ['Practicar escalas'],
        };

        final restored = PedagogicalSessionData.fromJson(legacyJson);
        expect(restored.rhythmMeanBpm, isNull);
        expect(restored.rhythmJitterMs, isNull);
        expect(restored.spectralCentroidHz, isNull);
        expect(restored.thdPercentage, isNull);
        expect(restored.harmonicRatios, isEmpty);
        expect(restored.hasTempoTelemetry, isFalse);
        expect(restored.hasSpectralTelemetry, isFalse);

        final pdfBytes = generator.generateReportPdf(
          session: restored,
          config: const PedagogicalReportConfig(studentName: 'Legacy User'),
        );
        final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);
        expect(rawPdf.contains('120 BPM'), isFalse);
        expect(rawPdf.contains('Tempo: No medido'), isTrue);
        expect(rawPdf.contains('Sin telemetria espectral'), isTrue);
      },
    );

    test(
      'Valid spectral telemetry is preserved across JSON roundtrip and PDF output',
      () {
        final session = PedagogicalSessionData(
          sessionTitle: 'Sesion Espectral',
          sessionDate: DateTime.utc(2026, 12, 17),
          duration: const Duration(minutes: 5),
          totalEvaluatedNotes: 30,
          inTuneNotesCount: 27,
          tuningAccuracyPercentage: 90.0,
          averageCentsDeviation: 1.2,
          centsStabilityDelta: 0.9,
          spectralCentroidHz: 1120.0,
          thdPercentage: 6.4,
          harmonicRatios: const [1.0, 0.72, 0.41, 0.18],
          rhythmMeanBpm: 98.0,
          rhythmJitterMs: 7.2,
          timedPitchSamples: const [],
          masteryLevel: 'Virtuoso / Conservatorio',
          pedagogicalDiagnostic: 'Timbre rico.',
          recommendations: const ['Mantener apoyo'],
        );

        final restored = PedagogicalSessionData.fromJson(session.toJson());
        expect(restored.hasSpectralTelemetry, isTrue);
        expect(restored.spectralCentroidHz, 1120.0);
        expect(restored.thdPercentage, 6.4);
        expect(restored.harmonicRatios, const [1.0, 0.72, 0.41, 0.18]);

        final pdfBytes = generator.generateReportPdf(
          session: restored,
          config: const PedagogicalReportConfig(studentName: 'Clara Schumann'),
        );
        final rawPdf = utf8.decode(pdfBytes, allowMalformed: true);
        expect(rawPdf.contains('1120 Hz'), isTrue);
        expect(rawPdf.contains('THD: 6.4%'), isTrue);
        expect(rawPdf.contains('Tempo: 98 BPM'), isTrue);
        expect(
          rawPdf.contains('Sin telemetria espectral medida en esta sesion'),
          isFalse,
        );
      },
    );
  });
}
