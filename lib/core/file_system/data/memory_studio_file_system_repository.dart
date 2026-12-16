import 'dart:io';
import 'dart:typed_data';
import '../domain/studio_file_system_node.dart';
import '../domain/studio_file_system_repository.dart';
import '../domain/workspace_relative_path.dart';
import '../domain/studio_file_type.dart';

/// Implementación en memoria de [StudioFileSystemRepository] para pruebas unitarias.
class MemoryStudioFileSystemRepository
    implements
        StudioFileSystemRepository,
        IStudioWorkspaceFileStreamRepository {
  String _key(String path, {bool allowRoot = false}) =>
      WorkspaceRelativePath.parse(path, allowRoot: allowRoot).rooted;

  final Map<String, Uint8List> _files = {};
  final Set<String> _directories = {};
  StudioFolderEntity? customRoot;
  String? lastOpenedExplorerPath;

  MemoryStudioFileSystemRepository({StudioFolderEntity? initialRoot}) {
    customRoot = initialRoot;
    _seedDefaultDirectories();
  }

  void _seedDefaultDirectories() {
    _directories.addAll([
      '/Partituras & Notación',
      '/Tomas de Audio & WAV',
      '/Presets de Afinación',
      '/Modelos Consola DJ',
    ]);
    _files['/Partituras & Notación/Sonata No. 1 en C Mayor.musicxml'] =
        Uint8List.fromList([60, 62, 64]);
    _files['/Tomas de Audio & WAV/Toma_Acustica_440Hz.wav'] =
        Uint8List.fromList([1, 2, 3, 4]);
  }

  @override
  Future<StudioFolderEntity> loadRootWorkspace() async {
    if (customRoot != null) return customRoot!;

    final now = DateTime.now().microsecondsSinceEpoch;
    final folderMap = <String, List<StudioFileSystemNode>>{};

    for (final dir in _directories) {
      if (dir == '/.trash' || dir.startsWith('/.trash/')) continue;
      folderMap[dir] = [];
    }

    _files.forEach((path, bytes) {
      if (path.startsWith('/.trash/')) return;
      final lastSlash = path.lastIndexOf('/');
      final parentDir = lastSlash > 0 ? path.substring(0, lastSlash) : '/';
      final fileName = path.substring(lastSlash + 1);
      final fileType = StudioFileType.fromFileName(fileName);

      final fileEntity = StudioFileEntity(
        id: 'file_${path.hashCode.abs()}',
        name: fileName,
        relativePath: path,
        modifiedAtMicros: now,
        extension: fileType.extension,
        fileType: fileType,
        sizeBytes: bytes.length,
      );

      folderMap.putIfAbsent(parentDir, () => []).add(fileEntity);
    });

    final rootChildren = <StudioFileSystemNode>[];
    folderMap.forEach((dirPath, children) {
      if (dirPath == '/') return;
      final folderName = dirPath.startsWith('/')
          ? dirPath.substring(1)
          : dirPath;
      rootChildren.add(
        StudioFolderEntity(
          id: 'folder_${dirPath.hashCode.abs()}',
          name: folderName,
          relativePath: dirPath,
          modifiedAtMicros: now,
          isExpanded: true,
          children: children,
        ),
      );
    });

    return StudioFolderEntity(
      id: 'root',
      name: 'PROYECTO TUNNER',
      relativePath: '/',
      modifiedAtMicros: now,
      isExpanded: true,
      children: rootChildren,
    );
  }

  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    final path = _key(relativePath);
    _files[path] = bytes;
    final lastSlash = path.lastIndexOf('/');
    if (lastSlash > 0) {
      _directories.add(path.substring(0, lastSlash));
    }
  }

  @override
  Future<void> saveStream({
    required String relativePath,
    required Stream<List<int>> chunks,
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in chunks) {
      builder.add(chunk);
    }
    await saveFile(relativePath: relativePath, bytes: builder.takeBytes());
  }

  @override
  Future<String> resolveExistingFilePath(String relativePath) async {
    final key = _key(relativePath);
    if (!_files.containsKey(key)) {
      throw FileSystemException('Archivo no encontrado en memoria', key);
    }
    return key;
  }

  @override
  Future<void> removeFile(String relativePath) async {
    _files.remove(_key(relativePath));
  }

  @override
  Future<Uint8List> readFile(String relativePath) async {
    final path = _key(relativePath);
    final bytes = _files[path];
    if (bytes == null) {
      throw Exception('Archivo no encontrado en memoria: $relativePath');
    }
    return bytes;
  }

  @override
  Future<void> createFolder(String relativePath) async {
    _directories.add(_key(relativePath));
  }

  @override
  Future<void> deletePath(String relativePath) async {
    final normalized = _key(relativePath);
    if (normalized == '/.trash') {
      throw ArgumentError(
        'No se permite eliminar la papelera del espacio de trabajo',
      );
    }
    if (normalized.startsWith('/.trash/')) {
      _files.remove(normalized);
      _directories.remove(normalized);
      _files.removeWhere((k, _) => k.startsWith('$normalized/'));
      _directories.removeWhere((d) => d.startsWith('$normalized/'));
      return;
    }

    final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) {
      throw ArgumentError(
        'No se permite operar directamente sobre la raiz del espacio de trabajo',
      );
    }
    final baseName = segments.last;
    final trashBase =
        '/.trash/${DateTime.now().microsecondsSinceEpoch}_$baseName';
    _directories.add('/.trash');

    if (_files.containsKey(normalized)) {
      _files[trashBase] = _files.remove(normalized)!;
      return;
    }

    if (_directories.contains(normalized)) {
      _directories.remove(normalized);
      _directories.add(trashBase);

      final subDirs = _directories
          .where((d) => d.startsWith('$normalized/'))
          .toList();
      for (final d in subDirs) {
        _directories.remove(d);
        _directories.add(d.replaceFirst(normalized, trashBase));
      }

      final subFiles = _files.keys
          .where((k) => k.startsWith('$normalized/'))
          .toList();
      for (final k in subFiles) {
        final bytes = _files.remove(k)!;
        _files[k.replaceFirst(normalized, trashBase)] = bytes;
      }
    }
  }

  @override
  Future<void> movePath({
    required String oldRelativePath,
    required String newRelativePath,
  }) async {
    final oldPath = _key(oldRelativePath);
    final newPath = _key(newRelativePath);
    if (oldPath == newPath) return;

    final hasSource =
        _files.containsKey(oldPath) || _directories.contains(oldPath);
    if (!hasSource) return;

    final hasDestination =
        _files.containsKey(newPath) || _directories.contains(newPath);
    if (hasDestination) {
      throw FileSystemException(
        'El destino ya existe; no se permite sobrescribir en movePath',
        newPath,
      );
    }

    if (_files.containsKey(oldPath)) {
      final bytes = _files.remove(oldPath)!;
      _files[newPath] = bytes;
    } else if (_directories.contains(oldPath)) {
      if (newPath.startsWith('$oldPath/')) {
        throw ArgumentError(
          'No se puede mover una carpeta dentro de su propia jerarquia: $newPath',
        );
      }
      _directories.remove(oldPath);
      _directories.add(newPath);

      final subDirs = _directories
          .where((d) => d.startsWith('$oldPath/'))
          .toList();
      for (final d in subDirs) {
        _directories.remove(d);
        _directories.add(d.replaceFirst(oldPath, newPath));
      }

      final filesToMove = <String, Uint8List>{};
      _files.forEach((k, v) {
        if (k.startsWith('$oldPath/')) {
          filesToMove[k] = v;
        }
      });
      for (final entry in filesToMove.entries) {
        _files.remove(entry.key);
        final relocatedPath = entry.key.replaceFirst(oldPath, newPath);
        _files[relocatedPath] = entry.value;
      }
    }
  }

  @override
  Future<bool> openInSystemExplorer(String relativePath) async {
    lastOpenedExplorerPath = _key(relativePath, allowRoot: true);
    return true;
  }
}
