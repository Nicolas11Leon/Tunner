import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/data/local_dj_track_analysis_cache.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/dj_local_file_analysis.dart';
import 'package:tunner/features/dj_console/domain/dj_track_analysis_cache.dart';
import 'package:tunner/features/dj_console/domain/dj_transition_sfx_synthesizer.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

class _AnalyzingPlayer extends MemoryDjDeckAudioPlayer {
  int analyses = 0;
  @override
  Future<bool> supportsLocalFilePath(String filePath) async => true;
  @override
  Future<DjLocalFileAnalysis?> analyzeLocalFile(String filePath) async {
    analyses++;
    return DjLocalFileAnalysis(
      bpm: 120,
      camelotCode: '8A',
      duration: const Duration(seconds: 30),
      sampleRate: 44100,
      waveformBands: Float32List.fromList([0.1, 0.2, 0.3]),
    );
  }
}

void main() {
  late Directory directory;
  late File track;
  late LocalDjTrackAnalysisCache cache;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('dj-cache-test');
    track = File('${directory.path}/track.wav');
    await track.writeAsBytes([1, 2, 3]);
    cache = LocalDjTrackAnalysisCache(directoryProvider: () async => directory);
  });
  tearDown(() async {
    // The view model can enqueue cache writes without awaiting them.
    await cache.load(track.path);
    await directory.delete(recursive: true);
  });

  test('cache validates records and invalidates changed files', () async {
    final entry = DjTrackAnalysisEntry(
      bpm: 120,
      durationMs: 30000,
      camelotCode: '8A',
    );
    await cache.save(track.path, entry);
    expect((await cache.load(track.path))?.camelotCode, '8A');
    await Future.wait([
      cache.updateGrid(track.path, const DjBeatGrid(bpm: 125, offsetMs: 42)),
      cache.updateGrid(track.path, const DjBeatGrid(bpm: 130, offsetMs: 50)),
    ]);
    expect((await cache.load(track.path))?.offsetMs, 50);
    await track.writeAsBytes([1, 2, 3, 4]);
    expect(await cache.load(track.path), isNull);
    await File(
      '${directory.path}/tunner_dj_analysis.json',
    ).writeAsString('{broken');
    expect(await cache.load(track.path), isNull);
    await cache.save(track.path, entry);
    expect(await cache.load(track.path), isNotNull);
    expect(DjTrackAnalysisEntry.fromJson({'version': 99}), isNull);
    await track.writeAsBytes([1, 2, 3, 4, 5]);
    await cache.updateGrid(
      track.path,
      const DjBeatGrid(bpm: 133, offsetMs: 25),
      fallback: DjTrackAnalysisEntry(bpm: 120, durationMs: 30000),
    );
    expect((await cache.load(track.path))?.bpm, 133);
  });

  test('upgrades legacy waveform without losing the manual grid', () async {
    await cache.save(
      track.path,
      DjTrackAnalysisEntry(
        bpm: 128,
        offsetMs: 72,
        durationMs: 30000,
        camelotCode: '8A',
        waveform: List.filled(
          96,
          const SpectralWaveformBucket(
            lowEnergy: 0.2,
            midEnergy: 0.2,
            highEnergy: 0.2,
          ),
        ),
      ),
    );
    final player = _AnalyzingPlayer();
    final vm = DjConsoleViewModel(deckAudioPlayer: player, trackCache: cache);
    addTearDown(vm.dispose);
    await vm.loadDeckTrack(deckId: 'A', filePath: track.path);
    expect(player.analyses, 1);
    expect(vm.deckA.bpm, 128);
    expect(vm.deckA.beatGridOffsetMs, 72);
    expect((await cache.load(track.path))?.offsetMs, 72);
    expect((await cache.load(track.path))?.waveform.length, 1);
  });

  test('reopening a track skips analysis and restores manual grid', () async {
    final player = _AnalyzingPlayer();
    final vm = DjConsoleViewModel(deckAudioPlayer: player, trackCache: cache);
    addTearDown(vm.dispose);
    await vm.loadDeckTrack(deckId: 'A', filePath: track.path);
    expect(player.analyses, 1);
    expect(vm.deckA.camelotKey, '8A');
    vm.setBeatGrid('A', const DjBeatGrid(bpm: 127, offsetMs: 75));
    await cache.load(track.path);
    await vm.loadDeckTrack(deckId: 'B', filePath: track.path);
    expect(player.analyses, 1);
    expect(vm.deckB.bpm, 127);
    expect(vm.deckB.beatGridOffsetMs, 75);
    expect(vm.deckB.camelotKey, '8A');
    await track.writeAsBytes([1, 2, 3, 4]);
    await vm.loadDeckTrack(deckId: 'A', filePath: track.path);
    expect(player.analyses, 2);
  });
}
