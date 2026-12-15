import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/dj_beatgrid.dart';
import '../domain/dj_track_analysis_cache.dart';

class LocalDjTrackAnalysisCache implements IDjTrackAnalysisCache {
  final Future<Directory> Function() directoryProvider;
  static Future<void> _writes = Future<void>.value();

  LocalDjTrackAnalysisCache({Future<Directory> Function()? directoryProvider})
    : directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  Future<File> _file() async =>
      File('${(await directoryProvider()).path}/tunner_dj_analysis.json');

  Future<Map<String, dynamic>> _read(File file) async {
    if (!await file.exists()) return {};
    try {
      final data = jsonDecode(await file.readAsString());
      return data is Map<String, dynamic> ? data : {};
    } on FormatException {
      return {};
    }
  }

  Future<({String path, String signature})?> _identity(String path) async {
    final source = File(path).absolute;
    final stat = await source.stat();
    if (stat.type != FileSystemEntityType.file) return null;
    return (
      path: source.path,
      signature: '${stat.size}:${stat.modified.microsecondsSinceEpoch}',
    );
  }

  @override
  Future<DjTrackAnalysisEntry?> load(String path) async {
    await _writes;
    final identity = await _identity(path);
    if (identity == null) return null;
    final record = (await _read(await _file()))[identity.path];
    if (record is! Map || record['signature'] != identity.signature) {
      return null;
    }
    return DjTrackAnalysisEntry.fromJson(record['analysis']);
  }

  Future<void> _change(
    String path,
    DjTrackAnalysisEntry? Function(DjTrackAnalysisEntry?) change,
  ) {
    final operation = _writes.then((_) async {
      final identity = await _identity(path);
      if (identity == null) return;
      final file = await _file();
      final records = await _read(file);
      final record = records[identity.path];
      final previous =
          record is Map && record['signature'] == identity.signature
          ? DjTrackAnalysisEntry.fromJson(record['analysis'])
          : null;
      final next = change(previous);
      if (next == null || !next.isValid) return;
      records[identity.path] = {
        'signature': identity.signature,
        'analysis': next.toJson(),
      };
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(records), flush: true);
      await temporary.rename(file.path);
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<void> save(String path, DjTrackAnalysisEntry entry) =>
      _change(path, (_) => entry);

  @override
  Future<void> updateGrid(
    String path,
    DjBeatGrid grid, {
    DjTrackAnalysisEntry? fallback,
  }) => _change(
    path,
    (entry) => grid.isValid ? (entry ?? fallback)?.withGrid(grid) : entry,
  );
}
