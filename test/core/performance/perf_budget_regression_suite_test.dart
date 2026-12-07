import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_live_mix_recorder_entity.dart';
import 'package:tunner/features/navigation/presentation/widgets/lazy_indexed_stack.dart';

void main() {
  group('PERF-US-6.3 Performance Budget Regression Suite', () {
    test(
      'DjLiveMixRecorderEntity.appendChunk scales linearly for 10,000 chunks',
      () {
        var recorder = const DjLiveMixRecorderEntity().start(0);
        final chunk = Float32List(128);
        final sw = Stopwatch()..start();
        for (var i = 0; i < 10000; i++) {
          recorder = recorder.appendChunk(chunk, 33);
        }
        sw.stop();
        expect(recorder.recordedChunks.length, 10000);
        expect(sw.elapsedMilliseconds, lessThan(500));
      },
    );

    test(
      'StudioCompositionRoot shares single nativeAudioEngine with DJ VM',
      () {
        final root = StudioCompositionRoot.create(disablePlatformPlugins: true);
        addTearDown(root.dispose);
        final djVm = root.createDjConsoleViewModel();
        addTearDown(djVm.dispose);
        final deckAudio = djVm.deckAudioPlayer as DjDeckAudioService;
        expect(
          identical(deckAudio.audioEngine, root.audioEngine),
          isTrue,
        );
      },
    );

    testWidgets('LazyIndexedStack builds only active tab on initial mount', (
      tester,
    ) async {
      final built = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: LazyIndexedStack(
            index: 0,
            children: [
              Builder(
                builder: (_) {
                  built.add(0);
                  return const Text('Tab 0');
                },
              ),
              Builder(
                builder: (_) {
                  built.add(1);
                  return const Text('Tab 1');
                },
              ),
              Builder(
                builder: (_) {
                  built.add(2);
                  return const Text('Tab 2');
                },
              ),
            ],
          ),
        ),
      );
      expect(built, [0]);
    });
  });
}
