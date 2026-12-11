import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart';

void main() {
  test('LRU conserva la entrada consultada y libera la menos reciente', () {
    TextPainter glyph(int id) =>
        RealSheetMusicPainter.getCachedGlyphTextPainter(
          'notation-16-$id',
          'monospace',
          16,
          Colors.black,
          FontWeight.w400,
        );
    final first = glyph(0);
    final second = glyph(1);
    for (var i = 2; i < 256; i++) {
      glyph(i);
    }
    expect(identical(glyph(0), first), isTrue);
    glyph(256);
    expect(first.debugDisposed, isFalse);
    expect(second.debugDisposed, isTrue);
    expect(identical(glyph(0), first), isTrue);
    expect(identical(glyph(1), second), isFalse);
  });
  test('LRU SMuFL libera la entrada menos reciente', () {
    SmuflGlyphPathEngine.clearGlyphCache();
    const engine = SmuflGlyphPathEngine();
    TextPainter glyph(int id) => engine.getCachedGlyphPainter(
      codepoint: 0xe000 + id,
      staffSpace: 16,
      color: Colors.black,
    );
    final first = glyph(0);
    final second = glyph(1);
    for (var i = 2; i < 512; i++) {
      glyph(i);
    }
    expect(identical(glyph(0), first), isTrue);
    glyph(512);
    expect(first.debugDisposed, isFalse);
    expect(second.debugDisposed, isTrue);
    SmuflGlyphPathEngine.clearGlyphCache();
  });

  test('zoom reutiliza el layout Bravura canónico', () {
    SmuflGlyphPathEngine.clearGlyphCache();
    const engine = SmuflGlyphPathEngine();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final spacing in [8.0, 16.0, 32.0]) {
      engine.drawNotehead(
        canvas,
        center: const Offset(50, 50),
        staffSpace: spacing,
        color: Colors.black,
      );
    }
    expect(SmuflGlyphPathEngine.cachedGlyphCount, 1);
    recorder.endRecording().dispose();
    SmuflGlyphPathEngine.clearGlyphCache();
  });

  test('propiedades de estilo distintas producen layouts distintos', () {
    final a = RealSheetMusicPainter.getCachedGlyphTextPainter(
      'X',
      'monospace',
      16,
      Colors.black,
      FontWeight.w400,
    );
    final b = RealSheetMusicPainter.getCachedGlyphTextPainter(
      'X',
      'monospace',
      17,
      Colors.black,
      FontWeight.w400,
    );
    expect(identical(a, b), isFalse);
  });
}
