import 'dart:io';
import 'dart:typed_data';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/i_system_explorer_launcher.dart';
import '../domain/i_workspace_seed_provider.dart';
import '../domain/studio_file_system_node.dart';
import '../domain/studio_file_system_repository.dart';
import '../domain/workspace_relative_path.dart';
import '../domain/studio_file_type.dart';
import 'atomic_file_writer.dart';
import 'process_system_explorer_launcher.dart';

/// Implementación de producción para la persistencia real del sistema de archivos en disco (`dart:io`).
/// Permite almacenar, escanear, leer, escribir, mover y renombrar físicamente archivos
/// y carpetas en el almacenamiento local del usuario (`~/Documents/TunnerProjects`).
class LocalDiskStudioFileSystemRepository
    implements
        StudioFileSystemRepository,
        IStudioWorkspaceFileStreamRepository {
  static const String trashFolderName = '.trash';

  final String? _customRootPath;
  final Future<Directory> Function()? _rootDirectoryProvider;
  final Future<String> Function()? _rootPathProvider;
  final IWorkspaceSeedProvider? _seedProvider;
  final ISystemExplorerLauncher _systemExplorerLauncher;
  final IStudioLogger _logger;
  final AtomicFileWriter _atomicFileWriter;
  String? _resolvedRootPath;

  LocalDiskStudioFileSystemRepository({
    String? customRootPath,
    Future<Directory> Function()? rootDirectoryProvider,
    Future<String> Function()? rootPathProvider,
    IWorkspaceSeedProvider? seedProvider,
    ISystemExplorerLauncher? systemExplorerLauncher,
    IStudioLogger logger = const NoOpStudioLogger(),
    AtomicFileWriter atomicFileWriter = const AtomicFileWriter(),
  }) : _customRootPath = customRootPath,
       _rootDirectoryProvider = rootDirectoryProvider,
       _rootPathProvider = rootPathProvider,
       _seedProvider = seedProvider,
       _systemExplorerLauncher =
           systemExplorerLauncher ?? const ProcessSystemExplorerLauncher(),
       _logger = logger,
       _atomicFileWriter = atomicFileWriter;

  /// Obtiene la ruta física absoluta de la carpeta raíz del espacio de trabajo.
  Future<String> getRootPath() async {
    if (_resolvedRootPath != null) return _resolvedRootPath!;
    if (_customRootPath != null && _customRootPath.isNotEmpty) {
      _resolvedRootPath = _customRootPath;
      return _resolvedRootPath!;
    }

    if (_rootPathProvider != null) {
      final providedPath = await _rootPathProvider();
      if (providedPath.isNotEmpty) {
        _resolvedRootPath = providedPath;
        return _resolvedRootPath!;
      }
    }

    if (_rootDirectoryProvider != null) {
      try {
        final providedDir = await _rootDirectoryProvider();
        _resolvedRootPath = providedDir.path;
        return _resolvedRootPath!;
      } catch (e, st) {
        _logger.warning(
          'LocalDiskStudioFileSystemRepository',
          'Fallback a directorio por defecto por error en rootDirectoryProvider: $e',
          error: e,
          stackTrace: st,
        );
      }
    }

    final envRoot = Platform.environment['TUNNER_WORKSPACE_ROOT'];
    if (envRoot != null && envRoot.isNotEmpty) {
      _resolvedRootPath = envRoot;
      return _resolvedRootPath!;
    }

    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.isNotEmpty) {
      _resolvedRootPath =
          '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}TunnerProjects';
      return _resolvedRootPath!;
    }

    final fallbackDir = Directory.systemTemp.createTempSync(
      'tunner_projects_fallback_',
    );
    _resolvedRootPath = fallbackDir.path;
    return _resolvedRootPath!;
  }

  /// Limpia la ruta relativa eliminando barras iniciales duplicadas y previene path traversal.
  String _normalizeRelativePath(String relPath) {
    return WorkspaceRelativePath.parse(relPath, allowRoot: true).value;
  }

  /// Resuelve y verifica que [relPath] permanezca estrictamente confinado dentro de [rootPath]
  /// incluso tras resolver enlaces simbólicos.
  String _resolveSafePath(
    String relPath,
    String rootPath, {
    bool allowRoot = false,
  }) {
    final cleanRel = _normalizeRelativePath(relPath);
    if (!allowRoot && cleanRel.isEmpty) {
      throw ArgumentError(
        'No se permite operar directamente sobre la raiz del espacio de trabajo',
      );
    }

    final rootDir = Directory(rootPath);
    if (!rootDir.existsSync()) {
      rootDir.createSync(recursive: true);
    }
    final canonicalRoot = rootDir.resolveSymbolicLinksSync();
    final targetPath = cleanRel.isEmpty
        ? canonicalRoot
        : '$canonicalRoot${Platform.pathSeparator}${cleanRel.replaceAll('/', Platform.pathSeparator)}';

    // Verificar contención por enlaces simbólicos en el ancestro existente más cercano
    var probe = Directory(targetPath);
    final trailingSegments = <String>[];
    while (!probe.existsSync() && probe.parent.path != probe.path) {
      trailingSegments.add(probe.path.split(Platform.pathSeparator).last);
      probe = probe.parent;
    }
    final canonicalBase = probe.existsSync()
        ? probe.resolveSymbolicLinksSync()
        : probe.absolute.path;
    final canonicalTarget = trailingSegments.isEmpty
        ? canonicalBase
        : '$canonicalBase${Platform.pathSeparator}${trailingSegments.reversed.join(Platform.pathSeparator)}';

    final isInside =
        canonicalTarget == canonicalRoot ||
        canonicalTarget.startsWith('$canonicalRoot${Platform.pathSeparator}');
    if (!isInside) {
      throw ArgumentError(
        'Acceso denegado fuera del sandbox del workspace: $relPath',
      );
    }
    if (!allowRoot && canonicalTarget == canonicalRoot) {
      throw ArgumentError(
        'No se permite operar directamente sobre la raiz del espacio de trabajo',
      );
    }
    return canonicalTarget;
  }

  @override
  Future<StudioFolderEntity> loadRootWorkspace() async {
    final rootPath = await getRootPath();
    final rootDir = Directory(rootPath);

    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
      await _seedDefaultWorkspaceStructure(rootDir);
    } else {
      // Si el directorio existe pero está completamente vacío, sembramos la plantilla base
      final entries = await rootDir.list().toList();
      if (entries.isEmpty) {
        await _seedDefaultWorkspaceStructure(rootDir);
      }
    }

    return _scanDirectoryRecursively(rootDir, rootPath);
  }

  /// Sembrado inicial de directorios y archivos canónicos de estudio.
  Future<void> _seedDefaultWorkspaceStructure(Directory rootDir) async {
    final scoresDir = Directory('${rootDir.path}/Partituras & Notación');
    final audioDir = Directory('${rootDir.path}/Tomas de Audio & WAV');
    final tuningsDir = Directory('${rootDir.path}/Presets de Afinación');
    final djDir = Directory('${rootDir.path}/Modelos Consola DJ');

    await scoresDir.create(recursive: true);
    await audioDir.create(recursive: true);
    await tuningsDir.create(recursive: true);
    await djDir.create(recursive: true);

    // Archivos semilla
    await _atomicFileWriter.writeStringAtomically(
      '${scoresDir.path}/Sonata No. 1 en C Mayor.musicxml',
      '<?xml version="1.0" encoding="UTF-8"?>\n<score-partwise version="3.1"><work><work-title>Sonata No. 1</work-title></work></score-partwise>',
      keepBackup: false,
    );

    // Archivos semilla binarios provistos por adaptador externo (sin acoplar core a features)
    if (_seedProvider != null) {
      final binarySeeds = await _seedProvider.buildSeedBinaryFiles();
      for (final entry in binarySeeds.entries) {
        final safePath = _resolveSafePath(entry.key, rootDir.path);
        await _atomicFileWriter.writeBytesAtomically(
          safePath,
          entry.value,
          keepBackup: false,
        );
      }
    }

    await _atomicFileWriter.writeStringAtomically(
      '${tuningsDir.path}/Temperamento_Pitagorico.tpreset',
      '{"presetName": "Pitagórico", "referenceA4": 440.0}',
      keepBackup: false,
    );

    await _atomicFileWriter.writeStringAtomically(
      '${djDir.path}/Pioneer_DDJ_FLX4.djblueprint',
      '{"model": "DDJ-FLX4", "decks": 2}',
      keepBackup: false,
    );
  }

  /// Escanea recursivamente un directorio y construye la jerarquía inmutable de dominio.
  Future<StudioFolderEntity> _scanDirectoryRecursively(
    Directory dir,
    String rootPath,
  ) async {
    final now = DateTime.now().microsecondsSinceEpoch;
    final dirPath = dir.path;
    final sep = Platform.pathSeparator;
    final normRoot = rootPath.endsWith(sep)
        ? rootPath.substring(0, rootPath.length - 1)
        : rootPath;
    final relativePath = dirPath == normRoot
        ? '/'
        : dirPath.replaceFirst('$normRoot$sep', '/').replaceAll('\\', '/');
    final folderName = dirPath == normRoot
        ? 'PROYECTO TUNNER'
        : dirPath.split(sep).last;
    final folderId = dirPath == normRoot
        ? 'root'
        : 'folder_${relativePath.hashCode.abs()}';

    final children = <StudioFileSystemNode>[];

    try {
      final entities = await dir.list(followLinks: false).toList();
      // Ordenar: primero carpetas alfabéticamente, luego archivos alfabéticamente
      entities.sort((a, b) {
        if (a is Directory && b is! Directory) return -1;
        if (a is! Directory && b is Directory) return 1;
        return a.path.toLowerCase().compareTo(b.path.toLowerCase());
      });

      for (final entity in entities) {
        final entityName = entity.path.split(Platform.pathSeparator).last;
        if (entityName == trashFolderName) {
          continue;
        }
        if (entity is Directory) {
          final subFolder = await _scanDirectoryRecursively(entity, rootPath);
          children.add(subFolder);
        } else if (entity is File) {
          final fileName = entity.path.split(Platform.pathSeparator).last;
          final fileRelPath = entity.path
              .replaceFirst('$normRoot$sep', '/')
              .replaceAll('\\', '/');
          final fileType = StudioFileType.fromFileName(fileName);
          int size = 0;
          int modified = now;
          try {
            size = await entity.length();
            modified = (await entity.lastModified()).microsecondsSinceEpoch;
          } catch (e) {
            _logger.warning(
              'LocalDiskStudioFileSystemRepository',
              'Metadatos de archivo inaccesibles: $e',
            );
          }

          children.add(
            StudioFileEntity(
              id: 'file_${fileRelPath.hashCode.abs()}',
              name: fileName,
              relativePath: fileRelPath,
              modifiedAtMicros: modified,
              extension: StudioFileType.extractExtension(fileName, fileType),
              fileType: fileType,
              sizeBytes: size,
            ),
          );
        }
      }
    } catch (e) {
      _logger.warning(
        'LocalDiskStudioFileSystemRepository',
        'Error escaneando ${dir.path}: $e',
      );
    }

    return StudioFolderEntity(
      id: folderId,
      name: folderName,
      relativePath: relativePath,
      modifiedAtMicros: now,
      isExpanded: true,
      children: children,
    );
  }

  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    final rootPath = await getRootPath();
    final safePath = _resolveSafePath(relativePath, rootPath);
    await _atomicFileWriter.writeBytesAtomically(
      safePath,
      bytes,
      keepBackup: false,
    );
  }

  @override
  Future<void> saveStream({
    required String relativePath,
    required Stream<List<int>> chunks,
  }) async {
    final rootPath = await getRootPath();
    final safePath = _resolveSafePath(relativePath, rootPath);
    final target = File(safePath);
    await target.parent.create(recursive: true);
    final temp = File(
      '$safePath.partial-${DateTime.now().microsecondsSinceEpoch}',
    );
    final sink = temp.openWrite();
    try {
      await for (final chunk in chunks) {
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      await temp.rename(safePath);
    } catch (error, stackTrace) {
      try {
        await sink.close();
      } catch (_) {
        // Keep the original stream or filesystem failure.
      }
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // The original failure is more useful than secondary cleanup errors.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  @override
  Future<String> resolveExistingFilePath(String relativePath) async {
    final safePath = _resolveSafePath(relativePath, await getRootPath());
    final file = File(safePath);
    if (!await file.exists()) {
      throw FileSystemException('El archivo físico no existe', safePath);
    }
    final resolved = await file.resolveSymbolicLinks();
    final root = Directory(await getRootPath()).resolveSymbolicLinksSync();
    final rootPrefix = root.endsWith(Platform.pathSeparator)
        ? root
        : '$root${Platform.pathSeparator}';
    if (resolved != root && !resolved.startsWith(rootPrefix)) {
      throw FileSystemException(
        'El archivo resuelto sale del workspace',
        resolved,
      );
    }
    return resolved;
  }

  @override
  Future<void> removeFile(String relativePath) async {
    final path = _resolveSafePath(relativePath, await getRootPath());
    final entityType = FileSystemEntity.typeSync(path, followLinks: false);
    if (entityType == FileSystemEntityType.notFound) return;
    if (entityType == FileSystemEntityType.directory) {
      throw FileSystemException(
        'Se esperaba un archivo, no un directorio',
        path,
      );
    }
    if (entityType == FileSystemEntityType.link) {
      await Link(path).delete();
      return;
    }
    await File(path).delete();
  }

  @override
  Future<Uint8List> readFile(String relativePath) async {
    final rootPath = await getRootPath();
    final safePath = _resolveSafePath(relativePath, rootPath);
    final file = File(safePath);
    if (!await file.exists()) {
      throw FileSystemException('El archivo físico no existe', file.path);
    }
    return file.readAsBytes();
  }

  @override
  Future<void> createFolder(String relativePath) async {
    final rootPath = await getRootPath();
    final safePath = _resolveSafePath(relativePath, rootPath);
    final dir = Directory(safePath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  @override
  Future<void> deletePath(String relativePath) async {
    final rootPath = await getRootPath();
    final safePath = _resolveSafePath(relativePath, rootPath, allowRoot: false);
    final canonicalRoot = Directory(rootPath).resolveSymbolicLinksSync();
    final trashRootPath =
        '$canonicalRoot${Platform.pathSeparator}$trashFolderName';

    if (safePath == trashRootPath) {
      throw ArgumentError(
        'No se permite eliminar la papelera del espacio de trabajo',
      );
    }

    final entityType = FileSystemEntity.typeSync(safePath, followLinks: false);
    if (entityType == FileSystemEntityType.notFound) {
      return;
    }

    // Si ya reside dentro de .trash, se permite la purga definitiva.
    if (safePath.startsWith('$trashRootPath${Platform.pathSeparator}')) {
      if (entityType == FileSystemEntityType.directory) {
        await Directory(safePath).delete(recursive: true);
      } else {
        await File(safePath).delete();
      }
      return;
    }

    final trashDir = Directory(trashRootPath);
    if (!await trashDir.exists()) {
      await trashDir.create(recursive: true);
    }

    final baseName = safePath
        .split(Platform.pathSeparator)
        .where((s) => s.isNotEmpty)
        .last;
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    var trashTargetPath =
        '$trashRootPath${Platform.pathSeparator}${timestamp}_$baseName';
    var disambiguator = 1;
    while (FileSystemEntity.typeSync(trashTargetPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      trashTargetPath =
          '$trashRootPath${Platform.pathSeparator}${timestamp}_${disambiguator}_$baseName';
      disambiguator++;
    }

    if (entityType == FileSystemEntityType.directory) {
      await Directory(safePath).rename(trashTargetPath);
    } else if (entityType == FileSystemEntityType.link) {
      await Link(safePath).rename(trashTargetPath);
    } else {
      await File(safePath).rename(trashTargetPath);
    }
  }

  @override
  Future<void> movePath({
    required String oldRelativePath,
    required String newRelativePath,
  }) async {
    final rootPath = await getRootPath();
    final oldPath = _resolveSafePath(
      oldRelativePath,
      rootPath,
      allowRoot: false,
    );
    final newPath = _resolveSafePath(
      newRelativePath,
      rootPath,
      allowRoot: false,
    );

    final oldType = FileSystemEntity.typeSync(oldPath, followLinks: false);
    if (oldType == FileSystemEntityType.notFound) {
      return;
    }

    if (oldPath == newPath) {
      return;
    }

    final destType = FileSystemEntity.typeSync(newPath, followLinks: false);
    if (destType != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'El destino ya existe; no se permite sobrescribir en movePath',
        newPath,
      );
    }

    if (oldType == FileSystemEntityType.directory &&
        newPath.startsWith('$oldPath${Platform.pathSeparator}')) {
      throw ArgumentError(
        'No se puede mover una carpeta dentro de su propia jerarquia: $newRelativePath',
      );
    }

    if (oldType == FileSystemEntityType.directory) {
      final newDir = Directory(newPath);
      await newDir.parent.create(recursive: true);
      await Directory(oldPath).rename(newPath);
      return;
    }

    final newFile = File(newPath);
    await newFile.parent.create(recursive: true);
    await File(oldPath).rename(newPath);
  }

  @override
  Future<bool> openInSystemExplorer(String relativePath) async {
    final workspacePath = WorkspaceRelativePath.parse(
      relativePath,
      allowRoot: true,
    );
    try {
      final rootPath = await getRootPath();
      final safePath = _resolveSafePath(
        workspacePath.rooted,
        rootPath,
        allowRoot: true,
      );

      String targetDirPath;
      final file = File(safePath);
      if (await file.exists()) {
        targetDirPath = file.parent.path;
      } else {
        final dir = Directory(safePath);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        targetDirPath = dir.path;
      }

      return await _systemExplorerLauncher.openDirectory(targetDirPath);
    } catch (e, st) {
      _logger.warning(
        'LocalDiskStudioFileSystemRepository',
        'No se pudo abrir la ruta en el explorador del sistema ($relativePath): $e',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }
}
