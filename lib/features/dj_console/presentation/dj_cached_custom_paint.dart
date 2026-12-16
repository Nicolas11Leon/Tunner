import 'dart:collection';

import 'package:flutter/material.dart';

/// Owns reusable text layouts for one CustomPaint subtree.
///
/// Keep this cache on the UI isolate and dispose it with the owning State.
class DjTextLayoutCache {
  static const int defaultCapacity = 64;

  final int capacity;
  final LinkedHashMap<(String, TextStyle, TextDirection), TextPainter>
  _entries = LinkedHashMap();
  bool _disposed = false;

  DjTextLayoutCache({this.capacity = defaultCapacity}) {
    if (capacity < 1) {
      throw ArgumentError.value(capacity, 'capacity', 'Must be positive');
    }
  }

  int get length => _entries.length;
  bool get isDisposed => _disposed;

  TextPainter obtain({
    required String text,
    required TextStyle style,
    required TextDirection direction,
  }) {
    if (_disposed) {
      throw StateError('DjTextLayoutCache is disposed');
    }

    final key = (text, style, direction);
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }

    if (_entries.length == capacity) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey)!.dispose();
    }

    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
    )..layout();
    _entries[key] = painter;
    return painter;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final painter in _entries.values) {
      painter.dispose();
    }
    _entries.clear();
  }
}

/// CustomPaint wrapper that gives its delegate a bounded, widget-owned text cache.
class DjCachedCustomPaint extends StatefulWidget {
  final CustomPainter Function(DjTextLayoutCache cache) painterBuilder;
  final Size size;
  final Widget? child;
  final bool isComplex;
  final bool willChange;

  const DjCachedCustomPaint({
    super.key,
    required this.painterBuilder,
    this.size = Size.zero,
    this.child,
    this.isComplex = false,
    this.willChange = false,
  });

  @override
  State<DjCachedCustomPaint> createState() => _DjCachedCustomPaintState();
}

class _DjCachedCustomPaintState extends State<DjCachedCustomPaint> {
  final DjTextLayoutCache _cache = DjTextLayoutCache();

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: widget.size,
    painter: widget.painterBuilder(_cache),
    isComplex: widget.isComplex,
    willChange: widget.willChange,
    child: widget.child,
  );

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }
}
