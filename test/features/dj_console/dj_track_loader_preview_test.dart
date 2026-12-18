import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_content.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_modal.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Cue button starts a preview without using deck loading', (
    tester,
  ) async {
    var previews = 0;
    var loads = 0;
    var stops = 0;
    final viewModel = DjConsoleViewModel(
      deckAudioPlayer: MemoryDjDeckAudioPlayer(),
    );
    final tabController = TabController(length: 3, vsync: const TestVSync());
    final pathController = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DjTrackLoaderContent(
            deckId: 'A',
            studioLibrary: const [
              DjStudioPresetTrack(
                title: 'Preview track',
                artist: 'Tunner',
                bpm: 120,
                camelotKey: '8A',
                genre: 'House',
                stemsDescription: 'Drums and bass',
              ),
            ],
            curatedLibrary: const <SongPackage>[],
            tabController: tabController,
            pathController: pathController,
            viewModel: viewModel,
            onLoadPreset: (_) => loads++,
            onPreviewPreset: (_) async {
              previews++;
              return true;
            },
            onLoadCuratedSong: (_) => loads++,
            onPreviewCuratedSong: (_) async => true,
            onStopPreview: () => stops++,
            onImportLocalFile: () {},
            onLoadManualPath: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Preescucha Cue').first);
    await tester.pump();

    expect(previews, 1);
    expect(loads, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(stops, greaterThan(0));
    tabController.dispose();
    pathController.dispose();
    viewModel.dispose();
  });

  testWidgets('hover delay starts Cue preview and pointer exit stops it', (
    tester,
  ) async {
    var previews = 0;
    var stops = 0;
    final viewModel = DjConsoleViewModel(
      deckAudioPlayer: MemoryDjDeckAudioPlayer(),
    );
    final tabController = TabController(length: 3, vsync: const TestVSync());
    final pathController = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DjTrackLoaderContent(
            deckId: 'A',
            studioLibrary: const [
              DjStudioPresetTrack(
                title: 'Preview track',
                artist: 'Tunner',
                bpm: 120,
                camelotKey: '8A',
                genre: 'House',
                stemsDescription: 'Drums and bass',
              ),
            ],
            curatedLibrary: const <SongPackage>[],
            tabController: tabController,
            pathController: pathController,
            viewModel: viewModel,
            onLoadPreset: (_) {},
            onPreviewPreset: (_) async {
              previews++;
              return true;
            },
            onLoadCuratedSong: (_) {},
            onPreviewCuratedSong: (_) async => true,
            onStopPreview: () => stops++,
            onImportLocalFile: () {},
            onLoadManualPath: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
      location: tester.getCenter(find.text('Preview track')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(previews, 1);

    await gesture.moveTo(const Offset(-20, -20));
    await tester.pump();
    expect(stops, greaterThan(0));

    await gesture.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
    tabController.dispose();
    pathController.dispose();
    viewModel.dispose();
  });

  testWidgets(
    'Manual path load failure displays error banner with retry and preserves deck and path (TF-DJ06)',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final failingPlayer = _FailingFileDeckPlayer();
      final viewModel = DjConsoleViewModel(deckAudioPlayer: failingPlayer);
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DjTrackLoaderModal(deckId: 'B', viewModel: viewModel),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Importar Archivo'));
      await tester.pumpAndSettle();

      const testPath = '/tmp/broken_track.wav';
      await tester.enterText(find.byType(TextField), testPath);
      await tester.tap(find.text('CARGAR'));
      await tester.pumpAndSettle();

      expect(failingPlayer.loadAttempts, 1);
      expect(
        find.byKey(const Key('dj_track_loader_error_banner')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('dj_track_loader_error_banner')),
          matching: find.textContaining('broken_track.wav'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Deck B'), findsWidgets);
      expect(find.text(testPath), findsOneWidget);

      await tester.tap(find.byKey(const Key('dj_track_loader_retry_btn')));
      await tester.pumpAndSettle();
      expect(failingPlayer.loadAttempts, 2);
    },
  );

  testWidgets(
    'Club tab keeps Cue and Cargar visible without overflow at 390px width (TF-DJ08)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final viewModel = DjConsoleViewModel(
        deckAudioPlayer: MemoryDjDeckAudioPlayer(),
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 800),
              textScaler: TextScaler.linear(1.25),
            ),
            child: Scaffold(
              body: DjTrackLoaderModal(deckId: 'A', viewModel: viewModel),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Preescucha Cue'), findsWidgets);
      expect(find.text('CARGAR EN A'), findsWidgets);
    },
  );
}

class _FailingFileDeckPlayer extends MemoryDjDeckAudioPlayer {
  int loadAttempts = 0;

  @override
  Future<void> loadDeckTrack(
    String deckId, {
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    double? bpm,
    bool loop = false,
  }) async {
    if (filePath == '/tmp/broken_track.wav') {
      loadAttempts++;
      throw StateError('Archivo ilegible');
    }
    return super.loadDeckTrack(
      deckId,
      filePath: filePath,
      wavBytes: wavBytes,
      title: title,
      bpm: bpm,
      loop: loop,
    );
  }
}
