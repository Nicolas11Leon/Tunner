import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import '../domain/project_storage_repository.dart';
import '../domain/tunner_project_package.dart';
import '../domain/tunner_tool_preset.dart';
import 'tunner_binary_project_codec.dart';

/// Implementación del repositorio de almacenamiento local en el sistema de archivos del usuario.
/// Ejecuta la codificación y decodificación ZLib de archivos en segundo plano con [Isolate.run]
/// para no bloquear el hilo de UI, incluye validación estricta anti Path Traversal y anti-symlinks
/// cuando se configura un [baseDirectoryPath], verificación previa con `stat()` y escritura atómica
/// (`.tmp` + `flush` + `.bak` + `rename`).
class LocalProjectStorageRepository implements ProjectStorageRepository {
  /// Tope máximo de lectura en disco por defecto para proyectos `.tunner` y presets `.tnt` (64 MB).
  static const int defaultMaxFileReadBytes = 64 * 1024 * 1024;

  static final RegExp _invalidFileNameChars = RegExp(r'[<>:"|?*\x00-\x1F\x7F]');

  final TunnerBinaryProjectCodec _codec;
  final String? baseDirectoryPath;
  final Future<String> Function()? _baseDirectoryProvider;
  final int maxFileReadBytes;
  String? _resolvedProviderBaseDirectoryPath;

  LocalProjectStorageRepository({
    TunnerBinaryProjectCodec? codec,
    this.baseDirectoryPath,
    Future<String> Function()? baseDirectoryProvider,
    this.maxFileReadBytes = defaultMaxFileReadBytes,
  }) : _codec = codec ?? TunnerBinaryProjectCodec(),
       _baseDirectoryProvider = baseDirectoryProvider;

