part of 'real_sheet_music_painter.dart';

class _GlyphCacheKey {
  final String text;
  final String fontFamily;
  final double fontSize;
  final int colorValue;
  final FontWeight fontWeight;

  const _GlyphCacheKey(
    this.text,
    this.fontFamily,
    this.fontSize,
    this.colorValue,
    this.fontWeight,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _GlyphCacheKey &&
          runtimeType == other.runtimeType &&
          text == other.text &&
          fontFamily == other.fontFamily &&
          fontSize == other.fontSize &&
          colorValue == other.colorValue &&
          fontWeight == other.fontWeight;

  @override
  int get hashCode =>
      Object.hash(text, fontFamily, fontSize, colorValue, fontWeight);
}

class _GlyphPainterCache {
  static const capacity = 256;
  final Map<_GlyphCacheKey, TextPainter> _entries = {};
  int _fontEpoch = BravuraFontLoader.fontLoadEpoch;

  TextPainter get(
    String text,
    String fontFamily,
    double size,
    Color color,
    FontWeight weight,
  ) {
    final epoch = BravuraFontLoader.fontLoadEpoch;
    if (_fontEpoch != epoch) {
      clear();
      _fontEpoch = epoch;
    }
    final key = _GlyphCacheKey(
      text,
      fontFamily,
      size,
      color.toARGB32(),
      weight,
    );
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: weight,
          fontFamily: fontFamily,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_entries.length >= capacity) {
      _entries.remove(_entries.keys.first)!.dispose();
    }
    _entries[key] = painter;
    return painter;
  }

  void clear() {
    for (final painter in _entries.values) {
      painter.dispose();
    }
    _entries.clear();
  }
}
