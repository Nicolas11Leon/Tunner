import 'dart:io';
import 'dart:typed_data';

import '../domain/i_platform_file_gateway.dart';

/// Implementacion Pure Dart de [IPlatformFileGateway] basada exclusivamente en `dart:io`.
///
/// Opera sobre un [rootDirectory] inyectado sin dependencias de `path_provider`,
/// `file_picker` ni `package:flutter/`, habilitando ejecucion determinista en CLI,
/// servidores MCP y pruebas headless, con confinamiento de rutas y topes previos
/// mediante `stat()` segun extension.
class PosixFileGateway implements IPlatformFileGateway, IStudioFileBytesReader {
  /// Tope por defecto para archivos de texto, notacion y configuracion (16 MB).
  static const int defaultMaxTextReadBytes = 16 * 1024 * 1024;

  /// Tope por defecto para documentos PDF, bancos SF2 y proyectos `.tunner` (64 MB).
  static const int defaultMaxDocumentOrProjectReadBytes = 64 * 1024 * 1024;

  /// Tope por defecto para pistas y streams de audio (256 MB).
  static const int defaultMaxAudioReadBytes = 256 * 1024 * 1024;

  static const Set<String> _textExtensions = {
    'xml',
    'musicxml',
    'abc',
    'json',
    'dsl',
    'tdsl',
    'tunnerdsl',
    'txt',
    'md',
    'midi',
    'mid',
    'kar',
    'csv',
    'yaml',
    'yml',
    'ly',
  };

  static const Set<String> _audioExtensions = {
    'wav',
    'mp3',
    'flac',
    'ogg',
    'aac',
    'm4a',
    'aiff',
    'aif',
    'opus',
    'wma',
    'pcm',
  };

  final Directory rootDirectory;
  final Directory? _temporaryDirectory;
  final int maxTextReadBytes;
  final int maxDocumentOrProjectReadBytes;
  final int maxAudioReadBytes;

  const PosixFileGateway({
    required this.rootDirectory,
    Directory? temporaryDirectory,
    this.maxTextReadBytes = defaultMaxTextReadBytes,
    this.maxDocumentOrProjectReadBytes = defaultMaxDocumentOrProjectReadBytes,
    this.maxAudioReadBytes = defaultMaxAudioReadBytes,
  }) : _temporaryDirectory = temporaryDirectory;

  String _trimTrailingSeparator(String path) {
    if (path.length <= 1) return path;
    if (path.endsWith('/') || path.endsWith('\\')) {
      return path.substring(0, path.length - 1);
    }
    return path;
  }

  /// Determina el tope maximo de lectura permitido en bytes segun la extension de [filePath].
  int maxAllowedReadBytesForPath(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final fileName = normalized.split('/').last;
    final dotIdx = fileName.lastIndexOf('.');
    final ext = dotIdx >= 0 ? fileName.substring(dotIdx + 1).toLowerCase() : '';
    if (_textExtensions.contains(ext)) {
      return maxTextReadBytes;
    }
    if (_audioExtensions.contains(ext)) {
      return maxAudioReadBytes;
    }
    return maxDocumentOrProjectReadBytes;
  }

  /// Lee los bytes de [filePath] dentro de [rootDirectory] validando confinamiento
  /// y tope maximo por extension mediante `stat()` previo.
  @override
  Future<Uint8List?> readFileBytes(String filePath) async {
    final file = await _resolveAndStatFileForRead(filePath);
    if (file == null) return null;
    return file.readAsBytes();
  }

  /// Lee texto de [filePath] dentro de [rootDirectory] validando confinamiento
  /// y tope maximo por extension mediante `stat()` previo.
  Future<String?> readFileString(String filePath) async {
    final file = await _resolveAndStatFileForRead(filePath);
    if (file == null) return null;
    return file.readAsString();
  }

  Future<File?> _resolveAndStatFileForRead(String rawPath) async {
    if (rawPath.trim().isEmpty ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(rawPath)) {
      throw FileSystemException('Ruta de archivo invalida', rawPath);
    }

    final canonicalRoot = rootDirectory.existsSync()
        ? rootDirectory.resolveSymbolicLinksSync()
        : _trimTrailingSeparator(rootDirectory.absolute.path);
    final isAbs =
        rawPath.startsWith('/') ||
        rawPath.startsWith(r'\') ||
        (rawPath.length >= 2 && rawPath[1] == ':');
    final rawUnified = rawPath.replaceAll('\\', '/');
    if (!isAbs && rawUnified.split('/').any((s) => s == '..')) {
      throw FileSystemException(
        'Acceso denegado: ruta fuera de rootDirectory',
        rawPath,
      );
    }

    final candidate = isAbs
        ? rawPath
        : '${_trimTrailingSeparator(canonicalRoot)}${Platform.pathSeparator}$rawPath';
    final normalizedCandidate = File(
      candidate,
    ).absolute.uri.normalizePath().toFilePath();
    final trimmedCandidate = _trimTrailingSeparator(normalizedCandidate);
    final rootWithSep = canonicalRoot.endsWith(Platform.pathSeparator)
        ? canonicalRoot
        : '$canonicalRoot${Platform.pathSeparator}';
    if (!trimmedCandidate.startsWith(rootWithSep)) {
      throw FileSystemException(
        'Acceso denegado: ruta fuera de rootDirectory',
        rawPath,
      );
    }

    final linkCheckType = FileSystemEntity.typeSync(
      trimmedCandidate,
      followLinks: false,
    );
    if (linkCheckType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Acceso denegado: enlace simbolico no permitido',
        rawPath,
      );
    }

    final file = File(trimmedCandidate);
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) return null;
    if (stat.type != FileSystemEntityType.file) {
      throw FileSystemException(
        'La ruta no corresponde a un archivo regular',
        trimmedCandidate,
      );
    }

    final resolvedTarget = file.resolveSymbolicLinksSync();
    if (!resolvedTarget.startsWith(rootWithSep)) {
      throw FileSystemException(
        'Acceso denegado: enlace simbolico fuera de rootDirectory',
        rawPath,
      );
    }

    final maxBytes = maxAllowedReadBytesForPath(trimmedCandidate);
    if (stat.size > maxBytes) {
      throw FileSystemException(
        'El archivo excede el tope maximo de lectura permitido '
        '(${stat.size} bytes > $maxBytes bytes)',
        trimmedCandidate,
      );
    }
    return file;
  }

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    return null;
  }

  @override
  Future<String> getDocumentsDirectoryPath() async {
    if (!await rootDirectory.exists()) {
      await rootDirectory.create(recursive: true);
    }
    return rootDirectory.path;
  }

  @override
  Future<String> getTemporaryDirectoryPath() async {
    final tempDir =
        _temporaryDirectory ??
        Directory(
          '${_trimTrailingSeparator(rootDirectory.path)}${Platform.pathSeparator}tmp',
        );
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    return tempDir.path;
  }

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async {
    final dirPath = await getDocumentsDirectoryPath();
    final sanitized = fileName
        .replaceAll('..', '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final safeName = sanitized.isEmpty ? 'export.bin' : sanitized;
    final file = File(
      '${_trimTrailingSeparator(dirPath)}${Platform.pathSeparator}$safeName',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
