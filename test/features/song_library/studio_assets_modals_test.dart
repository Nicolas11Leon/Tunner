import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/features/song_library/presentation/studio_assets_modals.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/domain/tuning_preset_entity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TunerViewModel viewModel;
  late StudioThemeController themeController;

  setUp(() {
    viewModel = TunerViewModel(seedDefaults: false);
    themeController = StudioThemeController();
  });

  tearDown(() {
    viewModel.dispose();
    themeController.dispose();
  });

  void setViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget app(Widget child) => StudioThemeScope(
    controller: themeController,
    child: MaterialApp(home: Scaffold(body: child)),
  );

  testWidgets('new score dialog creates requested title, meter and tab', (
    tester,
  ) async {
    setViewport(tester);
    int? navigatedTab;
    SongPackage? createdScore;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showNewScoreDialog(
              context: context,
              viewModel: viewModel,
              onNavigateToTab: (tab) => navigatedTab = tab,
              onScoreCreated: (score) => createdScore = score,
            ),
            child: const Text('Nueva'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Nueva'));
    await tester.pumpAndSettle();

    expect(find.text('NUEVA PARTITURA EN BLANCO'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Vals en Re');
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3/4 (Vals)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear Partitura'));
    await tester.pumpAndSettle();

    expect(createdScore, isNotNull);
    final score = createdScore!;
    expect(score.title, 'Vals en Re');
    expect(score.defaultBpm, 120);
    expect(score.totalMeasures, 4);
    expect(score.score.measures.first.timeSignature.numerator, 3);
    expect(score.score.measures.first.timeSignature.denominator, 4);
    expect(navigatedTab, 4);
  });

  testWidgets('blank score title uses the documented fallback', (tester) async {
    setViewport(tester);
    String? createdTitle;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showNewScoreDialog(
              context: context,
              viewModel: viewModel,
              onNavigateToTab: (_) {},
              onScoreCreated: (score) => createdTitle = score.title,
            ),
            child: const Text('Nueva'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Nueva'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text('Crear Partitura'));
    await tester.pumpAndSettle();

    expect(createdTitle, 'Composición sin título');
  });

  testWidgets('tuning preset saves name and selected concert pitch', (
    tester,
  ) async {
    setViewport(tester);
    TuningPresetEntity? savedPreset;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showNewTuningPresetDialog(
              context: context,
              viewModel: viewModel,
              onSavePreset: (preset) => savedPreset = preset,
            ),
            child: const Text('Preset'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Preset'));
    await tester.pumpAndSettle();
    expect(find.text('NUEVO PRESET DE AFINACIÓN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Afinación de cámara');
    await tester.drag(find.byType(Slider), const Offset(100, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar Preset'));
    await tester.pumpAndSettle();

    expect(savedPreset, isNotNull);
    final preset = savedPreset!;
    expect(preset.name, 'Afinación de cámara');
    expect(preset.referencePitchHz, inInclusiveRange(415.0, 466.0));
  });

  testWidgets('preset cancellation does not invoke the save callback', (
    tester,
  ) async {
    setViewport(tester);
    var saved = false;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showNewTuningPresetDialog(
              context: context,
              viewModel: viewModel,
              onSavePreset: (_) => saved = true,
            ),
            child: const Text('Preset'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(saved, isFalse);
    expect(find.text('NUEVO PRESET DE AFINACIÓN'), findsNothing);
  });

  testWidgets('export dialog lists all canonical formats and can close', (
    tester,
  ) async {
    setViewport(tester);
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showExportDialog(
              context: context,
              viewModel: viewModel,
            ),
            child: const Text('Exportar'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Exportar'));
    await tester.pumpAndSettle();

    expect(find.text('EXPORTAR PROYECTO Y NOTACIÓN'), findsOneWidget);
    expect(find.text('MusicXML (.musicxml)'), findsOneWidget);
    expect(find.text('MIDI Estándar (.mid)'), findsOneWidget);
    expect(find.text('Documento PDF (.pdf)'), findsOneWidget);
    expect(find.text('Paquete de Proyecto (.tunner)'), findsOneWidget);
    expect(find.text('Pistas Separadas & Stems (.wav / .mid)'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('EXPORTAR PROYECTO Y NOTACIÓN'), findsNothing);
  });

  testWidgets('exports MusicXML, MIDI, PDF and project bytes to workspace', (
    tester,
  ) async {
    setViewport(tester);
    viewModel.dispose();
    viewModel = TunerViewModel(
      seedDefaults: false,
      packageCodec: TunnerPackageCodecService(),
    );
    final repository = MemoryStudioFileSystemRepository();
    final fileSystem = StudioWorkspaceFileSystemService.isolated(
      fileSystemRepository: repository,
    );
    addTearDown(fileSystem.dispose);
    viewModel.createWorkspaceScore(
      title: 'Exportacion QA01',
      bpm: 96,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 4,
    );
    viewModel.insertOrUpdateScoreNote(
      measureIndex: 0,
      startTick: 0,
      durationTicks: 960,
      noteName: 'La4',
      playAudibleFeedback: false,
    );
    expect(viewModel.exportActiveScoreToMusicXml(), isNotEmpty);
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showExportDialog(
              context: context,
              viewModel: viewModel,
              fileSystemService: fileSystem,
            ),
            child: const Text('Exportar'),
          ),
        ),
      ),
    );

    final safeName = viewModel.activePackage.title.replaceAll(
      RegExp(r'[^\w\s\-]'),
      '_',
    );
    final formats = <({String label, String path})>[
      (
        label: 'MusicXML (.musicxml)',
        path: 'Partituras & Notación/$safeName.musicxml',
      ),
      (
        label: 'MIDI Estándar (.mid)',
        path: 'Partituras & Notación/$safeName.mid',
      ),
      (
        label: 'Documento PDF (.pdf)',
        path: 'Partituras & Notación/$safeName.pdf',
      ),
      (
        label: 'Paquete de Proyecto (.tunner)',
        path: 'Partituras & Notación/$safeName.tunner',
      ),
    ];

    for (final format in formats) {
      await tester.tap(find.text('Exportar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(format.label));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Exportación completada exitosamente'),
        findsOneWidget,
      );
      final root = await repository.loadRootWorkspace();
      final storedFiles = root.children
          .whereType<StudioFolderEntity>()
          .expand((folder) => folder.children)
          .whereType<StudioFileEntity>()
          .map((file) => '${file.relativePath}:${file.sizeBytes}')
          .toList();
      expect(
        await repository.readFile('/${format.path}'),
        isNotEmpty,
        reason: 'Expected ${format.path}; current files: $storedFiles',
      );
    }
  });

  testWidgets('save-as rejects a blank title and can be cancelled', (
    tester,
  ) async {
    setViewport(tester);
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioAssetsModals.showSaveAsDialog(
              context: context,
              viewModel: viewModel,
            ),
            child: const Text('Guardar como'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Guardar como'));
    await tester.pumpAndSettle();
    expect(find.text('GUARDAR PROYECTO COMO...'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text('Guardar Copia'));
    await tester.pump();
    expect(find.text('GUARDAR PROYECTO COMO...'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('GUARDAR PROYECTO COMO...'), findsNothing);
  });
}
