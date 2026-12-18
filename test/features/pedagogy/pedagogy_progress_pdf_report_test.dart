import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/pedagogy_progress_pdf_report.dart';

void main() {
  test(
    'PedagogyProgressPdfReport generates valid PDF bytes in Isolate',
    () async {
      final bytes = await PedagogyProgressPdfReport.generateInIsolate(
        studentName: 'Alex',
        points: const [
          PedagogySessionPoint(
            label: 'Day 1',
            pitchAccuracyPercent: 84.5,
            rhythmAccuracyPercent: 91.0,
          ),
        ],
      );
      final text = ascii.decode(bytes, allowInvalid: true);
      expect(text.startsWith('%PDF-1.4'), isTrue);
      expect(text.contains('%%EOF'), isTrue);
      expect(text.contains('Alex'), isTrue);
    },
  );
}
