import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/score_loop_drag_selector.dart';

/// Interactive horizontal drag strip allowing users to select an A-B measure
/// loop range directly over score measures.
class ScoreLoopDragBar extends StatefulWidget {
  final int measureCount;
  final double measureWidth;
  final ScoreMeasureLoopRange? initialRange;
  final void Function(int startMeasure, int endMeasure)? onLoopSelected;
  final VoidCallback? onLoopCleared;

  const ScoreLoopDragBar({
    super.key,
    required this.measureCount,
    this.measureWidth = 56.0,
    this.initialRange,
    this.onLoopSelected,
    this.onLoopCleared,
  });

  @override
  State<ScoreLoopDragBar> createState() => _ScoreLoopDragBarState();
}

class _ScoreLoopDragBarState extends State<ScoreLoopDragBar> {
  final ScoreLoopDragSession _session = ScoreLoopDragSession();
  ScoreMeasureLoopRange? _committed;

  @override
  void initState() {
    super.initState();
    _committed = _sanitizeRange(widget.initialRange, widget.measureCount);
  }

  @override
  void didUpdateWidget(covariant ScoreLoopDragBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRange != oldWidget.initialRange) {
      _committed = _sanitizeRange(widget.initialRange, widget.measureCount);
    } else if (_committed != null &&
        _sanitizeRange(_committed, widget.measureCount) == null) {
      _committed = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onLoopCleared?.call();
      });
    }
  }

  static ScoreMeasureLoopRange? _sanitizeRange(
    ScoreMeasureLoopRange? range,
    int measureCount,
  ) {
    if (range == null || measureCount <= 0) return null;
    if (range.startMeasureIndex < 0 || range.endMeasureIndex >= measureCount) {
      return null;
    }
    return range;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final activeRange = _session.previewRange ?? _committed;
    final totalWidth = widget.measureCount * widget.measureWidth;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StudioIcon(
              StudioIconId.transportLoop,
              size: 14,
              color: activeRange != null
                  ? tokens.accentPrimary
                  : tokens.textMuted,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 6),
            Text(
              activeRange != null
                  ? 'Bucle A-B: C.${activeRange.startMeasureIndex + 1} - C.${activeRange.endMeasureIndex + 1}'
                  : 'Arrastra sobre los compases para Bucle A-B',
              style: TextStyle(
                color: activeRange != null
                    ? tokens.accentPrimary
                    : tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_committed != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  setState(() => _committed = null);
                  widget.onLoopCleared?.call();
                },
                child: const Text('Limpiar'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        GestureDetector(
          key: const ValueKey('score_loop_drag_surface'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) {
            setState(() {
              _session.beginDrag(
                d.localPosition.dx,
                measureWidth: widget.measureWidth,
                measureCount: widget.measureCount,
              );
            });
          },
          onHorizontalDragUpdate: (d) {
            setState(() {
              _session.updateDrag(
                d.localPosition.dx,
                measureWidth: widget.measureWidth,
                measureCount: widget.measureCount,
              );
            });
          },
          onHorizontalDragEnd: (_) {
            final committed = _session.endDrag();
            if (committed != null) {
              setState(() => _committed = committed);
              widget.onLoopSelected?.call(
                committed.startMeasureIndex,
                committed.endMeasureIndex,
              );
            }
          },
          child: SizedBox(
            width: totalWidth,
            height: 32,
            child: Row(
              children: [
                for (int i = 0; i < widget.measureCount; i++)
                  _buildMeasureSlot(
                    index: i,
                    tokens: tokens,
                    isInLoop:
                        activeRange != null &&
                        i >= activeRange.startMeasureIndex &&
                        i <= activeRange.endMeasureIndex,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMeasureSlot({
    required int index,
    required StudioDesignTokens tokens,
    required bool isInLoop,
  }) {
    return Container(
      width: widget.measureWidth,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isInLoop
            ? tokens.accentPrimary.withValues(alpha: 0.24)
            : tokens.inputSurface,
        border: Border.all(
          color: isInLoop ? tokens.accentPrimary : tokens.borderHairline,
        ),
      ),
      child: Text(
        '${index + 1}',
        style: TextStyle(
          color: isInLoop ? tokens.accentPrimary : tokens.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
