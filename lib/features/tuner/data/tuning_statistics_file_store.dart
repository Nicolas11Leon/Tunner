import 'dart:convert';
import 'dart:io';

import '../../../core/file_system/data/atomic_file_writer.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/tuning_session_statistics.dart';

/// Historial independiente con escrituras atómicas y serializadas.
class TuningStatisticsFileStore implements ITuningStatisticsStore {
  static const fileName = 'tunner_tuning_statistics.json';
  static const maxBytes = 2 * 1024 * 1024;
  final IPlatformFileGateway files;
  final AtomicFileWriter writer;
  Future<void> _tail = Future.value();

  TuningStatisticsFileStore(
    this.files, {
    this.writer = const AtomicFileWriter(),
  });

  Future<T> _queue<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<File> _file() async {
    final dir = await files.getDocumentsDirectoryPath();
    if (dir.isEmpty) {
      throw StateError('Directorio de documentos no disponible.');
    }
    return File('$dir${Platform.pathSeparator}$fileName');
  }

  Future<List<TuningSessionStatistics>> _read(File file) async {
    if (!await file.exists()) return [];
    if (await file.length() > maxBytes) {
      throw const FormatException('Historial de afinación demasiado grande.');
    }
    final json = jsonDecode(await file.readAsString());
    if (json is! List || json.length > ITuningStatisticsStore.maxSessions) {
      throw const FormatException('Historial de afinación inválido.');
    }
    return json
        .map(
          (e) => TuningSessionStatistics.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  @override
  Future<List<TuningSessionStatistics>> load() =>
      _queue(() async => List.unmodifiable(await _read(await _file())));

  @override
  Future<void> append(TuningSessionStatistics session) => _queue(() async {
    final file = await _file();
    final sessions = await _read(file)
      ..add(session);
    if (sessions.length > ITuningStatisticsStore.maxSessions) {
      sessions.removeRange(
        0,
        sessions.length - ITuningStatisticsStore.maxSessions,
      );
    }
    final content = jsonEncode(sessions.map((e) => e.toJson()).toList());
    if (utf8.encode(content).length > maxBytes) {
      throw const FormatException('Historial de afinación demasiado grande.');
    }
    await writer.writeStringAtomically(file.path, content);
  });
}
