import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/dj_transition_sfx_synthesizer.dart';
import '../domain/dj_deck_entity.dart';
import '../domain/dj_phase_alignment.dart';
import 'dj_cached_custom_paint.dart';
import 'dj_waveform_render_cache.dart';

/// 60/120 FPS Dual Parallel RGB Spectral Waveform & Beatgrid Phase Meter Painter.
///
/// Colors spectral bands like industry hardware (CDJ-3000 / Rekordbox / Serato):
/// - Red/Orange: Bass & Kick (< 220 Hz)
/// - Green: Midrange & Vocals (220 Hz - 3.8 kHz)
/// - Cyan/Blue: Highs & Hi-Hats (> 3.8 kHz)
class DjParallelWaveformPainter extends CustomPainter {
  final StudioDesignTokens tokens;
  final DjDeckEntity deckA;
  final DjDeckEntity deckB;
  final List<SpectralWaveformBucket> waveformA;
  final List<SpectralWaveformBucket> waveformB;
  final DjTextLayoutCache? textLayoutCache;
  final DjWaveformRenderCache? cacheA;
  final DjWaveformRenderCache? cacheB;
  final double zoom;

  const DjParallelWaveformPainter({
    this.tokens = StudioDesignTokens.studioOledMonochrome,
    required this.deckA,
    required this.deckB,
    required this.waveformA,
    required this.waveformB,
    this.textLayoutCache,
    this.cacheA,
    this.cacheB,
    this.zoom = 1,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // Background studio slate
    final bgRect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(10)),
      Paint()..color = tokens.inputSurface,
    );

    final double phaseMeterHeight = math.min(24.0, size.height);
    final double laneHeight = math.max(
      0.0,
      (size.height - phaseMeterHeight - 6.0) / 2.0,
    );

    // 1. Phase Alignment Meter at top
    _paintPhaseMeter(canvas, Rect.fromLTWH(0, 0, size.width, phaseMeterHeight));

    if (laneHeight > 0.0) {
      // 2. Deck A Waveform Lane
      final rectA = Rect.fromLTWH(
        0,
        phaseMeterHeight + 2.0,
        size.width,
        laneHeight,
      );
      _paintWaveformLane(
        canvas,
        rectA,
        deckA,
        cacheA ?? DjWaveformRenderCache(waveformA),
        tokens.accentSuccess,
      );

      // Divider line
      canvas.drawLine(
        Offset(0, phaseMeterHeight + laneHeight + 3.0),
        Offset(size.width, phaseMeterHeight + laneHeight + 3.0),
        Paint()
          ..color = tokens.borderHairline
          ..strokeWidth = 1.0,
      );

      // 3. Deck B Waveform Lane
      final rectB = Rect.fromLTWH(
        0,
        phaseMeterHeight + laneHeight + 5.0,
        size.width,
        laneHeight,
      );
      _paintWaveformLane(
        canvas,
        rectB,
        deckB,
        cacheB ?? DjWaveformRenderCache(waveformB),
        tokens.accentPrimary,
      );
    }

