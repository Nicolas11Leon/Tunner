import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/pitch_history_buffer.dart';

/// Gráfica de cents con ventana temporal ajustable.
class PitchHistoryGraph extends StatefulWidget {
  final String note;
  final double frequency;
  final double cents;
  final bool isListening;

  const PitchHistoryGraph({
    super.key,
    required this.note,
    required this.frequency,
    required this.cents,
    required this.isListening,
  });

  @override
  State<PitchHistoryGraph> createState() => _PitchHistoryGraphState();
}

class _PitchHistoryGraphState extends State<PitchHistoryGraph>
    with SingleTickerProviderStateMixin {
  final _history = PitchHistoryBuffer();
  final _clock = Stopwatch();
  final _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker;
  int _lastSlot = -1;
  int _windowSeconds = 5;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    if (widget.isListening) _start();
  }

  void _start() {
    _history.clear();
    _lastSlot = -1;
    _clock
      ..reset()
      ..start();
    unawaited(_ticker.start());
  }

  @override
  void didUpdateWidget(covariant PitchHistoryGraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isListening && !oldWidget.isListening) {
      _start();
    } else if (!widget.isListening && oldWidget.isListening) {
      _ticker.stop();
      _clock.stop();
    }
  }

  void _tick(Duration _) {
    final now = _clock.elapsed;
    final slot =
        now.inMicroseconds *
        PitchHistoryBuffer.samplesPerSecond ~/
        Duration.microsecondsPerSecond;
    if (slot == _lastSlot) return;
    _lastSlot = slot;
    final valid = widget.frequency.isFinite && widget.frequency > 0;
    _history.record(
      time: now,
      note: valid ? widget.note : null,
      cents: valid ? widget.cents : null,
    );
    _repaint.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Historial de desviación tonal en cents',
          child: SizedBox(
            height: 140,
            width: double.infinity,
            child: CustomPaint(
              painter: _PitchHistoryPainter(
                history: _history,
                repaint: _repaint,
                window: Duration(seconds: _windowSeconds),
                lineColor: colors.primary,
                gridColor: colors.outlineVariant,
                textColor: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Row(
          children: [
            Text('Ventana: $_windowSeconds s'),
            Expanded(
              child: Slider(
                value: _windowSeconds.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                label: '$_windowSeconds s',
                onChanged: (value) =>
                    setState(() => _windowSeconds = value.round()),
              ),
            ),
            IconButton(
              tooltip: 'Limpiar historial',
              icon: const Icon(Icons.clear),
              onPressed: () {
                _history.clear();
                _repaint.value++;
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _PitchHistoryPainter extends CustomPainter {
  final PitchHistoryBuffer history;
  final Duration window;
  final Color lineColor;
  final Color gridColor;
  final Color textColor;

  _PitchHistoryPainter({
    required this.history,
    required Listenable repaint,
    required this.window,
    required this.lineColor,
    required this.gridColor,
    required this.textColor,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 40 || size.height <= 16) return;
    final plot = Rect.fromLTRB(34, 8, size.width, size.height - 8);
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final cents in const [-50, 0, 50]) {
      final y = plot.center.dy - cents / 100 * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final label = TextPainter(
        text: TextSpan(
          text: cents > 0 ? '+$cents' : '$cents',
          style: TextStyle(color: textColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, y - label.height / 2));
      label.dispose();
    }
    final end = history.latestTime?.inMicroseconds;
    if (end == null) return;
    final span = window.inMicroseconds;
    final start = end - span;
    final path = Path();
    PitchHistorySample? previous;
    for (final sample in history.samples) {
      final cents = sample.cents;
      if (sample.time.inMicroseconds < start ||
          sample.note == null ||
          cents == null) {
        previous = null;
        continue;
      }
      final x =
          plot.left + (sample.time.inMicroseconds - start) / span * plot.width;
      final y = plot.center.dy - cents.clamp(-50.0, 50.0) / 100 * plot.height;
      if (previous == null ||
          previous.note != sample.note ||
          sample.time - previous.time > PitchHistoryBuffer.maxSegmentGap) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      previous = sample;
    }
    canvas.save();
    canvas.clipRect(plot);
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PitchHistoryPainter oldDelegate) =>
      history != oldDelegate.history ||
      window != oldDelegate.window ||
      lineColor != oldDelegate.lineColor ||
      gridColor != oldDelegate.gridColor ||
      textColor != oldDelegate.textColor;
}
