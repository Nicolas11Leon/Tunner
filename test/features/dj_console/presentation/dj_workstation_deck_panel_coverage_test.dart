import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';

void main() {
  late DjConsoleViewModel viewModel;
  late StudioThemeController themeController;

  setUp(() {
    viewModel = DjConsoleViewModel(orchestrator: DjPerformanceOrchestrator());
    themeController = StudioThemeController();
  });

  tearDown(() {
    viewModel.dispose();
    themeController.dispose();
  });

  testWidgets(
    'Deck controls mute and restore volume without changing the other deck',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: StudioThemeScope(
            controller: themeController,
            child: DjStudioWorkstationView(viewModel: viewModel),
          ),
        ),
      );
      await tester.pump();

      final volumeLabel = find.text('100%').first;
      await tester.ensureVisible(volumeLabel);
      await tester.tap(volumeLabel);
      await tester.pump();
      expect(viewModel.deckA.volume, 0.0);
      expect(viewModel.deckB.volume, 1.0);

      final mutedVolumeLabel = find.text('0%').first;
      await tester.ensureVisible(mutedVolumeLabel);
      await tester.tap(mutedVolumeLabel);
      await tester.pump();
      expect(viewModel.deckA.volume, 1.0);
    },
  );

  testWidgets('Pitch reset returns only the selected deck to unity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    viewModel.adjustPitch('A', 0.04);
    viewModel.adjustPitch('B', -0.03);

    await tester.pumpWidget(
      MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(viewModel: viewModel),
        ),
      ),
    );
    await tester.pump();

    expect(viewModel.deckA.pitchMultiplier, closeTo(1.04, 0.0001));
    expect(viewModel.deckB.pitchMultiplier, closeTo(0.97, 0.0001));

    final pitchReset = find.text('RESET').first;
    await tester.ensureVisible(pitchReset);
    await tester.tap(pitchReset);
    await tester.pump();

    expect(viewModel.deckA.pitchMultiplier, 1.0);
    expect(viewModel.deckB.pitchMultiplier, closeTo(0.97, 0.0001));
  });

  testWidgets('Quick genre preset loads its track into Deck A', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(viewModel: viewModel),
        ),
      ),
    );
    await tester.pump();

    final quickGenre = find.byKey(const Key('quick_genre_selector_A'));
    await tester.ensureVisible(quickGenre);
    await tester.tap(quickGenre);
    await tester.pumpAndSettle();

    final preset = find.text('Acoustic Soul & Funk Fusion');
    expect(preset, findsOneWidget);
    await tester.tap(preset);
    await tester.pumpAndSettle();

    expect(viewModel.deckA.trackTitle, 'Acoustic Soul & Funk Fusion');
    expect(viewModel.deckA.artist, 'The Poly Groove Collective');
    expect(viewModel.deckB.trackTitle, isNot('Acoustic Soul & Funk Fusion'));
    expect(find.textContaining('Pista rápida en Deck A'), findsOneWidget);
  });

  testWidgets('Deck quick loads synthesize the selected styles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final deckBTitle = viewModel.deckB.trackTitle;
    await tester.pumpWidget(
      MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(viewModel: viewModel),
        ),
      ),
    );
    await tester.pump();

    for (final label in ['Elisa 126', 'Canon 68', 'House 124', 'Cyber 128']) {
      final chip = find.text(label).first;
      final previousTrackTitle = viewModel.deckA.trackTitle;
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pump();
      expect(viewModel.deckA.trackTitle, isNot(previousTrackTitle));
      expect(viewModel.deckB.trackTitle, deckBTitle);
    }

    expect(viewModel.deckA.trackTitle, 'Midnight Cyber Synthwave');
  });

  testWidgets('Beatgrid editor opens from Deck A and can be cancelled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(viewModel: viewModel),
        ),
      ),
    );
    await tester.pump();

    final sync = find.text('SYNC').first;
    await tester.ensureVisible(sync);
    await tester.tap(sync);
    await tester.pump();
    expect(viewModel.deckA.isSyncActive, isTrue);

    final beatgrid = find.text('Beatgrid').first;
    await tester.ensureVisible(beatgrid);
    await tester.tap(beatgrid);
    await tester.pumpAndSettle();

    expect(find.text('Beatgrid · Deck A'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Beatgrid · Deck A'), findsNothing);
  });
}
