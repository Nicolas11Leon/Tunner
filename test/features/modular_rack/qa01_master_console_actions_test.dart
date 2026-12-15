import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/modular_rack/presentation/multitask_master_console_widget.dart';
import 'package:tunner/features/project_format/domain/project_storage_repository.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';

class _ConsoleFileGateway implements IPlatformFileGateway {
  final String directoryPath;
  PlatformPickedFile? nextPickedFile;
  bool failPicking = false;

  _ConsoleFileGateway(this.directoryPath);

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    if (failPicking) throw const FileSystemException('picker unavailable');
    return nextPickedFile;
  }

  @override
  Future<String> getDocumentsDirectoryPath() async => directoryPath;

  @override
  Future<String> getTemporaryDirectoryPath() async => directoryPath;

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '$directoryPath/$fileName';
}

class _MemoryProjectStorage implements ProjectStorageRepository {
  final Map<String, TunnerProjectPackage> projects = {};

  @override
  Future<void> saveProject(
    String filePath,
    TunnerProjectPackage project,
  ) async {
    projects[filePath] = project;
  }

  @override
  Future<TunnerProjectPackage> loadProject(String filePath) async {
    final project = projects[filePath];
    if (project == null) {
      throw FileSystemException('project not found', filePath);
    }
    return project;
  }

  @override
  Uint8List encodeProjectToBytes(TunnerProjectPackage project) =>
      throw UnimplementedError();

  @override
  TunnerProjectPackage loadProjectFromBytes(Uint8List bytes) =>
      throw UnimplementedError();

  @override
  Future<void> saveToolPreset(String filePath, TunnerToolPreset tool) =>
      throw UnimplementedError();

  @override
  Future<TunnerToolPreset> loadToolPreset(String filePath) =>
      throw UnimplementedError();

  @override
  Uint8List encodeToolPresetToBytes(TunnerToolPreset tool) =>
      throw UnimplementedError();

  @override
  TunnerToolPreset loadToolPresetFromBytes(Uint8List bytes) =>
      throw UnimplementedError();

  @override
  Future<List<String>> listProjects({String? directoryPath}) async =>
      projects.keys.toList();
}

