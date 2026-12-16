import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/presentation/dj_cached_custom_paint.dart';
import 'package:tunner/features/dj_console/presentation/dj_parallel_waveform_painter.dart';

void main() {
  test('reuses a layout and evicts the least recently used entry', () {
    final cache = DjTextLayoutCache(capacity: 2);
    addTearDown(cache.dispose);
    const style = TextStyle(fontSize: 12, fontFamily: 'monospace');

    final first = cache.obtain(
      text: 'A',
      style: style,
      direction: TextDirection.ltr,
    );
    expect(
      cache.obtain(text: 'A', style: style, direction: TextDirection.ltr),
      same(first),
    );
    cache.obtain(text: 'B', style: style, direction: TextDirection.ltr);
    cache.obtain(text: 'A', style: style, direction: TextDirection.ltr);
    cache.obtain(text: 'C', style: style, direction: TextDirection.ltr);

    expect(cache.length, 2);
    expect(
      cache.obtain(text: 'A', style: style, direction: TextDirection.ltr),
      same(first),
    );
    expect(
      cache.obtain(text: 'B', style: style, direction: TextDirection.ltr),
      isNot(same(first)),
    );
    expect(cache.length, 2);
  });

  testWidgets('widget disposes its text cache when unmounted', (tester) async {
    DjTextLayoutCache? ownedCache;
    await tester.pumpWidget(
      MaterialApp(
        home: DjCachedCustomPaint(
          painterBuilder: (cache) {
            ownedCache = cache;
            return DjParallelWaveformPainter(
              deckA: const DjDeckEntity(deckId: 'A'),
              deckB: const DjDeckEntity(deckId: 'B'),
              waveformA: const [],
              waveformB: const [],
              textLayoutCache: cache,
            );
          },
        ),
      ),
    );
    expect(ownedCache?.isDisposed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(ownedCache?.isDisposed, isTrue);
    expect(ownedCache?.length, 0);
    expect(
      () => ownedCache!.obtain(
        text: 'after dispose',
        style: const TextStyle(),
        direction: TextDirection.ltr,
      ),
      throwsStateError,
    );
  });
}