  /// Valida un nombre lógico de proyecto o preset sin separadores ni caracteres inválidos.
  static void validateProjectName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty ||
        trimmed == '.' ||
        trimmed == '..' ||
        trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains(r'\') ||
        _invalidFileNameChars.hasMatch(trimmed)) {
      throw FileSystemException(
        'Nombre de proyecto inválido: contiene separadores o caracteres prohibidos',
        rawName,
      );
    }
  }

  /// Sanea un nombre arbitrario de proyecto para convertirlo en un nombre de archivo seguro.
  static String sanitizeProjectFileName(
    String rawName, {
    String extension = '.tunner',
  }) {
    var sanitized = rawName
        .trim()
        .replaceAll('..', '_')
        .replaceAll('/', '_')
        .replaceAll(r'\', '_')
        .replaceAll(_invalidFileNameChars, '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    sanitized = sanitized.replaceAll(RegExp(r'^[._]+|[._]+$'), '');
    if (sanitized.isEmpty) {
      sanitized = 'proyecto';
    }
    if (extension.isNotEmpty &&
        !sanitized.toLowerCase().endsWith(extension.toLowerCase())) {
      sanitized = '$sanitized$extension';
    }
    return sanitized;
  }

  @override
  Uint8List encodeProjectToBytes(TunnerProjectPackage project) {
    return _codec.encodeProject(project);
  }

  @override
  TunnerProjectPackage loadProjectFromBytes(Uint8List bytes) {
    return _codec.decodeProject(bytes);
  }

  @override
  Uint8List encodeToolPresetToBytes(TunnerToolPreset tool) {
    return _codec.encodeToolPreset(tool);
  }

  @override
  TunnerToolPreset loadToolPresetFromBytes(Uint8List bytes) {
    return _codec.decodeToolPreset(bytes);
  }

  @override
  Future<void> saveProject(
    String filePath,
    TunnerProjectPackage project,
  ) async {
    final safePath = await _resolveAndValidatePathAsync(filePath);
    final maxBytes = _codec.maxAllowedDecompressedBytes;
    final bytes = await Isolate.run(
      () => TunnerBinaryProjectCodec(
        maxAllowedDecompressedBytes: maxBytes,
      ).encodeProject(project),
    );
    await _writeBytesAtomically(safePath, bytes);
  }

  @override
  Future<TunnerProjectPackage> loadProject(String filePath) async {
    final safePath = await _resolveAndValidatePathAsync(filePath);
    final file = await _validateRegularFileForRead(
      rawPath: filePath,
      safePath: safePath,
      entityLabel: 'proyecto',
    );
    final bytes = await file.readAsBytes();
    final maxBytes = _codec.maxAllowedDecompressedBytes;
    return Isolate.run(
      () => TunnerBinaryProjectCodec(
        maxAllowedDecompressedBytes: maxBytes,
      ).decodeProject(bytes),
    );
  }

  @override
  Future<void> saveToolPreset(String filePath, TunnerToolPreset tool) async {
    final safePath = await _resolveAndValidatePathAsync(filePath);
    final maxBytes = _codec.maxAllowedDecompressedBytes;
    final bytes = await Isolate.run(
      () => TunnerBinaryProjectCodec(
        maxAllowedDecompressedBytes: maxBytes,
      ).encodeToolPreset(tool),
    );
    await _writeBytesAtomically(safePath, bytes);
  }

  @override
  Future<TunnerToolPreset> loadToolPreset(String filePath) async {
    final safePath = await _resolveAndValidatePathAsync(filePath);
    final file = await _validateRegularFileForRead(
      rawPath: filePath,
      safePath: safePath,
      entityLabel: 'herramienta',
    );
    final bytes = await file.readAsBytes();
    final maxBytes = _codec.maxAllowedDecompressedBytes;
    return Isolate.run(
      () => TunnerBinaryProjectCodec(
        maxAllowedDecompressedBytes: maxBytes,
      ).decodeToolPreset(bytes),
    );
  }

  /// Verifica sin seguir enlaces simbólicos (`followLinks: false`) que [safePath]
  /// sea un archivo regular existente, contenido canónicamente dentro del directorio
  /// base efectivo (cuando está configurado) y dentro del límite [maxFileReadBytes].
  Future<File> _validateRegularFileForRead({
    required String rawPath,
    required String safePath,
    required String entityLabel,
  }) async {
    final entityType = await FileSystemEntity.type(
      safePath,
      followLinks: false,
    );
    if (entityType == FileSystemEntityType.notFound) {
      throw FileSystemException(
        'El archivo de $entityLabel no existe',
        safePath,
      );
    }
    if (entityType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Acceso denegado: enlace simbolico no permitido',
        rawPath,
      );
    }
    if (entityType != FileSystemEntityType.file) {
      throw FileSystemException(
        'La ruta no corresponde a un archivo regular de $entityLabel',
        safePath,
      );
    }

    final file = File(safePath);
    final effectiveBase = await _getEffectiveBaseDirectoryPath();
    if (effectiveBase != null && effectiveBase.trim().isNotEmpty) {
      final resolvedBase = await Directory(
        effectiveBase,
      ).resolveSymbolicLinks();
      final resolvedTarget = await file.resolveSymbolicLinks();
      final sep = Platform.pathSeparator;
      final resolvedBaseWithSep = resolvedBase.endsWith(sep)
          ? resolvedBase
          : '$resolvedBase$sep';
      if (!_pathStartsWith(resolvedTarget, resolvedBaseWithSep)) {
        throw FileSystemException(
          'Acceso denegado: ruta fuera del directorio base permitido (Path Traversal)',
          rawPath,
        );
      }
    }

    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) {
      throw FileSystemException(
        'La ruta no corresponde a un archivo regular de $entityLabel',
        safePath,
      );
    }
    if (stat.size > maxFileReadBytes) {
      throw FileSystemException(
        'El archivo de $entityLabel excede el limite maximo de lectura permitido '
        '(${stat.size} bytes > $maxFileReadBytes bytes)',
        safePath,
      );
    }
    return file;
  }

  @override
  Future<List<String>> listProjects({String? directoryPath}) async {
    final effectiveBase = await _getEffectiveBaseDirectoryPath();
    final targetDirPath = directoryPath ?? effectiveBase;
    if (targetDirPath == null || targetDirPath.trim().isEmpty) {
      return const [];
    }

    final safeDirPath = await _resolveAndValidatePathAsync(
      targetDirPath,
      allowExactBase: true,
    );
    final dir = Directory(safeDirPath);
    if (!await dir.exists()) {
      return const [];
    }

    final projectPaths = <String>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.tunner')) {
        projectPaths.add(entity.path);
      }
    }
    projectPaths.sort();
    return projectPaths;
  }

  Future<void> _writeBytesAtomically(String safePath, Uint8List bytes) async {
    final targetFile = File(safePath);
    await targetFile.parent.create(recursive: true);

    final targetType = await FileSystemEntity.type(
      safePath,
      followLinks: false,
    );
    if (targetType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Acceso denegado: enlace simbolico no permitido',
        safePath,
      );
    }
    final effectiveBase = await _getEffectiveBaseDirectoryPath();
    if (effectiveBase != null && effectiveBase.trim().isNotEmpty) {
      final resolvedBase = await Directory(
        effectiveBase,
      ).resolveSymbolicLinks();
      final resolvedParent = await targetFile.parent.resolveSymbolicLinks();
      final sep = Platform.pathSeparator;
      final resolvedBaseWithSep = resolvedBase.endsWith(sep)
          ? resolvedBase
          : '$resolvedBase$sep';
      if (!(_pathsEqual(resolvedParent, resolvedBase) ||
          _pathStartsWith(resolvedParent, resolvedBaseWithSep))) {
        throw FileSystemException(
          'Acceso denegado: ruta fuera del directorio base permitido (Path Traversal)',
          safePath,
        );
      }
    }

    final tmpFile = File(
      '$safePath.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    final bakFile = File('$safePath.bak');

    await tmpFile.writeAsBytes(bytes, flush: true);

    bool movedToBak = false;
    try {
      if (await targetFile.exists()) {
        if (await bakFile.exists()) {
          await bakFile.delete();
        }
        await targetFile.rename(bakFile.path);
        movedToBak = true;
      }
      await tmpFile.rename(safePath);
    } catch (e) {
      if (movedToBak && !await targetFile.exists() && await bakFile.exists()) {
        try {
          await bakFile.rename(safePath);
        } catch (_) {
          // Mantener .bak disponible para recuperacion manual si falla la restauracion
        }
      }
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {
          // Ignorar fallo al limpiar archivo temporal
        }
      }
      rethrow;
    }
  }

  Future<String?> _getEffectiveBaseDirectoryPath() async {
    if (_baseDirectoryProvider != null) {
      final provided =
          _resolvedProviderBaseDirectoryPath ?? await _baseDirectoryProvider();
      if (provided.trim().isNotEmpty) {
        _resolvedProviderBaseDirectoryPath = provided;
        return provided;
      }
    }
    return baseDirectoryPath;
  }

  Future<String> _resolveAndValidatePathAsync(
    String rawPath, {
    bool allowExactBase = false,
  }) async {
    final effectiveBase = await _getEffectiveBaseDirectoryPath();
    return _resolveAndValidatePathWithBase(
      rawPath,
      effectiveBase,
      allowExactBase: allowExactBase,
    );
  }

  /// Valida que [rawPath] no contenga caracteres inválidos ni escape fuera de [base]
  /// mediante secuencias `..`, rutas absolutas externas o enlaces simbólicos.
  String _resolveAndValidatePathWithBase(
    String rawPath,
    String? base, {
    bool allowExactBase = false,
  }) {
    if (rawPath.trim().isEmpty ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(rawPath)) {
      throw FileSystemException('Ruta de archivo inválida', rawPath);
    }

    if (base == null || base.trim().isEmpty) {
      final normalizedRaw = _normalizeLexicalPath(rawPath);
      final segments = normalizedRaw.split(Platform.pathSeparator);
      for (int i = 0; i < segments.length; i++) {
        final seg = segments[i];
        if (seg.isEmpty) continue;
        if (seg == '..') {
          throw FileSystemException(
            'Secuencia de Path Traversal no permitida',
            rawPath,
          );
        }
        final isDrivePrefix = i == 0 && RegExp(r'^[A-Za-z]:$').hasMatch(seg);
        if (!isDrivePrefix && _invalidFileNameChars.hasMatch(seg)) {
          throw FileSystemException(
            'Caracteres inválidos en ruta de archivo',
            rawPath,
          );
        }
      }
      return rawPath;
    }

    final canonicalBase = _canonicalizePath(base);
    final lexicalBase = _normalizeLexicalPath(Directory(base).absolute.path);
    final isRelative = !_isAbsolutePath(rawPath);
    if (isRelative) {
      final rawUnified = rawPath.replaceAll('\\', '/');
      final rawSegments = rawUnified.split('/');
      for (final seg in rawSegments) {
        if (seg.isEmpty || seg == '.') continue;
        if (seg == '..') {
          throw FileSystemException(
            'Acceso denegado: secuencia ".." no permitida fuera del directorio base',
            rawPath,
          );
        }
        if (_invalidFileNameChars.hasMatch(seg)) {
          throw FileSystemException(
            'Acceso denegado: caracteres inválidos en nombre de archivo',
            rawPath,
          );
        }
      }
    }

    final sep = Platform.pathSeparator;
    final candidatePath = isRelative ? '$canonicalBase$sep$rawPath' : rawPath;
    final normalizedTarget = _normalizeLexicalPath(
      File(candidatePath).absolute.path,
    );

    final baseWithSep = canonicalBase.endsWith(sep)
        ? canonicalBase
        : '$canonicalBase$sep';
    final lexicalBaseWithSep = lexicalBase.endsWith(sep)
        ? lexicalBase
        : '$lexicalBase$sep';

    final bool lexicallyExactBase =
        _pathsEqual(normalizedTarget, canonicalBase) ||
        _pathsEqual(normalizedTarget, lexicalBase);
    final String? matchedLexicalPrefix =
        _pathStartsWith(normalizedTarget, baseWithSep)
        ? baseWithSep
        : (_pathStartsWith(normalizedTarget, lexicalBaseWithSep)
              ? lexicalBaseWithSep
              : null);
    final bool lexicallyInsideBase = matchedLexicalPrefix != null;

    if (!(lexicallyInsideBase || (allowExactBase && lexicallyExactBase))) {
      throw FileSystemException(
        'Acceso denegado: ruta fuera del directorio base permitido (Path Traversal)',
        rawPath,
      );
    }

    // Validar segmentos relativos desde canonicalBase y bloquear enlaces simbólicos
    if (lexicallyInsideBase) {
      final relativePart = normalizedTarget.substring(
        matchedLexicalPrefix.length,
      );
      final relSegments = relativePart
          .split(sep)
          .where((s) => s.isNotEmpty)
          .toList();

      String walkPath = canonicalBase;
      for (int i = 0; i < relSegments.length; i++) {
        final seg = relSegments[i];
        if (seg == '..' || _invalidFileNameChars.hasMatch(seg)) {
          throw FileSystemException(
            'Acceso denegado: segmento de ruta inválido',
            rawPath,
          );
        }
        walkPath = '$walkPath$sep$seg';
        final entityType = FileSystemEntity.typeSync(
          walkPath,
          followLinks: false,
        );
        if (entityType == FileSystemEntityType.link) {
          throw FileSystemException(
            'Acceso denegado: enlace simbolico no permitido',
            rawPath,
          );
        }
      }
    }

    final canonicalTarget = _canonicalizePath(candidatePath);
    final isExactBase = _pathsEqual(canonicalTarget, canonicalBase);
    final isInsideBase = _pathStartsWith(canonicalTarget, baseWithSep);

    if (!(isInsideBase || (allowExactBase && isExactBase))) {
      throw FileSystemException(
        'Acceso denegado: ruta fuera del directorio base permitido (Path Traversal)',
        rawPath,
      );
    }

    return canonicalTarget;
  }

  static bool _pathsEqual(String a, String b) {
    return Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
  }

  static bool _pathStartsWith(String path, String prefix) {
    return Platform.isWindows
        ? path.toLowerCase().startsWith(prefix.toLowerCase())
        : path.startsWith(prefix);
  }

  static bool _isAbsolutePath(String path) {
    if (path.startsWith('/') || path.startsWith(r'\')) return true;
    // Windows drive letter (ej. C:\...)
    if (path.length >= 2 && path[1] == ':') return true;
    return false;
  }

  /// Canoniza una ruta resolviendo segmentos `.` / `..` y enlaces simbólicos del ancestro más cercano existente.
  static String _canonicalizePath(String inputPath) {
    final normalized = _normalizeLexicalPath(File(inputPath).absolute.path);
    final entityType = FileSystemEntity.typeSync(
      normalized,
      followLinks: false,
    );
    if (entityType != FileSystemEntityType.notFound) {
      try {
        return File(normalized).resolveSymbolicLinksSync();
      } catch (_) {
        return normalized;
      }
    }

    // Si el archivo aún no existe, resolver enlaces simbólicos del directorio ancestro existente
    final pendingSegments = <String>[];
    String current = normalized;
    while (true) {
      final parent = Directory(current).parent.path;
      final baseName = current.substring(
        current.lastIndexOf(Platform.pathSeparator) + 1,
      );
      if (baseName.isNotEmpty) {
        pendingSegments.add(baseName);
      }
      if (parent == current) {
        break;
      }
      current = parent;
      if (FileSystemEntity.typeSync(current, followLinks: false) !=
          FileSystemEntityType.notFound) {
        try {
          current = Directory(current).resolveSymbolicLinksSync();
        } catch (_) {
          // Mantener ruta léxica si no se puede resolver symlink
        }
        break;
      }
    }

    final rebuilt = pendingSegments.isEmpty
        ? current
        : '$current${current.endsWith(Platform.pathSeparator) ? '' : Platform.pathSeparator}${pendingSegments.reversed.join(Platform.pathSeparator)}';
    return _normalizeLexicalPath(rebuilt);
  }

  static String _normalizeLexicalPath(String rawPath) {
    final sep = Platform.pathSeparator;
    final unified = rawPath.replaceAll('/', sep).replaceAll(r'\', sep);
    final isPosixAbsolute = unified.startsWith(sep);
    final segments = unified.split(sep);
    final stack = <String>[];

    for (final seg in segments) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isNotEmpty && stack.last != '..') {
          stack.removeLast();
        } else if (!isPosixAbsolute) {
          stack.add('..');
        }
      } else {
        stack.add(seg);
      }
    }

    if (isPosixAbsolute) {
      return '$sep${stack.join(sep)}';
    }
    return stack.join(sep);
  }
}