Future<void> _pumpConsole(
  WidgetTester tester,
  ModularRackViewModel viewModel,
) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    StudioThemeScope(
      controller: StudioThemeController(),
      child: MaterialApp(
        home: Scaffold(
          body: MultitaskMasterConsoleWidget(viewModel: viewModel),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openProjectMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Proyectos y Archivos (.tunner)'));
  await tester.pumpAndSettle();
}

Future<void> _hideSnackBar(WidgetTester tester) async {
  ScaffoldMessenger.of(
    tester.element(find.byType(MultitaskMasterConsoleWidget)),
  ).hideCurrentSnackBar();
  await tester.pumpAndSettle();
}

void main() {
  group('Master console user actions', () {
    testWidgets(
      'opens instrument, keyboard, customization and patchbay tools',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        final viewModel = ModularRackViewModel();
        addTearDown(viewModel.dispose);
        await _pumpConsole(tester, viewModel);

        await tester.tap(
          find.text(viewModel.activeInstrument.displayName).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('CATÁLOGO UNIVERSAL DE INSTRUMENTOS'), findsOneWidget);
        Navigator.of(
          tester.element(find.text('CATÁLOGO UNIVERSAL DE INSTRUMENTOS')),
        ).pop();
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip('Teclado Maestro & Reproductor de Estrofas'),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('TECLADO MAESTRO'), findsOneWidget);
        Navigator.of(
          tester.element(find.textContaining('TECLADO MAESTRO')),
        ).pop();
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip('Personalizar Tono, Timbre & Desafinación'),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('PERSONALIZACIÓN DE'), findsOneWidget);
        Navigator.of(
          tester.element(find.textContaining('PERSONALIZACIÓN DE')),
        ).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('PATCHBAY (').first);
        await tester.pumpAndSettle();
        expect(
          find.text('MATRIZ DE CONECTORES Y PATCHBAY VIRTUAL'),
          findsOneWidget,
        );
      },
    );

    testWidgets('saves, loads, cancels and reports file transfer outcomes', (
      tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      const directoryPath = '/tmp/qa01-master-console';
      final gateway = _ConsoleFileGateway(directoryPath);
      final viewModel = ModularRackViewModel(
        storageRepository: _MemoryProjectStorage(),
        fileGateway: gateway,
      );
      addTearDown(viewModel.dispose);
      await _pumpConsole(tester, viewModel);

      await _openProjectMenu(tester);
      await tester.tap(find.text('Guardar Proyecto Comprimido (.tunner)'));
      await tester.pumpAndSettle();
      expect(
        find.text('GUARDAR PROYECTO COMPRIMIDO (.TUNNER)'),
        findsOneWidget,
      );
      await tester.tap(find.text('CANCELAR'));
      await tester.pumpAndSettle();

      await _openProjectMenu(tester);
      await tester.tap(find.text('Guardar Proyecto Comprimido (.tunner)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GUARDAR (.TUNNER)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      const projectPath = '$directoryPath/mi_proyecto_estudio.tunner';
      expect(viewModel.activeModules, isNotEmpty);
      expect(
        find.textContaining('Proyecto guardado exitosamente'),
        findsOneWidget,
      );
      await _hideSnackBar(tester);

      await _openProjectMenu(tester);
      await tester.tap(find.text('Cargar Proyecto (.tunner)'));
      await tester.pumpAndSettle();
      expect(find.text('CARGAR PROYECTO (.TUNNER)'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        '$directoryPath/missing.tunner',
      );
      await tester.tap(find.text('CARGAR (.TUNNER)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Error al procesar archivo:'), findsOneWidget);
      await _hideSnackBar(tester);

      await tester.enterText(find.byType(TextField), projectPath);
      await tester.tap(find.text('CARGAR (.TUNNER)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('Proyecto cargado correctamente'),
        findsOneWidget,
      );
      await _hideSnackBar(tester);

      await _openProjectMenu(tester);
      await tester.tap(find.text('Cargar Proyecto (.tunner)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CANCELAR'));
      await tester.pumpAndSettle();

      await _openProjectMenu(tester);
      await tester.tap(find.text('Cargar Proyecto (.tunner)'));
      await tester.pumpAndSettle();
      gateway.nextPickedFile = null;
      await tester.tap(find.text('EXPLORAR ARCHIVO'));
      await tester.pumpAndSettle();
      expect(find.text('CARGAR PROYECTO (.TUNNER)'), findsOneWidget);

      gateway.failPicking = true;
      await tester.tap(find.text('EXPLORAR ARCHIVO'));
      await tester.pump();
      expect(find.textContaining('Error al abrir archivo:'), findsOneWidget);
      await _hideSnackBar(tester);
      gateway
        ..failPicking = false
        ..nextPickedFile = PlatformPickedFile(
          name: 'mi_proyecto_estudio.tunner',
          path: projectPath,
        );
      await tester.tap(find.text('EXPLORAR ARCHIVO'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining(
          'Proyecto cargado correctamente: mi_proyecto_estudio.tunner',
        ),
        findsOneWidget,
      );
    });

    testWidgets('restarts the session with the default rack preset', (
      tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      final viewModel = ModularRackViewModel();
      addTearDown(viewModel.dispose);
      final defaultTypes = viewModel.activeModules
          .map((module) => module.moduleType)
          .toList();
      viewModel.addModule(RackModuleType.vocalAutoTune);
      expect(viewModel.activeModules.length, greaterThan(defaultTypes.length));

      await _pumpConsole(tester, viewModel);
      await _openProjectMenu(tester);
      await tester.tap(find.text('Reiniciar Sesión Vacía / Default'));
      await tester.pumpAndSettle();

      expect(
        viewModel.activeModules.map((module) => module.moduleType),
        defaultTypes,
      );
    });
  });
}
