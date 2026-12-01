import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Utilidad reutilizable para escrituras atomicas en disco local (`dart:io`).
///
/// Garantiza que nunca se trunque ni corrompa el archivo destino ante un fallo
/// de energia o terminacion abrupta (`SIGKILL`):
/// 1. Crea el directorio padre si no existe.
/// 2. Escribe en `$targetPath.tmp.$pid.<microseconds>` usando [RandomAccessFile]
///    con `writeFrom`, `flush()` y `close()`.
/// 3. Si [keepBackup] es `true` y el destino existe, rota el archivo previo a
///    `$targetPath.bak`.
/// 4. Ejecuta `rename()` atomico hacia [targetPath] e intenta sincronizar el
///    directorio padre (`fsync`) en plataformas POSIX sin fallar en Windows.
class AtomicFileWriter {
  static int _collisionCounter = 0;

  const AtomicFileWriter();

  /// Escribe [bytes] de forma atomica sobre [targetPath].
  Future<void> writeBytesAtomically(
    String targetPath,
    List<int> bytes, {
    bool keepBackup = true,
    Future<void> Function(String tempPath)? onBeforeRename,
  }) async {
    final targetFile = File(targetPath);
    final parentDir = targetFile.parent;
    if (!await parentDir.exists()) {
      await parentDir.create(recursive: true);
    }

    var tempPath =
        '$targetPath.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}';
    while (FileSystemEntity.typeSync(tempPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      _collisionCounter++;
      tempPath =
          '$targetPath.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}.$_collisionCounter';
    }

    final tempFile = File(tempPath);
    try {
      final raf = await tempFile.open(mode: FileMode.writeOnly);
      try {
        if (bytes.isNotEmpty) {
          await raf.writeFrom(bytes);
        }
        await raf.flush();
      } finally {
        await raf.close();
      }

      if (onBeforeRename != null) {
        await onBeforeRename(tempPath);
      }

      if (keepBackup && await targetFile.exists()) {
        await targetFile.copy('$targetPath.bak');
      }

      await tempFile.rename(targetPath);
      _syncDirectoryBestEffort(parentDir);
    } catch (_) {
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {
        // Ignorar errores secundarios al limpiar el temporal fallido.
      }
      rethrow;
    }
  }

  /// Codifica [content] con [encoding] y lo escribe de forma atomica sobre [targetPath].
  Future<void> writeStringAtomically(
    String targetPath,
    String content, {
    Encoding encoding = utf8,
    bool keepBackup = true,
    Future<void> Function(String tempPath)? onBeforeRename,
  }) {
    return writeBytesAtomically(
      targetPath,
      encoding.encode(content),
      keepBackup: keepBackup,
      onBeforeRename: onBeforeRename,
    );
  }

  void _syncDirectoryBestEffort(Directory dir) {
    if (Platform.isWindows) return;
    if (!Platform.isLinux &&
        !Platform.isMacOS &&
        !Platform.isAndroid &&
        !Platform.isIOS) {
      return;
    }

    try {
      final lib = DynamicLibrary.process();
      final openFn = lib
          .lookupFunction<
            Int32 Function(Pointer<Utf8>, Int32),
            int Function(Pointer<Utf8>, int)
          >('open');
      final fsyncFn = lib
          .lookupFunction<Int32 Function(Int32), int Function(int)>('fsync');
      final closeFn = lib
          .lookupFunction<Int32 Function(Int32), int Function(int)>('close');

      const int oRdonly = 0;
      final pathPtr = dir.path.toNativeUtf8();
      try {
        final fd = openFn(pathPtr, oRdonly);
        if (fd >= 0) {
          try {
            fsyncFn(fd);
          } finally {
            closeFn(fd);
          }
        }
      } finally {
        calloc.free(pathPtr);
      }
    } catch (_) {
      // Sincronizacion de directorio best-effort: no abortar en entornos sin libc/fsync.
    }
  }
}
