import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/score_scroll_view_layout.dart';

/// Toggleable Continuous Scroll View / Page View container for horizontal score
/// reading and live playhead tracking.
class ScoreContinuousScrollView extends StatefulWidget {
  final int measureCount;
  final int activeMeasureIndex;
  final double activeMeasureFraction;
  final ScoreViewMode initialMode;
  final ValueChanged<ScoreViewMode>? onModeChanged;
  final ValueChanged<int>? onMeasureTap;

  const ScoreContinuousScrollView({
    super.key,
    required this.measureCount,
    this.activeMeasureIndex = 0,
    this.activeMeasureFraction = 0.0,
    this.initialMode = ScoreViewMode.continuousScrollView,
    this.onModeChanged,
    this.onMeasureTap,
  });

  @override
  State<ScoreContinuousScrollView> createState() =>
      _ScoreContinuousScrollViewState();
}

class _ScoreContinuousScrollViewState extends State<ScoreContinuousScrollView> {
  late ScoreViewMode _mode;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void didUpdateWidget(covariant ScoreContinuousScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_mode == ScoreViewMode.continuousScrollView &&
        _scrollController.hasClients &&
        (oldWidget.activeMeasureIndex != widget.activeMeasureIndex ||
            oldWidget.activeMeasureFraction != widget.activeMeasureFraction)) {
      final layout = ScoreScrollViewLayout.compute(
        measureCount: widget.measureCount,
        mode: _mode,
      );
      final target = layout.targetScrollOffset(
        measureIndex: widget.activeMeasureIndex,
        measureFraction: widget.activeMeasureFraction,
        viewportWidth: _scrollController.position.viewportDimension,
      );
      _scrollController.jumpTo(target);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _setMode(ScoreViewMode next) {
    if (_mode == next) return;
    setState(() => _mode = next);
    widget.onModeChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final layout = ScoreScrollViewLayout.compute(
      measureCount: widget.measureCount,
      mode: _mode,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.moduleScoreSheet,
                size: 16,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _mode == ScoreViewMode.continuousScrollView
                      ? 'Vista Continua (Scroll View)'
                      : 'Vista por Páginas (Page View)',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ChoiceChip(
                label: const Text('Scroll'),
                selected: _mode == ScoreViewMode.continuousScrollView,
                onSelected: (_) => _setMode(ScoreViewMode.continuousScrollView),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Página'),
                selected: _mode == ScoreViewMode.pageView,
                onSelected: (_) => _setMode(ScoreViewMode.pageView),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_mode == ScoreViewMode.continuousScrollView)
            SizedBox(
              height: 64,
              child: SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: layout.totalWidth,
                  child: Row(
                    children: [
                      const SizedBox(width: 48),
                      for (final span in layout.spans)
                        _MeasureCell(
                          span: span,
                          isActive:
                              span.measureIndex == widget.activeMeasureIndex,
                          tokens: tokens,
                          onTap: widget.onMeasureTap == null
                              ? null
                              : () => widget.onMeasureTap!(span.measureIndex),
                        ),
                    ],
                  ),
                ),
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final span in layout.spans)
                  _MeasureCell(
                    span: span,
                    isActive: span.measureIndex == widget.activeMeasureIndex,
                    tokens: tokens,
                    compactWidth: 72,
                    onTap: widget.onMeasureTap == null
                        ? null
                        : () => widget.onMeasureTap!(span.measureIndex),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MeasureCell extends StatelessWidget {
  final ScoreMeasureSpan span;
  final bool isActive;
  final StudioDesignTokens tokens;
  final double? compactWidth;
  final VoidCallback? onTap;

  const _MeasureCell({
    required this.span,
    required this.isActive,
    required this.tokens,
    this.compactWidth,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: compactWidth ?? span.width,
        height: 52,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isActive
              ? tokens.accentPrimary.withValues(alpha: 0.16)
              : tokens.inputSurface,
          border: Border(
            right: BorderSide(color: tokens.borderHairline),
            top: BorderSide(
              color: isActive ? tokens.accentPrimary : tokens.borderHairline,
              width: isActive ? 2.0 : 1.0,
            ),
            bottom: BorderSide(color: tokens.borderHairline),
          ),
        ),
        child: Text(
          'M${span.measureIndex + 1}',
          style: TextStyle(
            color: isActive ? tokens.accentPrimary : tokens.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
