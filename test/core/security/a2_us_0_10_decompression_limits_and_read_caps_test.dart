import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/file_system/data/platform_file_gateway.dart';
import 'package:tunner/core/file_system/data/posix_file_gateway.dart';
import 'package:tunner/core/packaging/domain/tunner_package_exceptions.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/features/project_format/data/local_project_storage_repository.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';
import 'package:tunner/features/universal_importer/data/pdf_score_parser.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';

Uint8List _buildSyntheticFlatePdf(List<Uint8List> compressedStreams) {
  final builder = BytesBuilder(copy: false);
  builder.add(utf8.encode('%PDF-1.4\n'));
  builder.add(
    utf8.encode('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n'),
  );
  builder.add(
    utf8.encode('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n'),
  );

  final contentRefs = <String>[];
  for (int i = 0; i < compressedStreams.length; i++) {
    contentRefs.add('${4 + i} 0 R');
  }
  builder.add(
    utf8.encode(
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 500 400] '
      '/Contents [${contentRefs.join(' ')}] >>\nendobj\n',
    ),
  );

  for (int i = 0; i < compressedStreams.length; i++) {
    final streamBytes = compressedStreams[i];
    final objNum = 4 + i;
    builder.add(
      utf8.encode(
        '$objNum 0 obj\n<< /Length ${streamBytes.length} /Filter /FlateDecode >>\nstream\n',
      ),
    );
    builder.add(streamBytes);
    builder.add(utf8.encode('\nendstream\nendobj\n'));
  }

  builder.add(
    utf8.encode(
      'xref\n0 ${4 + compressedStreams.length}\n'
      'trailer\n<< /Size ${4 + compressedStreams.length} /Root 1 0 R >>\n'
      'startxref\n0\n%%EOF',
    ),
  );
  return builder.toBytes();
}

void _writeUint32LE(Uint8List bytes, int offset, int value) {
  bytes[offset] = value & 0xFF;
  bytes[offset + 1] = (value >> 8) & 0xFF;
  bytes[offset + 2] = (value >> 16) & 0xFF;
  bytes[offset + 3] = (value >> 24) & 0xFF;
}

int _readUint16LE(Uint8List bytes, int offset) {
  return bytes[offset] | (bytes[offset + 1] << 8);
}

