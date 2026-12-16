import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_content.dart';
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
}
