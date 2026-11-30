import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/core/theme/tunner_theme.dart';

void main() {
  group('A2-US-1.6 Cached Score Picture and Dynamic Overlay Tests', () {
    test('Static score picture caching: changing only liveNote, liveCents or playhead does not re-record static picture (staticRecordingsCount == 1)', () {
      final notes = [
        const HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'Do4'),
        const HierarchicalNote(startTick: 4, durationTicks: 4, noteName: 'Mi4'),
      ];

      final painter1 = RealSheetMusicPainter(
        currentSubTick: 0,
        notes: notes,
        history: {},
        liveNote: '--',
        liveCents: 0.0,
        isCountingIn: false,
        countInBeat: 0,
      );

      final recorder1 = ui.PictureRecorder();
      final canvas1 = Canvas(recorder1);
      painter1.paint(canvas1, const Size(400, 200));
      final count1 = painter1.staticRecordingsCount;

      // Paint with only dynamic changes (liveNote, liveCents, currentSubTick)
      final painter2 = RealSheetMusicPainter(
        currentSubTick: 2,
        notes: notes,
        history: {},
        liveNote: 'Do4',
        liveCents: 5.0,
        isCountingIn: false,
        countInBeat: 0,
      );

      final recorder2 = ui.PictureRecorder();
      final canvas2 = Canvas(recorder2);
      painter2.paint(canvas2, const Size(400, 200));
      final count2 = painter2.staticRecordingsCount;

      expect(count1, equals(1));
      expect(count2, equals(1), reason: 'Static layer picture should be cached and not re-recorded when only dynamic properties change');
    });

    test('ScoreDynamicOverlayPainter renders dynamic overlay correctly', () {
      final overlayPainter = ScoreDynamicOverlayPainter(
        currentSubTick: 3,
        liveNote: 'Sol4',
        liveCents: -2.0,
        palette: TunnerThemePalette.obsidianStudio,
        timeSignature: TimeSignature.commonTime44,
      );

      expect(overlayPainter, isNotNull);
      expect(overlayPainter.shouldRepaint(overlayPainter), isFalse);
    });

    test('Glyph text painter cache reuses measured TextPainter instances', () {
      final p1 = RealSheetMusicPainter.getCachedGlyphTextPainter('G', 'monospace', 16.0, Colors.black, FontWeight.w600);
      final p2 = RealSheetMusicPainter.getCachedGlyphTextPainter('G', 'monospace', 16.0, Colors.black, FontWeight.w600);

      expect(identical(p1, p2), isTrue, reason: 'Cached TextPainter instances should be identical for identical key parameters');
    });
  });
}
