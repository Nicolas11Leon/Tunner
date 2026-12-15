import 'dart:convert';
import 'dart:typed_data';

import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/student_profile.dart';
import '../domain/i_student_profile_store.dart';

class StudentProfileStore implements IStudentProfileStore {
  static const fileName = 'tunner_student_profiles.json';
  static const maxBytes = 16 * 1024 * 1024;
  final IPlatformFileGateway files;
  const StudentProfileStore(this.files);

  @override
  Future<StudentLibrary?> load() async {
    final reader = files;
    if (reader is! IStudioFileBytesReader) return null;
    final dir = await files.getDocumentsDirectoryPath();
    if (dir.isEmpty) return null;
    final bytes = await (reader as IStudioFileBytesReader).readFileBytes(
      '$dir/$fileName',
    );
    if (bytes == null) return null;
    if (bytes.length > maxBytes) {
      throw const FormatException('Biblioteca demasiado grande.');
    }
    return StudentLibrary.fromJson(
      Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map),
    );
  }

  @override
  Future<void> save(StudentLibrary library) async {
    if (files is! IStudioFileBytesReader) return;
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(library.toJson())));
    if (bytes.length > maxBytes) {
      throw const FormatException('Biblioteca demasiado grande.');
    }
    if ((await files.saveExportedBytes(fileName, bytes)).isEmpty) {
      throw StateError('No se pudo guardar la biblioteca.');
    }
  }
}
