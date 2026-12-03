import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/project_format/data/tunner_project_file_migrator.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/persistence/data/atomic_json_file_persistence_service.dart';
import 'package:tunner/core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/core/packaging/domain/tunner_package_exceptions.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';

void main() {
  group('A2-US-8.5 Versioned Project & Platform Dirs Tests', () {
    test(
      '1. Explicit schemaVersion migration (v1 -> v2) preserves compatibility',
      () {
        final v1Package = TunnerProjectPackage(
          projectId: 'proj_v1',
          projectName: 'V1 Project',
          schemaVersion: 1,
          tools: [],
          createdAtMicros: 0,
          updatedAtMicros: 0,
        );

        expect(v1Package.schemaVersion, equals(1));

        final migrator = TunnerProjectFileMigrator();
        final migrated = migrator.migratePackage(v1Package);

        expect(
          migrated.schemaVersion,
          equals(TunnerProjectPackage.currentSchemaVersion),
        );
        expect(migrated.projectId, equals('proj_v1'));
      },
    );

    test(
      '2. AtomicJsonFilePersistenceService throws explicit error when directory provider is missing in production (no silent fallback to systemTemp)',
      () {
        expect(
          () => AtomicJsonFilePersistenceService(),
          throwsA(anyOf(isA<StateError>(), isA<ArgumentError>())),
        );
      },
    );

    test(
      '3. FfmpegAudioTranscoderService executes with explicit timeout and validates non-existent / invalid executable without hanging',
      () async {
        final transcoder = FfmpegAudioTranscoderService(
          ffmpegExecutable: '/non/existent/ffmpeg/binary',
        );

        final dummyBytes = Uint8List.fromList([1, 2, 3, 4]);
        final result = await transcoder.transcodeToWav16BitPcm(
          dummyBytes,
          fileExtension: 'mp3',
        );

        expect(result, isNull);
      },
    );

    test(
      '4. TunnerPackageCodecService verifies SHA-256 integrity and throws TunnerPackageCorruptedException on mismatch',
      () {
        final archive = Archive();
        final manifest = TunnerProjectManifestEntity(
          id: 'proj_integrity',
          title: 'Integrity Test',
          createdAt: DateTime.now(),
          modifiedAt: DateTime.now(),
          fileHashes: {'notation/score.json': 'deadbeef' * 8},
        );
        final manifestBytes = utf8.encode(manifest.serializeJson(pretty: true));
        archive.addFile(
          ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
        );

        final scoreBytes = utf8.encode('{"tempo":120}');
        archive.addFile(
          ArchiveFile('notation/score.json', scoreBytes.length, scoreBytes),
        );

        final zipEncoder = ZipEncoder();
        final tamperedBytes = Uint8List.fromList(zipEncoder.encode(archive));

        final codec = const TunnerPackageCodecService();
        expect(
          () => codec.decodePackage(tamperedBytes, verifyHashes: true),
          throwsA(isA<TunnerPackageCorruptedException>()),
        );
      },
    );
  });
}
