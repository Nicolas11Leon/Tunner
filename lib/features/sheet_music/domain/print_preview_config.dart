import 'dart:math' as math;

/// Supported standard print paper sizes (points: 72 pt = 1 inch).
enum PrintPaperSize {
  a4('A4 (210 x 297 mm)', 595.28, 841.89),
  letter('US Letter (8.5 x 11 in)', 612.0, 792.0);

  final String label;
  final double widthPt;
  final double heightPt;

  const PrintPaperSize(this.label, this.widthPt, this.heightPt);
}

/// Multi-page print layout summary computed for a paper size and rastral scale.
class PrintPreviewSummary {
  final PrintPaperSize paperSize;
  final double staffSpacePt;
  final int measuresPerSystem;
  final int systemsPerPage;
  final int totalPages;

  const PrintPreviewSummary({
    required this.paperSize,
    required this.staffSpacePt,
    required this.measuresPerSystem,
    required this.systemsPerPage,
    required this.totalPages,
  });
}

/// Pure pagination & rastral-size calculator for multi-page score print preview.
abstract final class PrintPreviewLayoutCalculator {
  static const double minStaffSpacePt = 5.0;
  static const double maxStaffSpacePt = 11.0;

  static PrintPreviewSummary compute({
    required int measureCount,
    required PrintPaperSize paperSize,
    double staffSpacePt = 8.0,
    double marginPt = 48.0,
  }) {
    final safeSpace = staffSpacePt.clamp(minStaffSpacePt, maxStaffSpacePt);
    final usableWidth = math.max(200.0, paperSize.widthPt - (marginPt * 2));
    final usableHeight = math.max(
      250.0,
      paperSize.heightPt - (marginPt * 2) - 64.0,
    );

    // Larger rastral staff size fits fewer measures per system and fewer systems per page.
    final measuresPerSystem = (usableWidth / (safeSpace * 15.0)).floor().clamp(
      2,
      6,
    );
    final systemStep = (safeSpace * 4.0) + (safeSpace * 7.5);
    final systemsPerPage = (usableHeight / systemStep).floor().clamp(1, 10);

    final safeMeasures = math.max(1, measureCount);
    final totalSystems =
        (safeMeasures + measuresPerSystem - 1) ~/ measuresPerSystem;
    final totalPages = math.max(
      1,
      (totalSystems + systemsPerPage - 1) ~/ systemsPerPage,
    );

    return PrintPreviewSummary(
      paperSize: paperSize,
      staffSpacePt: safeSpace,
      measuresPerSystem: measuresPerSystem,
      systemsPerPage: systemsPerPage,
      totalPages: totalPages,
    );
  }
}
