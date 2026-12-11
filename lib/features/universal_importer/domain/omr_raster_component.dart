class OmrRasterComponent {
  final int minCol;
  final int maxCol;
  final int minRow;
  final int maxRow;
  final int pixelCount;
  final List<(int col, int row)> points;

  const OmrRasterComponent({
    required this.minCol,
    required this.maxCol,
    required this.minRow,
    required this.maxRow,
    required this.pixelCount,
    required this.points,
  });

  int get width => maxCol - minCol + 1;
  int get height => maxRow - minRow + 1;

  double vecMinY(int imgHeight) => ((imgHeight - 1) - maxRow).toDouble();
  double vecMaxY(int imgHeight) => ((imgHeight - 1) - minRow).toDouble();
  double vecCenterY(int imgHeight) =>
      (vecMinY(imgHeight) + vecMaxY(imgHeight)) / 2.0;
  double get centerX => (minCol + maxCol) / 2.0;
}
