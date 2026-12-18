import 'dart:math' as math;

/// Display layout mode for score reading and editing.
enum ScoreViewMode { pageView, continuousScrollView }

/// Horizontal geometry span of a single measure in continuous scroll layout.
class ScoreMeasureSpan {
  final int measureIndex;
  final double startX;
  final double width;
  final int pageIndex;

  const ScoreMeasureSpan({
    required this.measureIndex,
    required this.startX,
    required this.width,
    required this.pageIndex,
  });

  double get endX => startX + width;
}

/// Pure layout & playhead-tracking math for continuous horizontal Scroll View
/// and paginated Page View.
class ScoreScrollViewLayout {
  final ScoreViewMode mode;
  final List<ScoreMeasureSpan> spans;
  final double totalWidth;

  const ScoreScrollViewLayout({
    required this.mode,
    required this.spans,
    required this.totalWidth,
  });

  factory ScoreScrollViewLayout.compute({
    required int measureCount,
    required ScoreViewMode mode,
    double measureWidth = 180.0,
    double leadingClefMargin = 48.0,
    int measuresPerPage = 8,
  }) {
    final safeCount = math.max(0, measureCount);
    final safeWidth = math.max(60.0, measureWidth);
    final safePerPage = math.max(1, measuresPerPage);

    final spans = <ScoreMeasureSpan>[];
    double cursorX = leadingClefMargin;
    for (int i = 0; i < safeCount; i++) {
      spans.add(
        ScoreMeasureSpan(
          measureIndex: i,
          startX: cursorX,
          width: safeWidth,
          pageIndex: i ~/ safePerPage,
        ),
      );
      cursorX += safeWidth;
    }

    return ScoreScrollViewLayout(
      mode: mode,
      spans: List.unmodifiable(spans),
      totalWidth: cursorX + 24.0,
    );
  }

  /// Returns exact horizontal playhead X for [measureIndex] and [measureFraction] (`0..1`).
  double playheadX({
    required int measureIndex,
    required double measureFraction,
  }) {
    if (spans.isEmpty) return 0.0;
    final safeIdx = measureIndex.clamp(0, spans.length - 1);
    final span = spans[safeIdx];
    return span.startX + (span.width * measureFraction.clamp(0.0, 1.0));
  }

  /// Computes target horizontal scroll offset to keep the playhead near
  /// `leadRatio` (default 30%) of [viewportWidth] without overscrolling.
  double targetScrollOffset({
    required int measureIndex,
    required double measureFraction,
    required double viewportWidth,
    double leadRatio = 0.30,
  }) {
    if (viewportWidth <= 0.0 || totalWidth <= viewportWidth) return 0.0;
    final maxScroll = math.max(0.0, totalWidth - viewportWidth);
    final x = playheadX(
      measureIndex: measureIndex,
      measureFraction: measureFraction,
    );
    return (x - (viewportWidth * leadRatio)).clamp(0.0, maxScroll);
  }
}
