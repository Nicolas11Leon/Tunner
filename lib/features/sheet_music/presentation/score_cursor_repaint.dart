import 'dart:async';

import 'package:flutter/widgets.dart';

import '../domain/score_playback_coordinator.dart';

/// Repaints the cursor layer at display frequency while transport is running.
class ScoreCursorRepaint extends StatefulWidget {
  final ScorePlaybackCoordinator coordinator;
  final Widget Function(BuildContext context, Listenable repaint) builder;

  const ScoreCursorRepaint({
    super.key,
    required this.coordinator,
    required this.builder,
  });

  @override
  State<ScoreCursorRepaint> createState() => _ScoreCursorRepaintState();
}

class _ScoreCursorRepaintState extends State<ScoreCursorRepaint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  void _sync() {
    if (widget.coordinator.isPlaying && !_ticker.isAnimating) {
      unawaited(_ticker.repeat());
    } else if (!widget.coordinator.isPlaying && _ticker.isAnimating) {
      _ticker.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ScoreCursorRepaint oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _ticker);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
