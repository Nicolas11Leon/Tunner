import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/dj_hot_cue_bank.dart';

/// Stores cue banks in the application support directory.
class LocalDjHotCueStore implements IDjHotCueStore {
  final Future<Directory> Function() directoryProvider;
  static Future<void> _writes = Future<void>.value();

  LocalDjHotCueStore({Future<Directory> Function()? directoryProvider})
    : directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  Future<File> _file() async {
    final directory = await directoryProvider();
    return File('${directory.path}/tunner_dj_hot_cues.json');
  }

  Future<Map<String, dynamic>> _read(File file) async {
    if (!await file.exists()) return {};
    final data = jsonDecode(await file.readAsString());
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid hot cue catalog');
    }
    return data;
  }

  @override
  Future<DjHotCueBank?> load(String trackPath) async {
    await _writes;
    final data = await _read(await _file());
    final bank = data[trackPath];
    return bank == null ? null : DjHotCueBank.fromJson(bank);
  }

  @override
  Future<void> save(String trackPath, DjHotCueBank bank) {
    final operation = _writes.then((_) async {
      final file = await _file();
      final data = await _read(file);
      data[trackPath] = bank.toJson();
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(data), flush: true);
      await temporary.rename(file.path);
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }
}
