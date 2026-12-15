import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/file_system/presentation/studio_folder_tree_tile.dart';

class _FileSystem extends NoOpStudioWorkspaceFileSystem {
  String? toggled;
  String? opened;
  @override
  void toggleFolder(String folderId) => toggled = folderId;
  @override
  Future<bool> openInSystemExplorer(String relativePath) async {
    opened = relativePath;
    return true;
  }

  @override
  String? get selectedNodeId => 'folder';
}

void main() {
  const empty = StudioFolderEntity(
    id: 'empty',
    name: 'Vacía',
    relativePath: '/folder/empty',
    modifiedAtMicros: 0,
  );
  const file = StudioFileEntity(
    id: 'file',
    name: 'Pista',
    relativePath: '/folder/file',
    modifiedAtMicros: 0,
    extension: 'wav',
    fileType: StudioFileType.genericFile,
  );
  const folder = StudioFolderEntity(
    id: 'folder',
    name: 'Carpeta',
    relativePath: '/folder',
    modifiedAtMicros: 0,
    children: [empty, file],
  );
  testWidgets('renders expanded tree and routes folder actions', (
    tester,
  ) async {
    final service = _FileSystem();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioFolderTreeTile(folder: folder, service: service),
        ),
      ),
    );
    expect(find.text('Carpeta'), findsOneWidget);
    expect(find.text('Vacía'), findsOneWidget);
    expect(find.text('Carpeta vacía'), findsOneWidget);
    expect(find.text('Pista'), findsOneWidget);
    await tester.tap(find.text('Carpeta'));
    expect(service.toggled, 'folder');
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Renombrar Carpeta'), findsOneWidget);
    await tester.tap(find.text('Abrir en explorador en esta ruta'));
    await tester.pumpAndSettle();
    expect(service.opened, '/folder');
  });
  testWidgets(
    'root hides destructive actions and collapsed tree hides children',
    (tester) async {
      final root = folder.copyWith(id: 'root', isExpanded: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudioFolderTreeTile(
              folder: root,
              service: _FileSystem(),
              folderTileWrapper: (_, child) =>
                  Semantics(label: 'wrapped', child: child),
            ),
          ),
        ),
      );
      expect(find.text('Vacía'), findsNothing);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Archivo Aquí...'), findsOneWidget);
      expect(find.text('Eliminar Carpeta'), findsNothing);
      expect(find.text('Mover Carpeta a...'), findsNothing);
    },
  );
}
