import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_track_history.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_track_history_dialog.dart';

class _Files extends NoOpStudioFileSystemRepository {
  final Map<String, Uint8List> saved = {};
  bool fail = false;
  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    if (fail) throw StateError('disk full');
    saved[relativePath] = bytes;
  }
}

void main() {
  test('records loaded tracks once per start and on hot cue playback', () {
    final deck = DjPerformanceOrchestrator();
    deck.loadTrack(
      'A',
      title: 'Uno',
      artist: 'Artista',
      bpm: 120,
      durationMs: 10000,
      audioPath: '/uno.wav',
    );
    deck.togglePlay('A');
    deck.togglePlay('A');
    deck.togglePlay('A');
    expect(deck.trackHistory.entries.map((e) => e.title), ['Uno']);
    deck.loadTrack(
      'B',
      title: 'Dos',
      artist: 'Otro',
      bpm: 100,
      durationMs: 10000,
    );
    deck.triggerHotCue('B', 1);
    expect(deck.trackHistory.entries, hasLength(1));
    deck.triggerHotCue('B', 1);
    expect(deck.trackHistory.entries.map((e) => e.deckId), ['A', 'B']);
    deck.loadTrack(
      'A',
      title: 'Uno',
      artist: 'Artista',
      bpm: 120,
      durationMs: 10000,
    );
    deck.togglePlay('A');
    expect(deck.trackHistory.entries, hasLength(3));
  });

  test('exports safe text and playable paths and bounds memory', () {
    final history = DjTrackHistory(clock: () => DateTime.utc(2026, 12, 15));
    const deck = DjDeckEntity(
      deckId: 'A',
      trackTitle: 'Uno\nDos',
      artist: 'Artista',
      audioPath: '/uno.wav',
    );
    history.started(deck);
    history.trackLoaded('B');
    history.started(const DjDeckEntity(deckId: 'B', trackTitle: 'Sin ruta'));
    expect(
      history.export(DjTrackHistoryFormat.txt),
      contains('Artista - Uno Dos'),
    );
    expect(
      history.export(DjTrackHistoryFormat.m3u),
      '#EXTM3U\n#EXTINF:-1,Artista - Uno Dos\n/uno.wav\n',
    );
    expect(history.hasPlayablePaths, isTrue);
    for (var i = 0; i < DjTrackHistory.maxEntries; i++) {
      history.trackLoaded('A');
      history.started(deck);
    }
    expect(history.entries, hasLength(DjTrackHistory.maxEntries));
  });

  testWidgets('dialog exports to workspace and reports write failures', (
    tester,
  ) async {
    final files = _Files();
    final vm = DjConsoleViewModel(fileSystemRepository: files);
    vm.orchestrator.loadTrack(
      'A',
      title: 'Uno',
      artist: 'Artista',
      bpm: 120,
      durationMs: 10000,
      audioPath: '/uno.wav',
    );
    vm.orchestrator.togglePlay('A');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DjTrackHistoryDialog(viewModel: vm),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Uno'), findsOneWidget);
    await tester.tap(find.text('Exportar M3U'));
    await tester.pumpAndSettle();
    expect(files.saved.values.single, isNotEmpty);
    expect(utf8.decode(files.saved.values.single), contains('/uno.wav'));
    files.fail = true;
    await tester.tap(find.text('Exportar TXT'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo guardar el listado.'), findsOneWidget);
    vm.dispose();
  });
}
