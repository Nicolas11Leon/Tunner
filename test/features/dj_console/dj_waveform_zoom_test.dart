import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_transition_sfx_synthesizer.dart';
import 'package:tunner/features/dj_console/presentation/dj_waveform_render_cache.dart';
import 'package:tunner/features/dj_console/presentation/dj_zoomable_waveform.dart';

void main() {
  test('viewport follows the playhead and clamps at track edges', () {
    final middle = DjWaveformViewport.following(0.5, 16);
    expect(middle.span, closeTo(1 / 16, 1e-9));
    expect(middle.fractionAt(0.5), closeTo(0.5, 1e-9));
    expect(DjWaveformViewport.following(0, 16).start, 0);
    expect(DjWaveformViewport.following(1, 16).end, 1);
    expect(DjWaveformViewport.following(0.3, double.nan).span, 1);
  });

  test('cached levels preserve peaks and select detail for zoom', () {
    final cache = DjWaveformRenderCache([
      for (var i = 0; i < 1536; i++)
        SpectralWaveformBucket(
          lowEnergy: i == 31 ? 1 : 0,
          midEnergy: 0.2,
          highEnergy: 0.1,
        ),
    ]);
    expect(cache.levels[1][15].peak, 1);
    expect(cache.levelFor(1 / 16, 400), lessThan(cache.levelFor(1, 400)));
    expect(DjWaveformRenderCache(const []).levels, isEmpty);
  });

  testWidgets('slider changes zoom without losing the waveform', (
    tester,
  ) async {
    final waveform = List.generate(
      1536,
      (_) => const SpectralWaveformBucket(
        lowEnergy: 0.5,
        midEnergy: 0.2,
        highEnergy: 0.1,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 150,
            child: DjZoomableWaveform(
              deckA: const DjDeckEntity(deckId: 'A', currentPositionMs: 90000),
              deckB: const DjDeckEntity(deckId: 'B'),
              waveformA: waveform,
              waveformB: waveform,
            ),
          ),
        ),
      ),
    );
    expect(find.text('1.0x'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(find.text('16.0x'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
