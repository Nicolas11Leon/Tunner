import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/file_system/data/atomic_file_writer.dart';
import '../domain/i_omr_recognition_options_store.dart';
import '../domain/omr_recognition_options.dart';

/// Offline, atomic settings for the selected local OMR profile.
class JsonOmrRecognitionOptionsStore implements IOmrRecognitionOptionsStore {
  final Future<Directory> Function() _directoryProvider;
  final AtomicFileWriter _writer;
  final String _fileName;

  JsonOmrRecognitionOptionsStore({
    Future<Directory> Function()? directoryProvider,
    AtomicFileWriter writer = const AtomicFileWriter(),
    String fileName = 'tunner_omr_preferences.json',
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _writer = writer,
       _fileName = fileName;

  Future<File> _file() async =>
      File('${(await _directoryProvider()).path}/$_fileName');

  Future<Map<String, dynamic>> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return <String, dynamic>{};
      final value = jsonDecode(await file.readAsString());
      return value is Map<String, dynamic> ? value : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{
        '_diagnostic': 'Archivo OMR corrupto; se usó Equilibrio.',
      };
    } on FileSystemException {
      return <String, dynamic>{};
    }
  }

  @override
  Future<OmrRecognitionOptions> loadActive() async {
    final data = await _read();
    if (data['_diagnostic'] is String) {
      return OmrRecognitionOptions(
        diagnostics: [data['_diagnostic'] as String],
      );
    }
    final rawProfiles = data['profiles'];
    final rawActive = data['activeProfile'];
    final profile = OmrRecognitionProfile.values.firstWhere(
      (value) => value.name == rawActive,
      orElse: () => OmrRecognitionProfile.balanced,
    );
    final profileMap = rawProfiles is Map ? rawProfiles[profile.name] : null;
    if (profileMap is Map) {
      return OmrRecognitionOptions.fromMap(
        profileMap.map((key, value) => MapEntry(key.toString(), value)),
      );
    }
    return OmrRecognitionOptions.forProfile(profile);
  }

  @override
  Future<void> save(OmrRecognitionOptions options) async {
    final safe = options.sanitized();
    final data = await _read();
    final profiles = <String, dynamic>{
      if (data['profiles'] is Map)
        ...(data['profiles'] as Map).map(
          (key, value) => MapEntry(key.toString(), value),
        ),
      safe.profile.name: safe.toMap(),
    };
    final target = await _file();
    await _writer.writeStringAtomically(
      target.path,
      jsonEncode({'activeProfile': safe.profile.name, 'profiles': profiles}),
    );
  }
}
