import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/i_platform_file_gateway.dart';

/// Implementación concreta de infraestructura para selector nativo de archivos,
/// exploración local didáctica y rutas de documentos, con topes previos de lectura
/// verificados mediante `stat()` según categoría/extensión.
class PlatformFileGateway
    implements
        IPlatformFileGateway,
        IStudioDiskBrowserGateway,
        IPlatformFileStreamingPicker {
  /// Tope por defecto para archivos de texto, notación y configuración (16 MB).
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

  final IStudioLogger _logger;
  final int maxTextReadBytes;
  final int maxDocumentOrProjectReadBytes;
  final int maxAudioReadBytes;

  const PlatformFileGateway({
    IStudioLogger logger = const NoOpStudioLogger(),
    this.maxTextReadBytes = defaultMaxTextReadBytes,
    this.maxDocumentOrProjectReadBytes = defaultMaxDocumentOrProjectReadBytes,
    this.maxAudioReadBytes = defaultMaxAudioReadBytes,
  }) : _logger = logger;

  /// Determina el tope máximo de lectura permitido en bytes según la extensión de [filePath].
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

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    final lowerExts = allowedExtensions
        ?.map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();

    // En Windows el diálogo nativo es insensible a mayúsculas y funciona
    // óptimamente con FileType.custom y extensiones en minúsculas sin duplicados.
    // En Linux (zenity/kdialog/portal), FileType.custom con listas largas de
    // extensiones mixtas puede bloquear el filtro a un solo tipo (p. ej. PDF),
    // por lo que para selectores multi-formato usamos FileType.any.
    final bool useCustomFilter;
    final List<String>? effectiveExts;
    if (lowerExts == null || lowerExts.isEmpty) {
      useCustomFilter = false;
      effectiveExts = null;
    } else if (Platform.isLinux) {
      useCustomFilter = lowerExts.length <= 1;
      effectiveExts = useCustomFilter
          ? lowerExts
                .expand((e) => <String>[e.toLowerCase(), e.toUpperCase()])
                .toSet()
                .toList()
          : null;
    } else {
      useCustomFilter = true;
      effectiveExts = lowerExts;
    }

    final files = await FilePicker.pickFiles(
      type: useCustomFilter ? FileType.custom : FileType.any,
      allowedExtensions: effectiveExts,
    );

    if (files.isEmpty) return null;
    final picked = files.first;
    final targetNameOrPath = (picked.path != null && picked.path!.isNotEmpty)
        ? picked.path!
        : picked.name;
    final maxBytes = maxAllowedReadBytesForPath(targetNameOrPath);
    final knownSize = picked.lengthSync();
    if (knownSize != null && knownSize > maxBytes) {
      throw FileSystemException(
        'El archivo seleccionado excede el tope máximo de lectura ($knownSize bytes > $maxBytes bytes)',
        targetNameOrPath,
      );
    }

    if (picked.path != null && picked.path!.isNotEmpty) {
      final bytes = await readFileBytes(picked.path!);
      if (bytes != null && bytes.isNotEmpty) {
        return PlatformPickedFile(
          name: picked.name,
          path: picked.path,
          bytes: bytes,
        );
      }
    }

    final asyncSize = knownSize ?? await picked.length();
    if (asyncSize != null && asyncSize > maxBytes) {
      throw FileSystemException(
        'El archivo seleccionado excede el tope máximo de lectura ($asyncSize bytes > $maxBytes bytes)',
        targetNameOrPath,
      );
    }

    final bytes = await picked.readAsBytes();
    if (bytes.length > maxBytes) {
      throw FileSystemException(
        'El archivo seleccionado excede el tope máximo de lectura (${bytes.length} bytes > $maxBytes bytes)',
        targetNameOrPath,
      );
    }
    return PlatformPickedFile(
      name: picked.name,
      path: picked.path,
      bytes: bytes,
    );
  }

  @override
  Future<PlatformPickedFile?> pickFileForStreaming({
    List<String>? allowedExtensions,
  }) async {
    final lowerExtensions = allowedExtensions
        ?.map((extension) => extension.trim().toLowerCase())
        .where((extension) => extension.isNotEmpty)
        .toSet()
        .toList();
    final customFilter =
        !Platform.isLinux &&
        lowerExtensions != null &&
        lowerExtensions.isNotEmpty;
    final files = await FilePicker.pickFiles(
      type: customFilter ? FileType.custom : FileType.any,
      allowedExtensions: customFilter ? lowerExtensions : null,
    );
    if (files.isEmpty) return null;
    final file = files.first;
    final path = file.path;
    if (path == null || path.isEmpty) return null;
    return PlatformPickedFile(name: file.name, path: path);
  }

  @override
  Stream<List<int>> openFileRead(String filePath) => File(filePath).openRead();

  @override
  Future<String> getDocumentsDirectoryPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  @override
  Future<String> getTemporaryDirectoryPath() async {
    final dir = await getTemporaryDirectory();
    return dir.path;
  }

  /// Guarda bytes exportados (MIDI, PDF, MusicXML) en el directorio de documentos del dispositivo.
  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async {
    final dirPath = await getDocumentsDirectoryPath();
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File('$dirPath${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<List<StudioQuickDirectory>> getQuickDirectories() async {
    final results = <StudioQuickDirectory>[];
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];

    if (home != null && home.isNotEmpty) {
      final candidates = <(String label, List<String> subdirs, String icon)>[
        ('Música', ['Música', 'Music'], 'music'),
        ('Descargas', ['Descargas', 'Downloads'], 'downloads'),
        ('Documentos', ['Documentos', 'Documents'], 'docs'),
        ('Escritorio', ['Escritorio', 'Desktop'], 'desktop'),
      ];
      for (final (label, subdirs, icon) in candidates) {
        for (final sub in subdirs) {
          final dir = Directory('$home${Platform.pathSeparator}$sub');
          if (await dir.exists()) {
            results.add(
              StudioQuickDirectory(label: label, path: dir.path, iconKey: icon),
            );
            break;
          }
        }
      }
      final homeDir = Directory(home);
      if (await homeDir.exists()) {
        results.add(
          StudioQuickDirectory(
            label: 'Inicio',
            path: homeDir.path,
            iconKey: 'home',
          ),
        );
      }
    }

    try {
      final appDocs = await getDocumentsDirectoryPath();
      if (appDocs.isNotEmpty && results.every((r) => r.path != appDocs)) {
        results.add(
          StudioQuickDirectory(
            label: 'Estudio',
            path: appDocs,
            iconKey: 'studio',
          ),
        );
      }
    } catch (_) {
      // Ignorar si no hay path_provider disponible
    }

    return results;
  }

  @override
  Future<List<StudioDiskEntry>> listDirectoryEntries(
    String directoryPath, {
    Set<String>? allowedExtensions,
  }) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return const <StudioDiskEntry>[];

    final entries = <StudioDiskEntry>[];
    final allowedLower = allowedExtensions
        ?.map((e) => e.toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
        .toSet();

    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue;

      if (entity is Directory) {
        entries.add(
          StudioDiskEntry(name: name, path: entity.path, isDirectory: true),
        );
      } else if (entity is File) {
        final dotIdx = name.lastIndexOf('.');
        final ext = dotIdx >= 0 ? name.substring(dotIdx + 1).toLowerCase() : '';
        if (allowedLower != null &&
            allowedLower.isNotEmpty &&
            !allowedLower.contains(ext)) {
          continue;
        }
        int size = 0;
        try {
          size = await entity.length();
        } catch (e, st) {
          _logger.warning(
            'PlatformFileGateway',
            'No se pudo leer el tamaño del archivo ${entity.path}',
            error: e,
            stackTrace: st,
          );
        }
        entries.add(
          StudioDiskEntry(
            name: name,
            path: entity.path,
            isDirectory: false,
            sizeBytes: size,
            extensionName: ext,
          ),
        );
      }
    }

    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  Future<File?> _statAndValidateFileForRead(String filePath) async {
    final file = File(filePath);
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) return null;
    if (stat.type != FileSystemEntityType.file) {
      throw FileSystemException(
        'La ruta no corresponde a un archivo regular',
        filePath,
      );
    }
    final maxBytes = maxAllowedReadBytesForPath(filePath);
    if (stat.size > maxBytes) {
      throw FileSystemException(
        'El archivo excede el tope máximo de lectura permitido '
        '(${stat.size} bytes > $maxBytes bytes)',
        filePath,
      );
    }
    return file;
  }

  @override
  Future<Uint8List?> readFileBytes(String filePath) async {
    final file = await _statAndValidateFileForRead(filePath);
    if (file == null) return null;
    return file.readAsBytes();
  }

  /// Lee un archivo de texto tras validar con `stat()` que no supera el tope de su categoría.
  Future<String?> readFileString(String filePath) async {
    final file = await _statAndValidateFileForRead(filePath);
    if (file == null) return null;
    return file.readAsString();
  }
}
