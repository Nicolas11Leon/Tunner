import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/dj_deck_entity.dart';
import '../domain/dj_transition_sfx_synthesizer.dart';
import 'dj_cached_custom_paint.dart';
import 'dj_parallel_waveform_painter.dart';
import 'dj_waveform_render_cache.dart';

/// Shared zoom control and isolated waveform painting for both decks.
class DjZoomableWaveform extends StatefulWidget {
  final DjDeckEntity deckA;
  final DjDeckEntity deckB;
  final List<SpectralWaveformBucket> waveformA;
  final List<SpectralWaveformBucket> waveformB;

  const DjZoomableWaveform({
    super.key,
    required this.deckA,
    required this.deckB,
    required this.waveformA,
    required this.waveformB,
  });

  @override
  State<DjZoomableWaveform> createState() => _DjZoomableWaveformState();
}

class _DjZoomableWaveformState extends State<DjZoomableWaveform> {
  double _zoomPosition = 0;
  late DjWaveformRenderCache _cacheA;
  late DjWaveformRenderCache _cacheB;

  @override
  void initState() {
    super.initState();
    _cacheA = DjWaveformRenderCache(widget.waveformA);
    _cacheB = DjWaveformRenderCache(widget.waveformB);
  }

  @override
  void didUpdateWidget(covariant DjZoomableWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.waveformA, widget.waveformA)) {
      _cacheA = DjWaveformRenderCache(widget.waveformA);
    }
    if (!identical(oldWidget.waveformB, widget.waveformB)) {
      _cacheB = DjWaveformRenderCache(widget.waveformB);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zoom = math.pow(16, _zoomPosition).toDouble();
    return Column(
      children: [
        Expanded(
          child: RepaintBoundary(
            child: DjCachedCustomPaint(
              painterBuilder: (textLayoutCache) => DjParallelWaveformPainter(
                deckA: widget.deckA,
                deckB: widget.deckB,
                waveformA: widget.waveformA,
                waveformB: widget.waveformB,
                cacheA: _cacheA,
                cacheB: _cacheB,
                zoom: zoom,
                textLayoutCache: textLayoutCache,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 24,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '${zoom.toStringAsFixed(1)}x',
                style: const TextStyle(fontSize: 10),
              ),
              SizedBox(
                width: 110,
                child: Slider(
                  value: _zoomPosition,
                  label: '${zoom.toStringAsFixed(1)}x',
                  onChanged: (value) => setState(() => _zoomPosition = value),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
