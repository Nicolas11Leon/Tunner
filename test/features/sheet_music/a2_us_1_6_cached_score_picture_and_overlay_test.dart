import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';

void main() {
  group('A2-US-1.6 Cached Score Picture and Dynamic Overlay Tests', () {
    setUp(() {
      RealSheetMusicPainter.resetStaticCacheForTesting();
    });

    test(
      'Static score picture caching: changing only liveNote, liveCents or playhead across painter instances does not re-record static picture',
      () {
        final notes = [
          const HierarchicalNote(
            startTick: 0,
            durationTicks: 4,
            noteName: 'Do4',
          ),
          const HierarchicalNote(
            startTick: 4,
            durationTicks: 4,
            noteName: 'Mi4',
          ),
        ];

        final painter1 = RealSheetMusicPainter(
          currentSubTick: 0,
          notes: notes,
          history: const {},
          liveNote: '--',
          liveCents: 0.0,
          isCountingIn: false,
          countInBeat: 0,
          paintDynamicLayer: false,
        );

        final recorder1 = ui.PictureRecorder();
        painter1.paint(Canvas(recorder1), const Size(400, 200));
        recorder1.endRecording().dispose();
        expect(RealSheetMusicPainter.sharedStaticRecordingsCount, equals(1));

        // 50 simulated pitch/playhead updates with new painter instances:
        for (int i = 1; i <= 50; i++) {
          final nextPainter = RealSheetMusicPainter(
            currentSubTick: i % 16,
            notes: notes,
            history: const {},
            liveNote: i.isEven ? 'Do4' : 'Re4',
            liveCents: (i % 15).toDouble() - 7.0,
            isCountingIn: false,
            countInBeat: 0,
            paintDynamicLayer: false,
          );
          expect(
            nextPainter.shouldRepaint(painter1),
            isFalse,
            reason:
                'Static layer painter should not repaint when only dynamic pitch/playhead fields change',
          );
          final rec = ui.PictureRecorder();
          nextPainter.paint(Canvas(rec), const Size(400, 200));
          rec.endRecording().dispose();
        }

        expect(
          RealSheetMusicPainter.sharedStaticRecordingsCount,
          equals(1),
          reason:
              'Static Picture must be recorded once and reused across all dynamic hops',
        );

        // Structural mutation (adding a note) invalidates cache and records #2:
        final mutatedPainter = RealSheetMusicPainter(
          currentSubTick: 0,
          notes: [
            ...notes,
            const HierarchicalNote(
              startTick: 8,
              durationTicks: 4,
              noteName: 'Sol4',
            ),
          ],
          history: const {},
          liveNote: '--',
          liveCents: 0.0,
          isCountingIn: false,
          countInBeat: 0,
          paintDynamicLayer: false,
        );
        expect(mutatedPainter.shouldRepaint(painter1), isTrue);
        final recMutated = ui.PictureRecorder();
        mutatedPainter.paint(Canvas(recMutated), const Size(400, 200));
        recMutated.endRecording().dispose();
        expect(RealSheetMusicPainter.sharedStaticRecordingsCount, equals(2));
      },
    );

    test('ScoreDynamicOverlayPainter repaints on dynamic fields only', () {
      final overlay1 = ScoreDynamicOverlayPainter(
        currentSubTick: 3,
        notes: const [],
        history: const {},
        liveNote: 'Sol4',
        liveCents: -2.0,
        isCountingIn: false,
        countInBeat: 0,
        palette: TunnerThemePalette.obsidianStudio,
        timeSignature: TimeSignature.commonTime44,
      );
      final overlay2 = ScoreDynamicOverlayPainter(
        currentSubTick: 4,
        notes: const [],
        history: const {},
        liveNote: 'La4',
        liveCents: 3.5,
        isCountingIn: false,
        countInBeat: 0,
        palette: TunnerThemePalette.obsidianStudio,
        timeSignature: TimeSignature.commonTime44,
      );

      expect(overlay1.shouldRepaint(overlay1), isFalse);
      expect(overlay2.shouldRepaint(overlay1), isTrue);

      final rec = ui.PictureRecorder();
      overlay2.paint(Canvas(rec), const Size(400, 200));
      rec.endRecording().dispose();
    });

    test('Glyph text painter cache reuses measured TextPainter instances', () {
      final p1 = RealSheetMusicPainter.getCachedGlyphTextPainter(
        'G',
        'monospace',
        16.0,
        Colors.black,
        FontWeight.w600,
      );
      final p2 = RealSheetMusicPainter.getCachedGlyphTextPainter(
        'G',
        'monospace',
        16.0,
        Colors.black,
        FontWeight.w600,
      );

      expect(
        identical(p1, p2),
        isTrue,
        reason:
            'Cached TextPainter instances should be identical for identical key parameters',
      );
    });
  });
}
