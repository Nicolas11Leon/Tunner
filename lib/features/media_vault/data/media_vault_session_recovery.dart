import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../domain/timeline_project_entity.dart';
import '../domain/i_media_vault_session_recovery.dart';

/// Serializes session writes and retries failures while the session is open.
class MediaVaultSessionRecovery implements IMediaVaultSessionRecovery {
  static const String path = 'media_vault/session_recovery_v1.json';
  static const int version = 1;
  static const Duration retryDelay = Duration(seconds: 2);

  final StudioFileSystemRepository storage;
  TimelineProjectEntity? _pending;
  Future<void>? _writing;
  Timer? _retry;
  bool _closed = false;

  MediaVaultSessionRecovery(this.storage);

  @override
  Future<TimelineProjectEntity?> load() async {
    try {
      final bytes = await storage.readFile(path);
      final document = jsonDecode(utf8.decode(bytes));
      if (document is! Map<String, dynamic> || document['version'] != version) {
        return null;
      }
      final timeline = document['timeline'];
      if (timeline is! Map<String, dynamic> ||
          timeline['projectId'] is! String ||
          timeline['tracks'] is! List) {
        return null;
      }
      return TimelineProjectEntity.fromJson(timeline);
    } catch (_) {
      return null;
    }
  }

  @override
  void schedule(TimelineProjectEntity timeline) {
    if (_closed) return;
    _pending = timeline;
    if (_writing == null && _retry == null) _start();
  }

  void _start() {
    if (_writing != null || _pending == null) return;
    _writing = _drain().whenComplete(() {
      _writing = null;
      if (_pending != null && _retry == null && !_closed) _start();
    });
  }

  Future<void> _drain() async {
    while (_pending != null) {
      final next = _pending!;
      _pending = null;
      try {
        final bytes = Uint8List.fromList(
          utf8.encode(
            jsonEncode({'version': version, 'timeline': next.toJson()}),
          ),
        );
        await storage.saveFile(relativePath: path, bytes: bytes);
      } catch (_) {
        _pending ??= next;
        if (!_closed) {
          _retry = Timer(retryDelay, () {
            _retry = null;
            _start();
          });
        }
        return;
      }
    }
  }

  /// Flushes the latest pending snapshot after any active write.
  Future<void> flush() async {
    _retry?.cancel();
    _retry = null;
    final active = _writing;
    if (active != null) await active;
    if (_pending != null) {
      _retry?.cancel();
      _retry = null;
      _start();
      await _writing;
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    await flush();
  }
}
