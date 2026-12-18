import 'dart:math' as math;

/// Immutable A-B measure loop range (0-based inclusive).
class ScoreMeasureLoopRange {
  final int startMeasureIndex;
  final int endMeasureIndex;

  const ScoreMeasureLoopRange({
    required this.startMeasureIndex,
    required this.endMeasureIndex,
  });

  int get measureCount => (endMeasureIndex - startMeasureIndex) + 1;
}

/// Pure drag-to-select state machine for defining an A-B measure loop range
/// across horizontal measure coordinates.
class ScoreLoopDragSession {
  int? _anchorMeasure;
  int? _currentMeasure;

  bool get isDragging => _anchorMeasure != null;

  ScoreMeasureLoopRange? get previewRange {
    if (_anchorMeasure == null || _currentMeasure == null) return null;
    return ScoreMeasureLoopRange(
      startMeasureIndex: math.min(_anchorMeasure!, _currentMeasure!),
      endMeasureIndex: math.max(_anchorMeasure!, _currentMeasure!),
    );
  }

  static int measureIndexForX(
    double localX, {
    required double measureWidth,
    required int measureCount,
    double leadingOffset = 0.0,
  }) {
    if (measureCount <= 0 || measureWidth <= 0.0) return 0;
    final idx = ((localX - leadingOffset) / measureWidth).floor();
    return idx.clamp(0, measureCount - 1);
  }

  void beginDrag(
    double localX, {
    required double measureWidth,
    required int measureCount,
    double leadingOffset = 0.0,
  }) {
    final idx = measureIndexForX(
      localX,
      measureWidth: measureWidth,
      measureCount: measureCount,
      leadingOffset: leadingOffset,
    );
    _anchorMeasure = idx;
    _currentMeasure = idx;
  }

  void updateDrag(
    double localX, {
    required double measureWidth,
    required int measureCount,
    double leadingOffset = 0.0,
  }) {
    if (_anchorMeasure == null) return;
    _currentMeasure = measureIndexForX(
      localX,
      measureWidth: measureWidth,
      measureCount: measureCount,
      leadingOffset: leadingOffset,
    );
  }

  ScoreMeasureLoopRange? endDrag() {
    final range = previewRange;
    _anchorMeasure = null;
    _currentMeasure = null;
    return range;
  }
}