/// Parchea el campo uncompressedSize tanto en Local File Header (PK\x03\x04)
/// como en Central Directory Header (PK\x01\x02) para simular una cabecera
/// ZIP falsificada que declara un tamaño pequeño mientras oculta una bomba.
Uint8List _spoofZipEntryUncompressedSize(
  Uint8List zipBytes,
  String targetEntryName,
  int fakeSize,
) {
  final patched = Uint8List.fromList(zipBytes);
  final targetNameBytes = utf8.encode(targetEntryName);

  for (int i = 0; i <= patched.length - 46; i++) {
    // Local File Header: PK\x03\x04
    if (patched[i] == 0x50 &&
        patched[i + 1] == 0x4B &&
        patched[i + 2] == 0x03 &&
        patched[i + 3] == 0x04) {
      final nameLen = _readUint16LE(patched, i + 26);
      if (nameLen == targetNameBytes.length &&
          i + 30 + nameLen <= patched.length) {
        final nameSlice = patched.sublist(i + 30, i + 30 + nameLen);
        if (_bytesEqual(nameSlice, targetNameBytes)) {
          _writeUint32LE(patched, i + 22, fakeSize);
        }
      }
    }

    // Central Directory Header: PK\x01\x02
    if (patched[i] == 0x50 &&
        patched[i + 1] == 0x4B &&
        patched[i + 2] == 0x01 &&
        patched[i + 3] == 0x02) {
      final nameLen = _readUint16LE(patched, i + 28);
      if (nameLen == targetNameBytes.length &&
          i + 46 + nameLen <= patched.length) {
        final nameSlice = patched.sublist(i + 46, i + 46 + nameLen);
        if (_bytesEqual(nameSlice, targetNameBytes)) {
          _writeUint32LE(patched, i + 24, fakeSize);
        }
      }
    }
  }
  return patched;
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<void> _createSparseFile(File file, int sizeBytes) async {
  await file.parent.create(recursive: true);
  final raf = await file.open(mode: FileMode.write);
  try {
    await raf.setPosition(sizeBytes - 1);
    await raf.writeByte(0);
    await raf.flush();
  } finally {
    await raf.close();
  }
}

void main() {
  group(
    'A2-US-0.10 Security Hardening: Decompression Limits, Confinement & Read Caps',
    () {
      group('SEC-02: PdfScoreParser chunked zlib bomb protection', () {
        test(
          'aborts during chunked inflation when single FlateDecode stream exceeds per-stream cap',
          () async {
            // 2 MB de espacios repetidos comprimidos en pocos KB
            final rawPayload = Uint8List.fromList(
              List<int>.filled(2 * 1024 * 1024, 0x20),
            );
            final compressedBomb = Uint8List.fromList(
              ZLibEncoder().encode(rawPayload),
            );
            expect(compressedBomb.length, lessThan(32 * 1024));

            final pdfBytes = _buildSyntheticFlatePdf([compressedBomb]);
            const parser = PdfScoreParser(
              maxStreamDecompressedBytes: 512 * 1024,
              maxTotalDecompressedBytes: 4 * 1024 * 1024,
            );

            await expectLater(
              () => parser.parseScoreData(
                bytes: pdfBytes,
                fileName: 'bomb_single.pdf',
              ),
              throwsA(isA<FormatException>()),
            );
          },
        );

        test(
          'aborts when multiple FlateDecode streams stay under per-stream cap but exceed total document budget',
          () async {
            // Cada stream descomprime a 400 KB (< 512 KB), pero 3 streams = 1.2 MB (> 1 MB total)
            final streamPayload = Uint8List.fromList(
              List<int>.filled(400 * 1024, 0x20),
            );
            final compressed = Uint8List.fromList(
              ZLibEncoder().encode(streamPayload),
            );
            expect(compressed.length, lessThan(16 * 1024));

            final pdfBytes = _buildSyntheticFlatePdf([
              compressed,
              compressed,
              compressed,
            ]);
            const parser = PdfScoreParser(
              maxStreamDecompressedBytes: 512 * 1024,
              maxTotalDecompressedBytes: 1024 * 1024,
            );

            await expectLater(
              () => parser.parseScoreData(
                bytes: pdfBytes,
                fileName: 'bomb_multi.pdf',
              ),
              throwsA(isA<FormatException>()),
            );
          },
        );

        test(
          'default PdfScoreParser aborts on large compressed FlateDecode bomb without materializing full payload',
          () async {
            // 32 MB de ceros comprimidos en ~35 KB
            final hugePayload = Uint8List(32 * 1024 * 1024);
            final compressedBomb = Uint8List.fromList(
              ZLibEncoder().encode(hugePayload),
            );
            expect(compressedBomb.length, lessThan(64 * 1024));

            final pdfBytes = _buildSyntheticFlatePdf([compressedBomb]);
            const parser = PdfScoreParser();

            await expectLater(
              () => parser.parseScoreData(
                bytes: pdfBytes,
                fileName: 'bomb_default.pdf',
              ),
              throwsA(isA<FormatException>()),
            );
          },
        );
      });

      group(
        'SEC-05: TunnerPackageCodecService real decompressed byte budget & typed exceptions',
        () {
          test(
            'counts actual decompressed bytes even when ZIP header declares a fake small size',
            () {
              final now = DateTime.utc(2026, 11, 29);
              final manifest = TunnerProjectManifestEntity(
                id: 'spoof_bomb',
                title: 'Spoofed Header Bomb',
                createdAt: now,
                modifiedAt: now,
              );
              final manifestBytes = utf8.encode(manifest.serializeJson());
              final realBombPayload = Uint8List(
                1536 * 1024,
              ); // 1.5 MB (> 1 MB budget)

              final archive = Archive()
                ..addFile(
                  ArchiveFile(
                    'manifest.json',
                    manifestBytes.length,
                    manifestBytes,
                  ),
                )
                ..addFile(
                  ArchiveFile(
                    'audio_vault/stems/bomb.wav',
                    realBombPayload.length,
                    realBombPayload,
                  ),
                );
              final rawZip = Uint8List.fromList(ZipEncoder().encode(archive));
              // Falsificar la cabecera para que reporte solo 32 bytes
              final spoofedZip = _spoofZipEntryUncompressedSize(
                rawZip,
                'audio_vault/stems/bomb.wav',
                32,
              );

              const codec = TunnerPackageCodecService(
                maxAllowedDecompressedBytes: 1024 * 1024,
              );

              expect(
                () => codec.decodePackage(spoofedZip, verifyHashes: false),
                throwsA(
                  allOf(
                    isA<TunnerPackageSizeLimitExceededException>(),
                    isA<TunnerPackageInvalidFormatException>(),
                    isA<TunnerPackageException>(),
                  ),
                ),
              );
            },
          );

          test(
            'accumulates real decompressed bytes across multiple entries and rejects oversized packages',
            () {
              final now = DateTime.utc(2026, 11, 29);
              final manifest = TunnerProjectManifestEntity(
                id: 'multi_bomb',
                title: 'Multi Entry Bomb',
                createdAt: now,
                modifiedAt: now,
              );
              final manifestBytes = utf8.encode(manifest.serializeJson());
              final chunk = Uint8List(
                450 * 1024,
              ); // 3 * 450 KB = 1.35 MB > 1 MB

              final archive = Archive()
                ..addFile(
                  ArchiveFile(
                    'manifest.json',
                    manifestBytes.length,
                    manifestBytes,
                  ),
                )
                ..addFile(
                  ArchiveFile('audio_vault/stems/a.wav', chunk.length, chunk),
                )
                ..addFile(
                  ArchiveFile('audio_vault/stems/b.wav', chunk.length, chunk),
                )
                ..addFile(
                  ArchiveFile('audio_vault/stems/c.wav', chunk.length, chunk),
                );
              final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

              const codec = TunnerPackageCodecService(
                maxAllowedDecompressedBytes: 1024 * 1024,
              );

              expect(
                () => codec.decodePackage(zipBytes, verifyHashes: false),
                throwsA(isA<TunnerPackageSizeLimitExceededException>()),
              );
            },
          );

          test(
            'readManifest rejects oversized manifest.json even with spoofed header size',
            () {
              final bigPadding = List<String>.filled(40 * 1024, 'x').join();
              final manifestJson = jsonEncode({
                'id': 'big_manifest',
                'title': bigPadding,
                'createdAt': '2026-11-29T00:00:00Z',
                'modifiedAt': '2026-11-29T00:00:00Z',
              });
              final manifestBytes = utf8.encode(manifestJson);
              final archive = Archive()
                ..addFile(
                  ArchiveFile(
                    'manifest.json',
                    manifestBytes.length,
                    manifestBytes,
                  ),
                );
              final rawZip = Uint8List.fromList(ZipEncoder().encode(archive));
              final spoofedZip = _spoofZipEntryUncompressedSize(
                rawZip,
                'manifest.json',
                16,
              );

              const codec = TunnerPackageCodecService(
                maxAllowedDecompressedBytes: 8 * 1024,
              );

              expect(
                () => codec.readManifest(spoofedZip),
                throwsA(isA<TunnerPackageSizeLimitExceededException>()),
              );
            },
          );
        },
      );

      group(
        'SEC-07: Active confinement in GUI & Headless, name sanitization & atomic writes',
        () {
          late Directory tempDir;
          late Directory outsideDir;

          setUp(() async {
            tempDir = await Directory.systemTemp.createTemp('tunner_sec07_ws_');
            outsideDir = await Directory.systemTemp.createTemp(
              'tunner_sec07_out_',
            );
          });

          tearDown(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
            if (await outsideDir.exists()) {
              await outsideDir.delete(recursive: true);
            }
          });

          test(
            'StudioCompositionRoot and TunnerHeadlessFacade inject non-null baseDirectoryPath into LocalProjectStorageRepository',
            () async {
              final guiRoot = StudioCompositionRoot.create(
                workspaceRootOverride: tempDir,
                disablePlatformPlugins: true,
              );
              addTearDown(guiRoot.dispose);

              expect(
                guiRoot.projectStorageRepository.baseDirectoryPath,
                isNotNull,
              );
              expect(
                guiRoot.projectStorageRepository.baseDirectoryPath,
                equals(tempDir.path),
              );

              final rackVm = guiRoot.createModularRackViewModel();
              addTearDown(rackVm.dispose);
              await expectLater(
                () =>
                    rackVm.saveProjectToFile(filePath: '../gui_escape.tunner'),
                throwsA(isA<FileSystemException>()),
              );
              final savedGuiPath = await rackVm.saveProjectToFile(
                filePath: 'gui_ok.tunner',
                projectName: 'GUI OK',
              );
              expect(
                File('${tempDir.path}/$savedGuiPath').existsSync(),
                isTrue,
              );

              final defaultGuiRoot = StudioCompositionRoot.create(
                disablePlatformPlugins: true,
              );
              addTearDown(defaultGuiRoot.dispose);
              expect(
                defaultGuiRoot.projectStorageRepository.baseDirectoryPath,
                isNotNull,
              );
              expect(
                defaultGuiRoot.projectStorageRepository.baseDirectoryPath,
                isNotEmpty,
              );

              final facade = TunnerHeadlessFacade.create(
                workspaceDirectory: tempDir,
              );
              addTearDown(facade.dispose);
              expect(
                facade.projectStorageRepository.baseDirectoryPath,
                isNotNull,
              );
              expect(
                facade.projectStorageRepository.baseDirectoryPath,
                equals(facade.pathGuard.canonicalRootPath),
              );
              await expectLater(
                () => facade.projectStorageRepository.loadProject(
                  '../headless_escape.tunner',
                ),
                throwsA(isA<FileSystemException>()),
              );
            },
          );

          test(
            'blocks path traversal, external symlinks (live & dangling), and invalid characters/separators',
            () async {
              final repo = LocalProjectStorageRepository(
                baseDirectoryPath: tempDir.path,
              );
              const project = TunnerProjectPackage(
                projectId: 'p_sec',
                projectName: 'Proyecto Confinado',
                tools: [],
                createdAtMicros: 1,
                updatedAtMicros: 2,
              );

              // Traversal y rutas externas
              await expectLater(
                () => repo.saveProject('../escape.tunner', project),
                throwsA(isA<FileSystemException>()),
              );
              await expectLater(
                () => repo.loadProject('../escape.tunner'),
                throwsA(isA<FileSystemException>()),
              );
              await expectLater(
                () => repo.saveProject('sub/../../escape.tunner', project),
                throwsA(isA<FileSystemException>()),
              );
              await expectLater(
                () => repo.loadProject('${outsideDir.path}/external.tunner'),
                throwsA(isA<FileSystemException>()),
              );

              // Caracteres invalidos
              for (final invalid in [
                'bad\u0000name.tunner',
                'bad:name.tunner',
                'bad*name.tunner',
                'bad?name.tunner',
                'bad<name>.tunner',
                'bad|name.tunner',
                'bad"name.tunner',
              ]) {
                await expectLater(
                  () => repo.saveProject(invalid, project),
                  throwsA(isA<FileSystemException>()),
                );
              }

              // Saneamiento / rechazo de separadores en nombres de proyecto
              expect(
                () => LocalProjectStorageRepository.validateProjectName(
                  '../evil/name',
                ),
                throwsA(isA<FileSystemException>()),
              );
              expect(
                () => LocalProjectStorageRepository.validateProjectName(
                  r'evil\name',
                ),
                throwsA(isA<FileSystemException>()),
              );
              expect(
                LocalProjectStorageRepository.sanitizeProjectFileName(
                  '../evil/Mi:Proyecto?.tunner',
                ),
                isNot(contains('/')),
              );
              expect(
                LocalProjectStorageRepository.sanitizeProjectFileName(
                  '../evil/Mi:Proyecto?.tunner',
                ),
                isNot(contains('..')),
              );

              // Symlink externo vivo y symlink colgante (dangling)
              final outsideTarget = File('${outsideDir.path}/secret.tunner');
              await outsideTarget.writeAsBytes(
                repo.encodeProjectToBytes(project),
              );
              final liveLink = Link('${tempDir.path}/live_escape.tunner');
              await liveLink.create(outsideTarget.path);

              final danglingLink = Link(
                '${tempDir.path}/dangling_escape.tunner',
              );
              await danglingLink.create(
                '${outsideDir.path}/never_created.tunner',
              );

              await expectLater(
                () => repo.loadProject('live_escape.tunner'),
                throwsA(isA<FileSystemException>()),
              );
              await expectLater(
                () => repo.saveProject('live_escape.tunner', project),
                throwsA(isA<FileSystemException>()),
              );
              await expectLater(
                () => repo.saveProject('dangling_escape.tunner', project),
                throwsA(isA<FileSystemException>()),
              );
              expect(
                File('${outsideDir.path}/never_created.tunner').existsSync(),
                isFalse,
              );
            },
          );

          test(
            'saveProject and saveToolPreset write atomically (.tmp + flush + .bak + rename)',
            () async {
              final repo = LocalProjectStorageRepository(
                baseDirectoryPath: tempDir.path,
              );
              const v1 = TunnerProjectPackage(
                projectId: 'atomic_1',
                projectName: 'Version 1',
                tools: [],
                createdAtMicros: 100,
                updatedAtMicros: 100,
              );
              const v2 = TunnerProjectPackage(
                projectId: 'atomic_1',
                projectName: 'Version 2',
                tools: [],
                createdAtMicros: 100,
                updatedAtMicros: 200,
              );

              await repo.saveProject('session.tunner', v1);
              final mainProjectFile = File('${tempDir.path}/session.tunner');
              expect(await mainProjectFile.exists(), isTrue);
              expect(
                tempDir.listSync().where((e) => e.path.endsWith('.tmp')),
                isEmpty,
              );

              await repo.saveProject('session.tunner', v2);
              final bakProjectFile = File('${tempDir.path}/session.tunner.bak');
              expect(await bakProjectFile.exists(), isTrue);
              expect(
                tempDir.listSync().where((e) => e.path.endsWith('.tmp')),
                isEmpty,
              );
              final loadedProject = await repo.loadProject('session.tunner');
              expect(loadedProject.projectName, equals('Version 2'));
              final bakProject = repo.loadProjectFromBytes(
                await bakProjectFile.readAsBytes(),
              );
              expect(bakProject.projectName, equals('Version 1'));

              const tool1 = TunnerToolPreset(
                moduleTypeCode: 'strobeTuner',
                customTitle: 'Tool v1',
                savedAtMicros: 10,
              );
              const tool2 = TunnerToolPreset(
                moduleTypeCode: 'strobeTuner',
                customTitle: 'Tool v2',
                savedAtMicros: 20,
              );
              await repo.saveToolPreset('preset.tnt', tool1);
              await repo.saveToolPreset('preset.tnt', tool2);

              final bakToolFile = File('${tempDir.path}/preset.tnt.bak');
              expect(await bakToolFile.exists(), isTrue);
              expect(
                tempDir.listSync().where((e) => e.path.endsWith('.tmp')),
                isEmpty,
              );
              final loadedTool = await repo.loadToolPreset('preset.tnt');
              expect(loadedTool.customTitle, equals('Tool v2'));
              final bakTool = repo.loadToolPresetFromBytes(
                await bakToolFile.readAsBytes(),
              );
              expect(bakTool.customTitle, equals('Tool v1'));
            },
          );
        },
      );

      group('SEC-11: stat() pre-read caps by file category/extension', () {
        late Directory tempDir;

        setUp(() async {
          tempDir = await Directory.systemTemp.createTemp('tunner_sec11_caps_');
        });

        tearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        test(
          'LocalProjectStorageRepository rejects oversized .tunner and .tnt via stat() before reading bytes',
          () async {
            final repo = LocalProjectStorageRepository(
              baseDirectoryPath: tempDir.path,
              maxFileReadBytes: 2048,
            );

            final oversizedProject = File('${tempDir.path}/huge.tunner');
            await _createSparseFile(oversizedProject, 4096);
            final oversizedTool = File('${tempDir.path}/huge.tnt');
            await _createSparseFile(oversizedTool, 4096);

            await expectLater(
              () => repo.loadProject('huge.tunner'),
              throwsA(isA<FileSystemException>()),
            );
            await expectLater(
              () => repo.loadToolPreset('huge.tnt'),
              throwsA(isA<FileSystemException>()),
            );
          },
        );

        test(
          'PlatformFileGateway enforces stat() category caps (text<=16MB, doc/project<=64MB, audio<=256MB) and rejects without loading RAM',
          () async {
            const defaultGateway = PlatformFileGateway();
            expect(
              defaultGateway.maxAllowedReadBytesForPath('score.xml'),
              equals(16 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('tune.abc'),
              equals(16 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('manifest.json'),
              equals(16 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('script.dsl'),
              equals(16 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('sheet.pdf'),
              equals(64 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('piano.sf2'),
              equals(64 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('song.tunner'),
              equals(64 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('stem.wav'),
              equals(256 * 1024 * 1024),
            );

            // Archivo sparse de 300 MB (.wav) debe ser rechazado instantaneamente via stat()
            final sparseAudio = File('${tempDir.path}/huge_audio.wav');
            await _createSparseFile(sparseAudio, 300 * 1024 * 1024);
            await expectLater(
              () => defaultGateway.readFileBytes(sparseAudio.path),
              throwsA(isA<FileSystemException>()),
            );

            const configuredGateway = PlatformFileGateway(
              maxTextReadBytes: 1024,
              maxDocumentOrProjectReadBytes: 4096,
              maxAudioReadBytes: 8192,
            );

            final jsonFile = File('${tempDir.path}/config.json')
              ..writeAsBytesSync(Uint8List(2048));
            final pdfFile = File('${tempDir.path}/partitura.pdf')
              ..writeAsBytesSync(Uint8List(2048));
            final bigPdfFile = File('${tempDir.path}/big.pdf')
              ..writeAsBytesSync(Uint8List(5000));
            final wavFile = File('${tempDir.path}/take.wav')
              ..writeAsBytesSync(Uint8List(5000));
            final bigWavFile = File('${tempDir.path}/too_big.wav')
              ..writeAsBytesSync(Uint8List(9000));

            await expectLater(
              () => configuredGateway.readFileBytes(jsonFile.path),
              throwsA(isA<FileSystemException>()),
            );
            await expectLater(
              () => configuredGateway.readFileString(jsonFile.path),
              throwsA(isA<FileSystemException>()),
            );
            expect(
              await configuredGateway.readFileBytes(pdfFile.path),
              hasLength(2048),
            );
            await expectLater(
              () => configuredGateway.readFileBytes(bigPdfFile.path),
              throwsA(isA<FileSystemException>()),
            );
            expect(
              await configuredGateway.readFileBytes(wavFile.path),
              hasLength(5000),
            );
            await expectLater(
              () => configuredGateway.readFileBytes(bigWavFile.path),
              throwsA(isA<FileSystemException>()),
            );
          },
        );

        test(
          'PosixFileGateway enforces stat() category caps and workspace confinement before reading',
          () async {
            final defaultGateway = PosixFileGateway(rootDirectory: tempDir);
            expect(
              defaultGateway.maxAllowedReadBytesForPath('a.dsl'),
              equals(16 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('a.sf2'),
              equals(64 * 1024 * 1024),
            );
            expect(
              defaultGateway.maxAllowedReadBytesForPath('a.wav'),
              equals(256 * 1024 * 1024),
            );

            final sparsePdf = File('${tempDir.path}/huge.pdf');
            await _createSparseFile(sparsePdf, 80 * 1024 * 1024);
            await expectLater(
              () => defaultGateway.readFileBytes('huge.pdf'),
              throwsA(isA<FileSystemException>()),
            );

            final configuredGateway = PosixFileGateway(
              rootDirectory: tempDir,
              maxTextReadBytes: 1024,
              maxDocumentOrProjectReadBytes: 4096,
              maxAudioReadBytes: 8192,
            );

            await File(
              '${tempDir.path}/score.abc',
            ).writeAsString('X:1\n${'A' * 2048}');
            await File(
              '${tempDir.path}/ok.abc',
            ).writeAsString('X:1\nT:Ok\nK:C\nCDEF|');
            await File(
              '${tempDir.path}/bank.sf2',
            ).writeAsBytes(Uint8List(3000));
            await File(
              '${tempDir.path}/big_bank.sf2',
            ).writeAsBytes(Uint8List(5000));
            await File('${tempDir.path}/mix.wav').writeAsBytes(Uint8List(6000));
            await File(
              '${tempDir.path}/huge_mix.wav',
            ).writeAsBytes(Uint8List(9000));

            await expectLater(
              () => configuredGateway.readFileString('score.abc'),
              throwsA(isA<FileSystemException>()),
            );
            expect(
              await configuredGateway.readFileString('ok.abc'),
              contains('T:Ok'),
            );
            expect(
              await configuredGateway.readFileBytes('bank.sf2'),
              hasLength(3000),
            );
            await expectLater(
              () => configuredGateway.readFileBytes('big_bank.sf2'),
              throwsA(isA<FileSystemException>()),
            );
            expect(
              await configuredGateway.readFileBytes('mix.wav'),
              hasLength(6000),
            );
            await expectLater(
              () => configuredGateway.readFileBytes('huge_mix.wav'),
              throwsA(isA<FileSystemException>()),
            );

            // Confinamiento anti-traversal en lectura
            await expectLater(
              () => configuredGateway.readFileBytes('../outside.wav'),
              throwsA(isA<FileSystemException>()),
            );
          },
        );
      });
    },
  );
}
