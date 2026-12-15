import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/media_vault/data/media_vault_session_recovery.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

class _Storage extends NoOpStudioFileSystemRepository {
  final files = <String, Uint8List>{};
  final writes = <double>[];
  Completer<void>? blockWrite;
  Completer<Uint8List>? blockRead;
  bool fail = false;

  @override
  Future<Uint8List> readFile(String path) async {
    if (path == MediaVaultSessionRecovery.path && blockRead != null) {
      return blockRead!.future;
    }
    return files[path] ?? Uint8List(0);
  }

  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    if (fail) throw StateError('disk unavailable');
    final doc = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (relativePath == MediaVaultSessionRecovery.path) {
      final timeline = doc['timeline'] as Map<String, dynamic>;
      writes.add((timeline['masterBpm'] as num).toDouble());
    }
    final gate = blockWrite;
    if (gate != null) {
      blockWrite = null;
      await gate.future;
    }
    files[relativePath] = bytes;
  }
}

TimelineProjectEntity _project(double bpm) =>
    TimelineProjectEntity.defaultWorkspace().copyWith(masterBpm: bpm);

Uint8List _document(double bpm) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'version': MediaVaultSessionRecovery.version,
      'timeline': _project(bpm).toJson(),
    }),
  ),
);

void main() {
  test('serializes writes and retains the latest pending edit', () async {
    final storage = _Storage()..blockWrite = Completer<void>();
    final gate = storage.blockWrite!;
    final recovery = MediaVaultSessionRecovery(storage);
    recovery.schedule(_project(110));
    recovery.schedule(_project(120));
    recovery.schedule(_project(130));
    expect(storage.writes, [110]);
    gate.complete();
    await recovery.flush();
    expect(storage.writes, [110, 130]);
    expect((await recovery.load())!.masterBpm, 130);
    await recovery.close();
  });

  test('recovers after failed writes and ignores invalid documents', () async {
    final storage = _Storage()..fail = true;
    final recovery = MediaVaultSessionRecovery(storage);
    recovery.schedule(_project(125));
    await recovery.flush();
    storage.fail = false;
    await recovery.flush();
    expect((await recovery.load())!.masterBpm, 125);
    storage.files[MediaVaultSessionRecovery.path] = Uint8List.fromList([0xff]);
    expect(await recovery.load(), isNull);
    await recovery.close();
  });

  test('late recovery cannot overwrite a new edit', () async {
    final storage = _Storage()..blockRead = Completer<Uint8List>();
    final vm = MediaVaultViewModel(
      fileSystemRepository: storage,
      sessionRecovery: MediaVaultSessionRecovery(storage),
      runInIsolate: false,
    );
    vm.setMasterBpm(140);
    storage.blockRead!.complete(_document(100));
    await Future<void>.delayed(Duration.zero);
    expect(vm.timeline.masterBpm, 140);
    vm.dispose();
  });
}
