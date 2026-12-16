import 'dart:convert';
import 'dart:typed_data';

import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/practice_motivation.dart';
import '../domain/i_practice_motivation_store.dart';

/// Serializa las escrituras para conservar sesiones y cambios de meta concurrentes.
class PracticeMotivationStore implements IPracticeMotivationStore {
  static const _name = 'tunner_practice_motivation.json';
  final IPlatformFileGateway files;
  @override
  PracticeMotivationLedger ledger = PracticeMotivationLedger();
  @override
  String? error;
  bool _loaded = false;
  Future<void> _tail = Future<void>.value();

  PracticeMotivationStore(this.files);

  Future<void> _queue(Future<void> Function() operation) {
    final next = _tail.then((_) async {
      try {
        await operation();
        error = null;
      } catch (e) {
        error = e.toString();
        rethrow;
      }
    });
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> _load(Iterable<DateTime> seeds) async {
    if (_loaded) return;
    final reader = files;
    Uint8List? bytes;
    if (reader is IStudioFileBytesReader) {
      final dir = await files.getDocumentsDirectoryPath();
      if (dir.isNotEmpty) {
        bytes = await (reader as IStudioFileBytesReader).readFileBytes(
          '$dir/$_name',
        );
      }
    }
    if (bytes != null && bytes.isNotEmpty) {
      if (bytes.length > 8 * 1024 * 1024) {
        throw const FormatException('Registro de progreso demasiado grande.');
      }
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Registro de progreso inválido.');
      }
      ledger = PracticeMotivationLedger.fromJson(json);
    } else {
      for (final date in seeds) {
        ledger = ledger.withSession(date);
      }
    }
    _loaded = true;
  }

  Future<void> _save() async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(ledger.toJson())));
    final path = await files.saveExportedBytes(_name, bytes);
    if (path.isEmpty) throw StateError('No se pudo guardar el progreso.');
  }

  @override
  Future<void> load(Iterable<DateTime> seeds) => _queue(() async {
    final needsSeedSave = !_loaded && seeds.isNotEmpty;
    await _load(seeds);
    if (needsSeedSave && ledger.totalSessions > 0) await _save();
  });

  @override
  Future<void> record(DateTime date, Iterable<DateTime> seeds) =>
      _queue(() async {
        await _load(seeds);
        ledger = ledger.withSession(date);
        await _save();
      });

  @override
  Future<void> replace(PracticeMotivationLedger value) => _queue(() async {
    _loaded = true;
    ledger = value;
    await _save();
  });

  @override
  Future<void> setGoal(int goal, Iterable<DateTime> seeds) => _queue(() async {
    await _load(seeds);
    ledger = ledger.withGoal(goal);
    await _save();
  });
}
