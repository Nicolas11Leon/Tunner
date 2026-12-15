import 'dart:typed_data';

import '../../file_system/domain/studio_file_system_node.dart';
import '../../file_system/domain/studio_file_type.dart';
import '../domain/i_external_os_file_drop_port.dart';

/// Converts a host file into the same entity used by the studio open actions.
class DesktopFileDropImporter {
  const DesktopFileDropImporter(this.readBytes);

  final Future<Uint8List?> Function(String path) readBytes;

  Future<StudioFileEntity> importPath(String path) async {
    final valid = const ExternalOsDropSecurityValidator().validatePath(path);
    if (!valid.isValid) throw const FormatException('Ruta de archivo inválida');
    final file = ExternalOsDroppedFile.fromPath(path);
    if (file.fileType == StudioFileType.genericFile) {
      throw FormatException('Tipo de archivo no admitido: ${file.fileName}');
    }
    final bytes = await readBytes(file.path);
    if (bytes == null || bytes.isEmpty) {
      throw FormatException('No se pudo leer: ${file.fileName}');
    }
    return StudioFileEntity(
      id: file.path,
      name: file.fileName,
      relativePath: file.path,
      modifiedAtMicros: 0,
      extension: file.extension,
      fileType: file.fileType,
      sizeBytes: bytes.length,
      payload: bytes,
    );
  }
}
