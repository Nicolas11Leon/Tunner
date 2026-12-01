import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../../concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../../../features/project_format/data/tunner_binary_project_codec.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../domain/i_tunner_package_codec.dart';
import '../domain/tunner_package_exceptions.dart';
import '../domain/tunner_project_manifest_entity.dart';
import '../domain/tunner_project_package_entity.dart';

class _ArchiveDecompressionBudget {
  final int maxAllowedBytes;
  int totalActualBytes = 0;

  _ArchiveDecompressionBudget(this.maxAllowedBytes);
}

class _BoundedZipOutputStream extends OutputStream {
  final _ArchiveDecompressionBudget budget;
  final String entryName;
  final OutputMemoryStream _inner = OutputMemoryStream();
  TunnerPackageSizeLimitExceededException? exceededException;

  _BoundedZipOutputStream({required this.budget, required this.entryName})
    : super(byteOrder: ByteOrder.littleEndian);

  void _recordBytes(int count) {
    if (count <= 0) return;
    budget.totalActualBytes += count;
    if (budget.totalActualBytes > budget.maxAllowedBytes) {
      exceededException = TunnerPackageSizeLimitExceededException(
        maxAllowedBytes: budget.maxAllowedBytes,
        observedBytes: budget.totalActualBytes,
        entryName: entryName,
      );
      throw exceededException!;
    }
  }

  @override
  int get length => _inner.length;

  @override
  void open() => _inner.open();

  @override
  Future<void> close() => _inner.close();

  @override
  void closeSync() => _inner.closeSync();

  @override
  bool get isOpen => _inner.isOpen;

  @override
  void clear() => _inner.clear();

  @override
  void flush() => _inner.flush();

  @override
  void writeByte(int value) {
    _recordBytes(1);
    _inner.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _recordBytes(length ?? bytes.length);
    _inner.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _recordBytes(stream.length);
    _inner.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _recordBytes(count);
    _inner.writeBackReference(distance, count);
  }

  @override
  Uint8List subset(int start, [int? end]) => _inner.subset(start, end);

  @override
  Uint8List getBytes() => _inner.getBytes();
}

/// Implementación de infraestructura para la serialización y deserialización
/// de proyectos musicales canónicos `.tunner` en memoria.
///
/// Utiliza el algoritmo estándar DEFLATE (ZIP) mediante el paquete `archive`
/// y genera firmas de verificación criptográfica SHA-256 mediante `package:crypto`.
class TunnerPackageCodecService implements ITunnerPackageCodec {
  /// Límite máximo de descompresión por defecto en memoria (64 MB) para prevenir ataques Zip-Bomb.
  static const int maxDecompressedSizeBytes = 64 * 1024 * 1024;

  /// Presupuesto máximo configurable de bytes descomprimidos reales por paquete.
  final int maxAllowedDecompressedBytes;

  /// Constructor canónico con presupuesto configurable de descompresión.
  const TunnerPackageCodecService({
    this.maxAllowedDecompressedBytes = maxDecompressedSizeBytes,
  });

  /// Ruta canónica del manifiesto maestro dentro del contenedor.
  static const String manifestFileName = 'manifest.json';

  /// Ruta de la matriz de enrutamiento y mastering de hardware.
  static const String routingMatrixFileName = 'routing_matrix.json';

  /// Ruta de la partitura musical vectorial estructurada.
  static const String scoreFileName = 'notation/score.json';

  /// Ruta del preset tímbrico y envolventes del sintetizador polifónico.
  static const String synthPresetFileName = 'instruments/synth_preset.json';

  /// Ruta del estado de sesión y platos de la consola DJ.
  static const String djSessionFileName = 'dj_workstation/session.json';

  /// Prefijo de directorio para archivos y stems de audio PCM.
  static const String audioVaultPrefix = 'audio_vault/stems/';

