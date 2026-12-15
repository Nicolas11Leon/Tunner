import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/application/desktop_file_drop_importer.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/file_system/data/platform_file_gateway.dart';

void main() {
  test('classifies audio and scores and preserves bytes for opening', () async {
    final importer = DesktopFileDropImporter(
      (_) async => Uint8List.fromList([1, 2]),
    );
    for (final entry in {
      '/music/song.WAV': StudioFileType.audioWav,
      '/music/song.MP3': StudioFileType.audioWav,
      '/music/song.FLAC': StudioFileType.audioWav,
      '/music/score.musicxml': StudioFileType.score,
      '/music/score.mid': StudioFileType.score,
    }.entries) {
      final file = await importer.importPath(entry.key);
      expect(file.fileType, entry.value);
      expect(file.payload, orderedEquals([1, 2]));
    }
  });

  test('rejects invalid paths and unknown types before reading', () async {
    final importer = DesktopFileDropImporter(
      (_) async => throw StateError('unexpected read'),
    );
    await expectLater(
      importer.importPath('/music/../song.wav'),
      throwsFormatException,
    );
    await expectLater(
      importer.importPath('/music/song.exe'),
      throwsFormatException,
    );
  });

  test('reports unreadable files', () async {
    final importer = DesktopFileDropImporter((_) async => null);
    await expectLater(
      importer.importPath('/music/song.wav'),
      throwsFormatException,
    );
  });
  test('applies the gateway size limit before reading audio', () async {
    final directory = await Directory.systemTemp.createTemp('drop_test_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/track.wav');
    await file.writeAsBytes([1, 2, 3, 4]);
    final gateway = PlatformFileGateway(maxAudioReadBytes: 3);
    final importer = DesktopFileDropImporter(gateway.readFileBytes);
    await expectLater(
      importer.importPath(file.path),
      throwsA(isA<FileSystemException>()),
    );
  });
}
