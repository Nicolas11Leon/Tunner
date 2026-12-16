import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/file_system/presentation/studio_file_system_modals.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StudioWorkspaceFileSystemService service;
  late StudioThemeController themeController;

  setUp(() {
    service = StudioWorkspaceFileSystemService.isolated(
      fileSystemRepository: MemoryStudioFileSystemRepository(),
    );
    service.resetToDefaults();
    themeController = StudioThemeController();
  });

  tearDown(() {
    service.dispose();
    themeController.dispose();
  });

  Widget app(Widget child) => StudioThemeScope(
    controller: themeController,
    child: MaterialApp(home: Scaffold(body: child)),
  );

  testWidgets('create file trims name, respects selected type and target', (
    tester,
  ) async {
    StudioFileEntity? created;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              created = await StudioFileSystemModals.showCreateFileModal(
                context,
                service: service,
                targetFolderId: 'folder_scores',
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Nocturno  ');
    await tester.tap(find.text('Toma de Audio WAV'));
    await tester.tap(find.text('Crear Archivo'));
    await tester.pumpAndSettle();

    expect(created, isNotNull);
    expect(created!.name, 'Nocturno.wav');
    expect(created!.fileType, StudioFileType.audioWav);
    expect(service.rootFolder.findNode(created!.id), isNotNull);
    expect(created!.relativePath, contains('Partituras & Notación'));
  });

  testWidgets('blank create file stays open and cancel returns null', (
    tester,
  ) async {
    StudioFileEntity? created;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              created = await StudioFileSystemModals.showCreateFileModal(
                context,
                service: service,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Crear Archivo'));
    await tester.pump();
    expect(find.text('CREAR NUEVO ARCHIVO'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(created, isNull);
  });

  testWidgets('create folder stores trimmed name under requested parent', (
    tester,
  ) async {
    StudioFolderEntity? created;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              created = await StudioFileSystemModals.showCreateFolderModal(
                context,
                service: service,
                targetFolderId: 'folder_scores',
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Bocetos  ');
    await tester.tap(find.text('Crear Carpeta'));
    await tester.pumpAndSettle();

    expect(created, isNotNull);
    expect(created!.name, 'Bocetos');
    expect(created!.relativePath, contains('Partituras & Notación/Bocetos'));
  });

  testWidgets('rename modal updates a file and safely accepts empty name', (
    tester,
  ) async {
    final file = service.createFile(
      name: 'Borrador.musicxml',
      parentFolderId: 'folder_scores',
      fileType: StudioFileType.score,
    );
    var opened = false;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              opened = true;
              await StudioFileSystemModals.showRenameNodeModal(
                context,
                service: service,
                node: file,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('RENOMBRAR ARCHIVO'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Sonata.musicxml ');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(service.rootFolder.findNode(file.id)!.name, 'Sonata.musicxml');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' ');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(service.rootFolder.findNode(file.id)!.name, 'Sonata.musicxml');
  });

  testWidgets('move modal changes parent and cancel leaves file in place', (
    tester,
  ) async {
    final file = service.createFile(
      name: 'Mover.wav',
      parentFolderId: 'folder_recordings',
      fileType: StudioFileType.audioWav,
    );
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => StudioFileSystemModals.showMoveNodeModal(
              context,
              service: service,
              node: file,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Mover "Mover.wav"'), findsOneWidget);
    await tester.tap(find.text('/Partituras & Notación'));
    await tester.pump();
    await tester.tap(find.text('Mover Aquí'));
    await tester.pumpAndSettle();
    expect(
      service.rootFolder.findNode(file.id)!.relativePath,
      contains('Partituras & Notación'),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(
      service.rootFolder.findNode(file.id)!.relativePath,
      contains('Partituras & Notación'),
    );
  });

  testWidgets('delete confirmation supports cancel and delete for folders', (
    tester,
  ) async {
    final folder = service.createFolder(
      name: 'Temporal',
      parentFolderId: 'folder_scores',
    );
    final file = service.createFile(
      name: 'Interior.musicxml',
      parentFolderId: folder.id,
      fileType: StudioFileType.score,
    );
    bool? result;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await StudioFileSystemModals.showDeleteConfirmDialog(
                context,
                service: service,
                node: folder,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar Carpeta?'), findsOneWidget);
    expect(
      find.textContaining('todos los archivos contenidos'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(service.rootFolder.findNode(file.id), isNotNull);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(service.rootFolder.findNode(folder.id), isNull);
  });
}