  @override
  Uint8List encodePackage(TunnerProjectPackageEntity package) {
    final archive = Archive();
    final generatedHashes = <String, String>{};

    // 1. Matriz de hardware de audio
    if (package.routingMatrixJson != null &&
        package.routingMatrixJson!.isNotEmpty) {
      final bytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert(package.routingMatrixJson),
        ),
      );
      generatedHashes[routingMatrixFileName] = _computeSha256Hex(bytes);
      archive.addFile(ArchiveFile(routingMatrixFileName, bytes.length, bytes));
    }

    // 2. Partitura musical activa
    if (package.scoreJson != null && package.scoreJson!.isNotEmpty) {
      final bytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert(package.scoreJson),
        ),
      );
      generatedHashes[scoreFileName] = _computeSha256Hex(bytes);
      archive.addFile(ArchiveFile(scoreFileName, bytes.length, bytes));
    }

    // 3. Preset de sintetizador polifónico
    if (package.synthPresetJson != null &&
        package.synthPresetJson!.isNotEmpty) {
      final bytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert(package.synthPresetJson),
        ),
      );
      generatedHashes[synthPresetFileName] = _computeSha256Hex(bytes);
      archive.addFile(ArchiveFile(synthPresetFileName, bytes.length, bytes));
    }

    // 4. Sesión DJ Pro
    if (package.djSessionJson != null && package.djSessionJson!.isNotEmpty) {
      final bytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert(package.djSessionJson),
        ),
      );
      generatedHashes[djSessionFileName] = _computeSha256Hex(bytes);
      archive.addFile(ArchiveFile(djSessionFileName, bytes.length, bytes));
    }

    // 5. Archivos de audio PCM / Stems
    for (final entry in package.audioFiles.entries) {
      final normalizedPath = entry.key.startsWith('audio_vault/')
          ? entry.key
          : '$audioVaultPrefix${entry.key}';
      final bytes = entry.value;
      generatedHashes[normalizedPath] = _computeSha256Hex(bytes);
      archive.addFile(ArchiveFile(normalizedPath, bytes.length, bytes));
    }

    // 6. Ensamblar manifest.json actualizado con todos los hashes calculados
    final updatedManifest = package.manifest.copyWith(
      fileHashes: generatedHashes,
      modifiedAt: DateTime.now(),
    );
    final manifestBytes = Uint8List.fromList(
      utf8.encode(updatedManifest.serializeJson(pretty: true)),
    );
    archive.addFile(
      ArchiveFile(manifestFileName, manifestBytes.length, manifestBytes),
    );

    // 7. Comprimir contenedor ZIP en memoria
    final zipEncoder = ZipEncoder();
    final encodedData = zipEncoder.encode(archive);
    return Uint8List.fromList(encodedData);
  }

  static void validateMagicBytes(Uint8List packageBytes) {
    if (packageBytes.length < 4) {
      throw const TunnerPackageInvalidFormatException(
        'El archivo .tunner es demasiado pequeño para contener una firma válida.',
      );
    }
    final isZip =
        packageBytes[0] == 0x50 &&
        packageBytes[1] == 0x4B &&
        packageBytes[2] == 0x03 &&
        packageBytes[3] == 0x04;
    final isTunp =
        packageBytes[0] == 0x54 &&
        packageBytes[1] == 0x55 &&
        packageBytes[2] == 0x4E &&
        packageBytes[3] == 0x50;

    if (!isZip && !isTunp) {
      throw const TunnerPackageInvalidFormatException(
        'El archivo .tunner está corrupto o tiene un formato desconocido (magic bytes inválidos: se esperaba PK\x03\x04 o TUNP).',
      );
    }
  }

  @override
  TunnerProjectPackageEntity decodePackage(
    Uint8List packageBytes, {
    bool verifyHashes = true,
  }) {
    if (packageBytes.isEmpty) {
      throw const TunnerPackageInvalidFormatException(
        'El paquete .tunner está vacío.',
      );
    }
    validateMagicBytes(packageBytes);

    if (packageBytes[0] == 0x54 &&
        packageBytes[1] == 0x55 &&
        packageBytes[2] == 0x4E &&
        packageBytes[3] == 0x50) {
      try {
        final binaryCodec = TunnerBinaryProjectCodec(
          maxAllowedDecompressedBytes: maxAllowedDecompressedBytes,
        );
        final binaryProject = binaryCodec.decodeProject(packageBytes);
        final manifest = TunnerProjectManifestEntity(
          id: binaryProject.projectId,
          title: binaryProject.projectName,
          author: binaryProject.author,
          createdAt: DateTime.fromMicrosecondsSinceEpoch(
            binaryProject.createdAtMicros,
          ),
          modifiedAt: DateTime.fromMicrosecondsSinceEpoch(
            binaryProject.updatedAtMicros,
          ),
          bpm: binaryProject.masterBpm,
        );
        SongPackage? primarySong;
        if (binaryProject.songPackages.isNotEmpty) {
          primarySong = binaryProject.songPackages.first;
        }
        return TunnerProjectPackageEntity(
          manifest: manifest,
          scoreJson: primarySong?.toMap(),
        );
      } catch (e) {
        throw TunnerPackageInvalidFormatException(
          'Error al decodificar proyecto binario .tunner (TUNP): $e',
        );
      }
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(packageBytes);
    } catch (e) {
      throw TunnerPackageInvalidFormatException(
        'El archivo no corresponde a un contenedor ZIP válido: $e',
      );
    }

    // Validar proteccion anti-Zip-Slip y cuota declarada anti-Zip-Bomb
    _validateArchiveEntries(archive);

    final budget = _ArchiveDecompressionBudget(maxAllowedDecompressedBytes);

    // 1. Localizar y deserializar manifest.json con conteo real de bytes
    final manifestFile = archive.findFile(manifestFileName);
    if (manifestFile == null) {
      throw const TunnerPackageInvalidFormatException(
        'Estructura inválida: no se encontró el manifiesto maestro "manifest.json".',
      );
    }

    final manifestBytes = _extractFileBytesBounded(manifestFile, budget);
    final manifestContent = utf8.decode(manifestBytes);
    final Map<String, dynamic> manifestMap;
    try {
      manifestMap = jsonDecode(manifestContent) as Map<String, dynamic>;
    } catch (e) {
      throw TunnerPackageInvalidFormatException(
        'El archivo "manifest.json" no es un JSON válido: $e',
      );
    }

    final manifest = TunnerProjectManifestEntity.fromJson(manifestMap);

    // 2. Inventario de entradas y extracción acotada por presupuesto real
    final payloadEntries = <String, ArchiveFile>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      if (file.name == manifestFileName) continue;
      payloadEntries[file.name] = file;
    }

    final extractedFiles = <String, Uint8List>{};

    if (verifyHashes) {
      if (payloadEntries.isNotEmpty && manifest.fileHashes.isEmpty) {
        throw const TunnerPackageCorruptedException(
          filePath: manifestFileName,
          expectedHash: 'SHA-256 no vacio',
          actualHash: 'HASHES_VACIOS',
        );
      }

      // Verificar que no existan archivos inyectados fuera de fileHashes
      for (final entryName in payloadEntries.keys) {
        if (!manifest.fileHashes.containsKey(entryName)) {
          throw TunnerPackageCorruptedException(
            filePath: entryName,
            expectedHash: 'REGISTRADO_EN_MANIFEST',
            actualHash: 'ARCHIVO_NO_FIRMADO',
          );
        }
      }

      for (final entry in manifest.fileHashes.entries) {
        final expectedPath = entry.key;
        final expectedHash = entry.value;

        final file =
            payloadEntries[expectedPath] ?? archive.findFile(expectedPath);
        if (file == null) {
          throw TunnerPackageCorruptedException(
            filePath: expectedPath,
            expectedHash: expectedHash,
            actualHash: 'ARCHIVO_FALTANTE',
          );
        }

        final fileBytes = _extractFileBytesBounded(file, budget);
        extractedFiles[expectedPath] = fileBytes;

        final actualHash = _computeSha256Hex(fileBytes);
        if (actualHash.toLowerCase() != expectedHash.toLowerCase()) {
          throw TunnerPackageCorruptedException(
            filePath: expectedPath,
            expectedHash: expectedHash,
            actualHash: actualHash,
          );
        }
      }
    } else {
      for (final entry in payloadEntries.entries) {
        extractedFiles[entry.key] = _extractFileBytesBounded(
          entry.value,
          budget,
        );
      }
    }

    // 3. Extracción de componentes desde los bytes ya verificados y acotados
    Map<String, dynamic>? routingMatrixJson;
    final routingBytes = extractedFiles[routingMatrixFileName];
    if (routingBytes != null) {
      routingMatrixJson =
          jsonDecode(utf8.decode(routingBytes)) as Map<String, dynamic>?;
    }

    Map<String, dynamic>? scoreJson;
    final scoreBytes = extractedFiles[scoreFileName];
    if (scoreBytes != null) {
      scoreJson = jsonDecode(utf8.decode(scoreBytes)) as Map<String, dynamic>?;
    }

    Map<String, dynamic>? synthPresetJson;
    final synthBytes = extractedFiles[synthPresetFileName];
    if (synthBytes != null) {
      synthPresetJson =
          jsonDecode(utf8.decode(synthBytes)) as Map<String, dynamic>?;
    }

    Map<String, dynamic>? djSessionJson;
    final djBytes = extractedFiles[djSessionFileName];
    if (djBytes != null) {
      djSessionJson = jsonDecode(utf8.decode(djBytes)) as Map<String, dynamic>?;
    }

    // 4. Extracción de archivos de audio
    final audioFiles = <String, Uint8List>{};
    for (final entry in extractedFiles.entries) {
      if (entry.key.startsWith('audio_vault/')) {
        final relativeAudioName = entry.key.startsWith(audioVaultPrefix)
            ? entry.key.substring(audioVaultPrefix.length)
            : entry.key.substring('audio_vault/'.length);
        if (relativeAudioName.isNotEmpty) {
          audioFiles[relativeAudioName] = entry.value;
        }
      }
    }

    return TunnerProjectPackageEntity(
      manifest: manifest,
      routingMatrixJson: routingMatrixJson,
      scoreJson: scoreJson,
      synthPresetJson: synthPresetJson,
      djSessionJson: djSessionJson,
      audioFiles: audioFiles,
    );
  }

  static Future<TunnerProjectPackageEntity> _decodePackageInIsolate(
    Uint8List packageBytes,
    int maxAllowedDecompressedBytes,
    bool verifyHashes,
  ) {
    return runInBackground(() {
      final codec = TunnerPackageCodecService(
        maxAllowedDecompressedBytes: maxAllowedDecompressedBytes,
      );
      return codec.decodePackage(packageBytes, verifyHashes: verifyHashes);
    });
  }

  /// Decodifica y verifica la integridad SHA-256 de un flujo binario `.tunner`
  /// (incluyendo paquetes pesados de hasta 250 MB) en un Isolate secundario.
  ///
  /// [packageBytes] se copia al Isolate (pico transitorio 2x, ver
  /// `DOC-PERF-2026-107`, seccion 4.4); el paquete decodificado regresa sin
  /// copia mediante `Isolate.exit`. En Flutter web se ejecuta en el mismo hilo.
  @override
  Future<TunnerProjectPackageEntity> decodePackageAsync(
    Uint8List packageBytes, {
    bool verifyHashes = true,
  }) {
    return _decodePackageInIsolate(
      packageBytes,
      maxAllowedDecompressedBytes,
      verifyHashes,
    );
  }

  void _validateArchiveEntries(Archive archive) {
    int totalDeclaredBytes = 0;
    for (final file in archive.files) {
      final normalized = file.name.replaceAll('\\', '/');
      final segments = normalized.split('/');
      if (segments.any((s) => s == '..' || s.contains('\x00')) ||
          normalized.startsWith('/') ||
          RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
        throw TunnerPackageCorruptedException(
          filePath: file.name,
          expectedHash: '',
          actualHash: 'ZIP_SLIP_ATTEMPT',
        );
      }
      totalDeclaredBytes += file.size;
      if (totalDeclaredBytes > maxAllowedDecompressedBytes) {
        throw TunnerPackageSizeLimitExceededException(
          maxAllowedBytes: maxAllowedDecompressedBytes,
          observedBytes: totalDeclaredBytes,
          entryName: file.name,
        );
      }
    }
  }

  @override
  TunnerProjectManifestEntity readManifest(Uint8List packageBytes) {
    if (packageBytes.isEmpty) {
      throw const TunnerPackageInvalidFormatException(
        'El paquete .tunner está vacío.',
      );
    }
    validateMagicBytes(packageBytes);

    if (packageBytes[0] == 0x54 &&
        packageBytes[1] == 0x55 &&
        packageBytes[2] == 0x4E &&
        packageBytes[3] == 0x50) {
      try {
        final binaryCodec = TunnerBinaryProjectCodec(
          maxAllowedDecompressedBytes: maxAllowedDecompressedBytes,
        );
        final binaryProject = binaryCodec.decodeProject(packageBytes);
        return TunnerProjectManifestEntity(
          id: binaryProject.projectId,
          title: binaryProject.projectName,
          author: binaryProject.author,
          createdAt: DateTime.fromMicrosecondsSinceEpoch(
            binaryProject.createdAtMicros,
          ),
          modifiedAt: DateTime.fromMicrosecondsSinceEpoch(
            binaryProject.updatedAtMicros,
          ),
          bpm: binaryProject.masterBpm,
        );
      } catch (e) {
        throw TunnerPackageInvalidFormatException(
          'Error al leer manifiesto binario .tunner (TUNP): $e',
        );
      }
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(packageBytes);
    } catch (e) {
      throw TunnerPackageInvalidFormatException(
        'El archivo no corresponde a un contenedor ZIP válido: $e',
      );
    }

    _validateArchiveEntries(archive);

    final manifestFile = archive.findFile(manifestFileName);
    if (manifestFile == null) {
      throw const TunnerPackageInvalidFormatException(
        'Estructura inválida: no se encontró el archivo "manifest.json".',
      );
    }

    final budget = _ArchiveDecompressionBudget(maxAllowedDecompressedBytes);
    final manifestBytes = _extractFileBytesBounded(manifestFile, budget);
    final manifestContent = utf8.decode(manifestBytes);
    final Map<String, dynamic> manifestMap;
    try {
      manifestMap = jsonDecode(manifestContent) as Map<String, dynamic>;
    } catch (e) {
      throw TunnerPackageInvalidFormatException(
        'El archivo "manifest.json" no es un JSON válido: $e',
      );
    }
    return TunnerProjectManifestEntity.fromJson(manifestMap);
  }

  /// Calcula el resumen criptográfico SHA-256 en formato hexadecimal minúscula.
  String _computeSha256Hex(Uint8List bytes) {
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Extrae y descomprime el contenido de un [ArchiveFile] contabilizando
  /// sus bytes reales descomprimidos contra [budget] durante el streaming.
  Uint8List _extractFileBytesBounded(
    ArchiveFile file,
    _ArchiveDecompressionBudget budget,
  ) {
    final boundedOut = _BoundedZipOutputStream(
      budget: budget,
      entryName: file.name,
    );

    try {
      final rawContent = file.rawContent;
      if (rawContent is ZipFile) {
        final rawStream = rawContent.getStream(decompress: false);
        final savePos = rawStream.position;
        try {
          switch (rawContent.compressionMethod) {
            case CompressionType.deflate:
              final ok = ZLibDecoder().decodeStream(
                rawStream,
                boundedOut,
                raw: true,
              );
              if (!ok) {
                throw TunnerPackageInvalidFormatException(
                  'Flujo DEFLATE inválido en entrada "${file.name}".',
                  path: file.name,
                );
              }
            case CompressionType.none:
              boundedOut.writeStream(rawStream);
            case CompressionType.bzip2:
            case CompressionType.zstd:
              file.decompress(boundedOut);
          }
        } finally {
          rawStream.setPosition(savePos);
        }
      } else {
        file.decompress(boundedOut);
      }
      return boundedOut.getBytes();
    } catch (e) {
      if (boundedOut.exceededException != null) {
        throw boundedOut.exceededException!;
      }
      if (e is TunnerPackageException) rethrow;
      if (e is ArchiveException) {
        if (e.message.contains('larger than')) {
          throw TunnerPackageSizeLimitExceededException(
            maxAllowedBytes: budget.maxAllowedBytes,
            observedBytes: budget.totalActualBytes,
            entryName: file.name,
          );
        }
        throw TunnerPackageInvalidFormatException(
          'Error al descomprimir entrada "${file.name}": $e',
          path: file.name,
        );
      }
      throw TunnerPackageInvalidFormatException(
        'Contenido inválido detectado en archivo interno "${file.name}": $e',
        path: file.name,
      );
    }
  }
}