    canvas.restore();
  }

  void _paintPhaseMeter(Canvas canvas, Rect rect) {
    if (rect.width <= 0 || rect.height <= 0) return;
    canvas.drawRect(rect, Paint()..color = tokens.panelBackground);

    final alignment = DjPhaseAlignment.between(deckA, deckB);
    final label = alignment == null
        ? 'Fase —'
        : 'B ${alignment.differenceMs >= 0 ? '+' : ''}${alignment.differenceMs.round()} ms';
    final color = alignment == null
        ? Colors.white38
        : alignment.isLocked
        ? tokens.accentSuccess
        : tokens.accentWarning;
    final style = TextStyle(
      color: color,
      fontSize: 10,
      fontFamily: 'monospace',
    );
    final tp =
        textLayoutCache?.obtain(
          text: label,
          style: style,
          direction: TextDirection.ltr,
        ) ??
        (TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
        )..layout());
    tp.paint(canvas, Offset(rect.left + 4, rect.center.dy - tp.height / 2));
    final meterLeft = rect.left + tp.width + 12;
    if (textLayoutCache == null) tp.dispose();
    final meterRight = rect.right - 8;
    if (meterRight <= meterLeft) return;
    final centerX = (meterLeft + meterRight) / 2;
    canvas.drawLine(
      Offset(centerX, rect.top + 3),
      Offset(centerX, rect.bottom - 3),
      Paint()
        ..color = Colors.white54
        ..strokeWidth = 1.5,
    );
    if (alignment == null) return;
    final indicatorX =
        centerX + alignment.differenceBeats * (meterRight - meterLeft);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(indicatorX, rect.center.dy),
          width: 10,
          height: 8,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = color,
    );
  }

  void _paintWaveformLane(
    Canvas canvas,
    Rect rect,
    DjDeckEntity deck,
    DjWaveformRenderCache cache,
    Color deckAccent,
  ) {
    if (rect.width <= 0 || rect.height <= 0) return;

    canvas.save();
    canvas.clipRect(rect);

    final centerY = rect.center.dy;
    final halfH = rect.height * 0.45;
    final viewport = DjWaveformViewport.following(
      deck.progressFraction,
      deck.durationMs > 0 ? zoom : 1,
    );
    double xAt(double fraction) =>
        rect.left + viewport.fractionAt(fraction) * rect.width;

    // Loop highlight region
    if (deck.isLoopActive && deck.durationMs > 0) {
      final startFrac = (deck.loopStartMs / deck.durationMs).clamp(0.0, 1.0);
      final endFrac = (deck.loopEndMs / deck.durationMs).clamp(0.0, 1.0);
      final loopRect = Rect.fromLTRB(
        xAt(startFrac).clamp(rect.left, rect.right),
        rect.top,
        xAt(endFrac).clamp(rect.left, rect.right),
        rect.bottom,
      );
      canvas.drawRect(
        loopRect,
        Paint()..color = tokens.accentWarning.withAlpha(45),
      );
    }

    if (cache.sourceLength > 0) {
      final level = cache.levelFor(viewport.span, rect.width);
      final bins = cache.levels[level];
      final group = 1 << level;
      final first = (viewport.start * cache.sourceLength / group).floor().clamp(
        0,
        bins.length - 1,
      );
      final last = (viewport.end * cache.sourceLength / group).ceil().clamp(
        0,
        bins.length,
      );
      final minBarH = math.min(2.0, halfH);
      final paint = Paint();
      for (var i = first; i < last; i++) {
        final bin = bins[i];
        final left = xAt(i * group / cache.sourceLength);
        final right = xAt(
          math.min((i + 1) * group, cache.sourceLength) / cache.sourceLength,
        );
        final height = (bin.peak * halfH).clamp(minBarH, halfH);
        paint.color = bin.color;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset((left + right) / 2, centerY),
            width: math.max(1.5, (right - left) * 0.72),
            height: height * 2,
          ),
          paint,
        );
      }
    }

    final grid = deck.beatGrid;
    if (grid.isValid && deck.durationMs > 0) {
      final first =
          ((viewport.start * deck.durationMs - grid.offsetMs) / grid.periodMs)
              .ceil();
      final last =
          ((viewport.end * deck.durationMs - grid.offsetMs) / grid.periodMs)
              .floor();
      final beatCount = last - first + 1;
      // Limit overdraw to approximately one line per two logical pixels.
      final minimumStride = math.max(
        1,
        (beatCount / math.max(1, rect.width / 2)).ceil(),
      );
      // When sparse, show aligned bar downbeats.
      final stride = minimumStride == 1 ? 1 : ((minimumStride + 3) ~/ 4) * 4;
      final start = stride == 1 ? first : first + (-first % stride);
      for (var beat = start; beat <= last; beat += stride) {
        final x = xAt(grid.timeAtBeat(beat) / deck.durationMs);
        final downbeat = beat % 4 == 0;
        canvas.drawLine(
          Offset(x, rect.top),
          Offset(x, rect.bottom),
          Paint()
            ..color = downbeat
                ? tokens.accentDanger.withAlpha(170)
                : Colors.white12
            ..strokeWidth = downbeat ? 1.5 : 0.8,
        );
      }
    }

    // Slip Mode phantom needle (if active)
    final playX = xAt(deck.progressFraction);
    if (deck.isSlipModeActive && deck.durationMs > 0) {
      final slipX = xAt(
        (deck.slipPositionMs / deck.durationMs).clamp(0.0, 1.0),
      );
      if (deck.slipPositionMs != deck.currentPositionMs) {
        final spanLeft = math.min(playX, slipX);
        final spanRight = math.max(playX, slipX);
        canvas.drawRect(
          Rect.fromLTRB(spanLeft, rect.top, spanRight, rect.bottom),
          Paint()..color = tokens.accentWarning.withAlpha(38),
        );
      }
      final ghostPaint = Paint()
        ..color = tokens.accentWarning
        ..strokeWidth = 2.0;
      const dashLen = 4.0;
      const gapLen = 3.0;
      for (double y = rect.top; y < rect.bottom; y += dashLen + gapLen) {
        final yEnd = math.min(y + dashLen, rect.bottom);
        canvas.drawLine(Offset(slipX, y), Offset(slipX, yEnd), ghostPaint);
      }
      final cap = Path()
        ..moveTo(slipX - 4, rect.top)
        ..lineTo(slipX + 4, rect.top)
        ..lineTo(slipX, rect.top + 6)
        ..close();
      canvas.drawPath(cap, Paint()..color = tokens.accentWarning);
    }

    // Playhead needle
    canvas.drawLine(
      Offset(playX, rect.top),
      Offset(playX, rect.bottom),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.0,
    );

    // Deck badge tag
    final label =
        'DECK ${deck.deckId}  ${deck.effectiveBpm.toStringAsFixed(1)} BPM  [${deck.effectiveCamelotKey.code}]';
    final style = TextStyle(
      color: deckAccent,
      fontSize: 9.5,
      fontWeight: FontWeight.bold,
      fontFamily: 'monospace',
      backgroundColor: tokens.canvasBackground.withValues(alpha: 0.67),
    );
    final tp =
        textLayoutCache?.obtain(
          text: label,
          style: style,
          direction: TextDirection.ltr,
        ) ??
        (TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
        )..layout());
    tp.paint(canvas, Offset(rect.left + 6, rect.top + 3));
    if (textLayoutCache == null) tp.dispose();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DjParallelWaveformPainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.zoom != zoom ||
        oldDelegate.cacheA != cacheA ||
        oldDelegate.cacheB != cacheB ||
        _deckPaintInputsChanged(oldDelegate.deckA, deckA) ||
        _deckPaintInputsChanged(oldDelegate.deckB, deckB) ||
        !identical(oldDelegate.waveformA, waveformA) ||
        !identical(oldDelegate.waveformB, waveformB);
  }
}

bool _deckPaintInputsChanged(DjDeckEntity oldDeck, DjDeckEntity deck) =>
    oldDeck.deckId != deck.deckId ||
    oldDeck.isPlaying != deck.isPlaying ||
    oldDeck.durationMs != deck.durationMs ||
    oldDeck.currentPositionMs != deck.currentPositionMs ||
    oldDeck.effectiveBpm != deck.effectiveBpm ||
    oldDeck.beatGridOffsetMs != deck.beatGridOffsetMs ||
    oldDeck.effectiveCamelotKey.code != deck.effectiveCamelotKey.code ||
    oldDeck.isLoopActive != deck.isLoopActive ||
    oldDeck.loopStartMs != deck.loopStartMs ||
    oldDeck.loopEndMs != deck.loopEndMs ||
    oldDeck.isSlipModeActive != deck.isSlipModeActive ||
    oldDeck.slipPositionMs != deck.slipPositionMs;
