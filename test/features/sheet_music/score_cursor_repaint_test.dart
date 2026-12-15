import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/presentation/score_cursor_repaint.dart';

class _CountingPainter extends CustomPainter {
  final VoidCallback onPaint;
  _CountingPainter(Listenable repaint, this.onPaint) : super(repaint: repaint);
  @override
  void paint(Canvas canvas, Size size) => onPaint();
  @override
  bool shouldRepaint(covariant _CountingPainter oldDelegate) => false;
}

void main() {
  test('overlay invalidates when the score resolution changes', () {
    ScoreDynamicOverlayPainter painter(int ppq) => ScoreDynamicOverlayPainter(
      ticksPerQuarter: ppq,
      currentSubTick: 0,
      notes: const [],
      history: const {},
      liveNote: '--',
      liveCents: 0,
      isCountingIn: false,
      countInBeat: 0,
    );
    expect(painter(960).shouldRepaint(painter(4)), isTrue);
  });

  testWidgets('cursor repaints during playback and stops on pause', (
    tester,
  ) async {
    final pool = PolyphonicVoicePool(maxPolyphony: 8);
    final coordinator = ScorePlaybackCoordinator(voicePool: pool);
    var paints = 0;
    Widget view() => Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        child: ScoreCursorRepaint(
          coordinator: coordinator,
          builder: (_, repaint) => CustomPaint(
            painter: _CountingPainter(repaint, () => paints++),
            size: const Size(200, 100),
          ),
        ),
      ),
    );
    await tester.pumpWidget(view());
    coordinator.startPlayback(
      score: HierarchicalScore(
        title: 'Cursor',
        baseBpm: 120,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.commonTime44,
            notes: [],
          ),
        ],
      ),
    );
    await tester.pumpWidget(view());
    await tester.pump(const Duration(milliseconds: 16));
    final playingPaints = paints;
    await tester.pump(const Duration(milliseconds: 16));
    expect(paints, greaterThan(playingPaints));
    coordinator.pausePlayback();
    await tester.pumpWidget(view());
    await tester.pump();
    final pausedPaints = paints;
    await tester.pump(const Duration(milliseconds: 32));
    expect(paints, pausedPaints);
    expect(
      coordinator.interpolatedSubTick,
      coordinator.currentSubTick.toDouble(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    coordinator.dispose();
  });
}
