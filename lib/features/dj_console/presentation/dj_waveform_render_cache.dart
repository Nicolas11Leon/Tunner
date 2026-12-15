import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/dj_transition_sfx_synthesizer.dart';

/// A visible interval in normalized track time.
class DjWaveformViewport {
  final double start;
  final double end;

  const DjWaveformViewport(this.start, this.end);

  factory DjWaveformViewport.following(double progress, double zoom) {
    final scale = zoom.isFinite ? zoom.clamp(1.0, 16.0) : 1.0;
    final position = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final span = 1.0 / scale;
    final start = (position - span / 2).clamp(0.0, 1.0 - span);
    return DjWaveformViewport(start, start + span);
  }

  double get span => end - start;
  double fractionAt(double position) => (position - start) / span;
}

class DjWaveformBin {
  final Color color;
  final double peak;

  const DjWaveformBin(this.color, this.peak);

  factory DjWaveformBin.fromBands(double low, double mid, double high) {
    double safe(double value) => value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final r = safe(low);
    final g = safe(mid);
    final b = safe(high);
    return DjWaveformBin(
      Color.fromARGB(
        235,
        (r * 255).round().clamp(30, 255),
        (g * 255).round().clamp(30, 255),
        (b * 255).round().clamp(40, 255),
      ),
      math.max(r, math.max(g, b)),
    );
  }
}

/// Immutable levels of peak-preserving bins, prepared once per waveform.
class DjWaveformRenderCache {
  final List<List<DjWaveformBin>> levels;
  final int sourceLength;

  DjWaveformRenderCache._(this.levels, this.sourceLength);

  factory DjWaveformRenderCache(List<SpectralWaveformBucket> source) {
    var bands = [
      for (final b in source) (b.lowEnergy, b.midEnergy, b.highEnergy),
    ];
    final levels = <List<DjWaveformBin>>[];
    while (bands.isNotEmpty) {
      levels.add(
        List.unmodifiable([
          for (final b in bands) DjWaveformBin.fromBands(b.$1, b.$2, b.$3),
        ]),
      );
      if (bands.length == 1) break;
      final next = <(double, double, double)>[];
      for (var i = 0; i < bands.length; i += 2) {
        final a = bands[i];
        final b = i + 1 < bands.length ? bands[i + 1] : a;
        next.add((
          math.max(a.$1, b.$1),
          math.max(a.$2, b.$2),
          math.max(a.$3, b.$3),
        ));
      }
      bands = next;
    }
    return DjWaveformRenderCache._(List.unmodifiable(levels), source.length);
  }

  int levelFor(double visibleFraction, double width) {
    if (levels.isEmpty) return 0;
    var level = 0;
    final columns = math.max(1.0, width / 2);
    while (level + 1 < levels.length &&
        sourceLength * visibleFraction / (1 << level) > columns) {
      level++;
    }
    return level;
  }
}
