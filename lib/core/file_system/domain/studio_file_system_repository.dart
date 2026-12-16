import 'dart:typed_data';
import 'studio_file_system_node.dart';

/// Contrato abstracto para el repositorio de persistencia del sistema de archivos de Tunner.
abstract class StudioFileSystemRepository {
  /// Carga el árbol raíz de carpetas y archivos del espacio de trabajo.
  Future<StudioFolderEntity> loadRootWorkspace();

  /// Guarda bytes en una ruta lógica relativa al workspace.
  ///
  /// `/` inicial es un marcador de raíz virtual, nunca una ruta del host.
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  });

  /// Lee bytes de una ruta lógica relativa al workspace, nunca una ruta del host.
  Future<Uint8List> readFile(String relativePath);

  /// Elimina un archivo o directorio en una ruta lógica del workspace.
  Future<void> deletePath(String relativePath);

  /// Crea una carpeta en una ruta lógica del workspace.
  Future<void> createFolder(String relativePath);

  /// Renombra o mueve una ruta lógica a un nuevo destino lógico.
  Future<void> movePath({
    required String oldRelativePath,
    required String newRelativePath,
  });

  /// Abre la carpeta física correspondiente a una ruta lógica del workspace
  /// (o su carpeta contenedora si [relativePath] es un archivo).
  ///
  /// El `/` inicial es un marcador virtual, nunca una ruta del host.
  Future<bool> openInSystemExplorer(String relativePath);
}

/// Optional streaming capability for large assets stored inside the workspace.
/// Paths returned to the domain remain logical until explicitly resolved here.
abstract interface class IStudioWorkspaceFileStreamRepository {
  Future<void> saveStream({
    required String relativePath,
    required Stream<List<int>> chunks,
  });

  Future<String> resolveExistingFilePath(String relativePath);

  /// Permanently removes one workspace file; it does not move it to `.trash`.
  Future<void> removeFile(String relativePath);
}

/// Implementación no-op para entornos sin acceso físico a disco o pruebas aisladas.
class NoOpStudioFileSystemRepository implements StudioFileSystemRepository {
  const NoOpStudioFileSystemRepository();

  @override
  Future<StudioFolderEntity> loadRootWorkspace() async =>
      const StudioFolderEntity(
        id: 'root',
        name: 'Root',
        relativePath: '/',
        modifiedAtMicros: 0,
        isExpanded: true,
      );

  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {}

  @override
  Future<Uint8List> readFile(String relativePath) async => Uint8List(0);

  @override
  Future<void> deletePath(String relativePath) async {}

  @override
  Future<void> createFolder(String relativePath) async {}

  @override
  Future<void> movePath({
    required String oldRelativePath,
    required String newRelativePath,
  }) async {}

  @override
  Future<bool> openInSystemExplorer(String relativePath) async => false;
}
