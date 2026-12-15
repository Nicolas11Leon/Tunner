import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/presentation/studio_folder_tree_tile.dart';

const folder = StudioFolderEntity(
  id: 'folder',
  name: 'Carpeta',
  relativePath: '/Carpeta',
  modifiedAtMicros: 0,
  isExpanded: false,
);
const root = StudioFolderEntity(
  id: 'root',
  name: 'Root',
  relativePath: '/',
  modifiedAtMicros: 0,
  children: [folder],
);

class RecordingFileSystem extends NoOpStudioWorkspaceFileSystem {
  RecordingFileSystem() : super(rootFolder: root);
  String? action;
  @override
  StudioFolderEntity createFolder({
    required String name,
    String? parentFolderId,
  }) {
    action = 'create:$parentFolderId:$name';
    return super.createFolder(name: name, parentFolderId: parentFolderId);
  }

  @override
  void renameNode(String nodeId, String newName) =>
      action = 'rename:$nodeId:$newName';
  @override
  void moveNode(String nodeId, String targetFolderId) =>
      action = 'move:$nodeId:$targetFolderId';
  @override
  void deleteNode(String nodeId) => action = 'delete:$nodeId';
}

void main() {
  testWidgets(
    'folder menu routes create, rename, move and confirmed deletion',
    (tester) async {
      final fs = RecordingFileSystem();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudioFolderTreeTile(folder: folder, service: fs),
          ),
        ),
      );
      Future<void> select(String label) async {
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await select('Nuevo Archivo Aquí...');
      expect(find.text('CREAR NUEVO ARCHIVO'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(fs.action, isNull);

      await select('Nueva Subcarpeta...');
      await tester.enterText(find.byType(TextField), '  Ensayo  ');
      await tester.tap(find.text('Crear Carpeta'));
      await tester.pumpAndSettle();
      expect(fs.action, 'create:folder:Ensayo');

      await select('Renombrar Carpeta');
      await tester.enterText(find.byType(TextField), 'Estudio');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(fs.action, 'rename:folder:Estudio');

      await select('Mover Carpeta a...');
      await tester.tap(find.text('Mover Aquí'));
      await tester.pumpAndSettle();
      expect(fs.action, 'move:folder:root');

      await select('Eliminar Carpeta');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(fs.action, 'move:folder:root');
      await select('Eliminar Carpeta');
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(fs.action, 'delete:folder');
    },
  );
}
