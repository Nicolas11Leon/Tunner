import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/domain/i_external_os_file_drop_port.dart';
import 'package:tunner/core/drag_drop/infrastructure/desktop_external_os_file_drop_adapter.dart';
import 'package:tunner/core/drag_drop/infrastructure/noop_external_os_file_drop_adapter.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';

void main() {
  group('ExternalOsDroppedFile', () {
    test('classifies audio, score, project, preset, and unknown files', () {
      final cases = <String, (StudioFileType, String)>{
        '/music/stem_01.wav': (StudioFileType.audioWav, '.wav'),
        '/music/master.mp3': (StudioFileType.audioWav, '.mp3'),
        '/music/lossless.flac': (StudioFileType.audioWav, '.flac'),
        '/music/synth.ogg': (StudioFileType.audioWav, '.ogg'),
        '/music/vocal.m4a': (StudioFileType.audioWav, '.m4a'),
        '/scores/sonata.musicxml': (StudioFileType.score, '.musicxml'),
        '/scores/prelude.mid': (StudioFileType.score, '.mid'),
        '/scores/chart.pdf': (StudioFileType.score, '.pdf'),
        '/sessions/live.tunner': (StudioFileType.project, '.tunner'),
        '/presets/eq.tnt': (StudioFileType.rackTool, '.tnt'),
        '/presets/a442.tpreset': (StudioFileType.tuningPreset, '.tpreset'),
        '/dj/club.djblueprint': (StudioFileType.djBlueprint, '.djblueprint'),
        '/misc/readme.txt': (StudioFileType.genericFile, '.txt'),
      };

      for (final entry in cases.entries) {
        final file = ExternalOsDroppedFile.fromPath(entry.key, sizeBytes: 2048);
        final (expectedType, expectedExt) = entry.value;
        expect(file.fileType, expectedType, reason: 'Path: ${entry.key}');
        expect(file.extension, expectedExt, reason: 'Path: ${entry.key}');
        expect(file.sizeBytes, 2048);
      }
    });

    test('extracts base file name across POSIX and Windows separators', () {
      final windowsFile = ExternalOsDroppedFile.fromPath(
        r'C:\Users\Studio\Tracks\BassLine.FLAC',
        sizeBytes: 4096,
      );
      expect(windowsFile.fileName, 'BassLine.FLAC');
      expect(windowsFile.extension, '.flac');
      expect(windowsFile.fileType, StudioFileType.audioWav);
    });

    test('supports value equality and hashCode', () {
      final a = ExternalOsDroppedFile.fromPath('/a/b.wav', sizeBytes: 128);
      final b = ExternalOsDroppedFile.fromPath('/a/b.wav', sizeBytes: 128);
      final c = ExternalOsDroppedFile.fromPath('/a/b.wav', sizeBytes: 256);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('b.wav'));
    });
  });

  group('ExternalOsDropEvent', () {
    test('stores an unmodifiable file list and supports value equality', () {
      final ts = DateTime.utc(2026, 12, 7, 12, 0, 0);
      final file = ExternalOsDroppedFile.fromPath('/studio/demo.wav');
      final eventA = ExternalOsDropEvent(
        files: <ExternalOsDroppedFile>[file],
        globalX: 120.5,
        globalY: 340.25,
        timestamp: ts,
      );
      final eventB = ExternalOsDropEvent(
        files: <ExternalOsDroppedFile>[file],
        globalX: 120.5,
        globalY: 340.25,
        timestamp: ts,
      );

      expect(eventA, equals(eventB));
      expect(eventA.hashCode, equals(eventB.hashCode));
      expect(eventA.isNotEmpty, isTrue);
      expect(eventA.isEmpty, isFalse);
      expect(() => eventA.files.add(file), throwsUnsupportedError);
    });
  });

  group('ExternalOsDropSecurityValidator', () {
    const validator = ExternalOsDropSecurityValidator();

    test('default max file size is 512 MiB', () {
      expect(
        ExternalOsDropSecurityValidator.defaultMaxFileSizeBytes,
        512 * 1024 * 1024,
      );
      expect(validator.maxFileSizeBytes, 512 * 1024 * 1024);
    });

    test('rejects empty and whitespace-only paths', () {
      for (final bad in <String>['', '   ', '\t\n']) {
        final res = validator.validatePath(bad);
        expect(res.isValid, isFalse);
        expect(res.reason, ExternalOsDropRejectionReason.emptyPath);
      }
    });

    test('rejects paths containing null bytes', () {
      final res = validator.validatePath('/studio/track\u0000.wav');
      expect(res.isValid, isFalse);
      expect(res.reason, ExternalOsDropRejectionReason.nullByte);
    });

    test('rejects path traversal segments in POSIX and Windows paths', () {
      const traversalPaths = <String>[
        '../secret.wav',
        '/home/user/../etc/passwd',
        r'C:\Users\studio\..\..\Windows\system.ini',
        '/studio/folder/..',
        '..',
      ];
      for (final path in traversalPaths) {
        final res = validator.validatePath(path);
        expect(res.isValid, isFalse, reason: 'Should reject: $path');
        expect(res.reason, ExternalOsDropRejectionReason.pathTraversal);
      }
    });

    test('allows valid paths including double dots inside a file name', () {
      expect(validator.isPathSafe('/studio/song..v2.wav'), isTrue);
      expect(validator.isPathSafe(r'D:\Audio\take_01.flac'), isTrue);
    });

    test('enforces file size boundaries and rejects negative sizes', () {
      const customValidator = ExternalOsDropSecurityValidator(
        maxFileSizeBytes: 1024,
      );

      expect(customValidator.isSizeAllowed(0), isTrue);
      expect(customValidator.isSizeAllowed(1024), isTrue);

      final negative = customValidator.validateFileSize(-1);
      expect(negative.isValid, isFalse);
      expect(negative.reason, ExternalOsDropRejectionReason.invalidSize);

      final oversized = customValidator.validateFileSize(1025);
      expect(oversized.isValid, isFalse);
      expect(oversized.reason, ExternalOsDropRejectionReason.exceedsMaxSize);
    });
  });

  group('NoOpExternalOsFileDropAdapter', () {
    test(
      'reports unsupported and never throws across lifecycle calls',
      () async {
        const port = NoOpExternalOsFileDropAdapter();
        expect(port.isSupported, isFalse);

        await port.initialize();
        expect(await port.dropStream.isEmpty, isTrue);
        expect(await port.hoverStream.isEmpty, isTrue);
        await port.dispose();
        await port.dispose();
      },
    );
  });

  group('DesktopExternalOsFileDropAdapter', () {
    test('initializes and disposes idempotently', () async {
      final adapter = DesktopExternalOsFileDropAdapter(
        isSupportedOverride: true,
      );

      expect(adapter.isSupported, isTrue);
      expect(adapter.isInitialized, isFalse);

      await adapter.initialize();
      await adapter.initialize();
      expect(adapter.isInitialized, isTrue);
      expect(adapter.isDisposed, isFalse);

      await adapter.dispose();
      await adapter.dispose();
      expect(adapter.isDisposed, isTrue);
      expect(adapter.isInitialized, isFalse);
    });

    test(
      'broadcasts deduplicated hover state and resets hover on drop',
      () async {
        final adapter = DesktopExternalOsFileDropAdapter(
          fileSizeResolver: (_) => 100,
        );
        addTearDown(adapter.dispose);

        final hoverEvents = <bool>[];
        final sub = adapter.hoverStream.listen(hoverEvents.add);
        addTearDown(sub.cancel);

        adapter.setHovering(true);
        adapter.setHovering(true); // deduplicated
        adapter.emitIncomingPaths(<String>['/studio/beat.wav'], x: 10, y: 20);
        adapter.setHovering(false); // already reset by drop

        await Future<void>.delayed(Duration.zero);
        expect(hoverEvents, equals(<bool>[true, false]));
        expect(adapter.isHovering, isFalse);
      },
    );

    test(
      'filters unsafe and oversized paths while emitting classified valid files',
      () async {
        final fixedTime = DateTime.utc(2026, 12, 7, 15, 30, 0);
        final sizes = <String, int>{
          '/studio/kick.wav': 1024,
          '/studio/score.musicxml': 2048,
          '/studio/huge.flac': 10000,
        };
        final adapter = DesktopExternalOsFileDropAdapter(
          validator: const ExternalOsDropSecurityValidator(
            maxFileSizeBytes: 4096,
          ),
          fileSizeResolver: (path) => sizes[path] ?? 0,
          clock: () => fixedTime,
        );
        addTearDown(adapter.dispose);

        final received = <ExternalOsDropEvent>[];
        final sub = adapter.dropStream.listen(received.add);
        addTearDown(sub.cancel);

        final emitted = adapter.emitIncomingPaths(
          <String>[
            '',
            '   ',
            '/studio/../etc/passwd',
            '/studio/bad\u0000.mp3',
            '/studio/huge.flac',
            '/studio/kick.wav',
            '/studio/score.musicxml',
          ],
          x: 412.5,
          y: 288.0,
        );

        await Future<void>.delayed(Duration.zero);

        expect(emitted, isNotNull);
        expect(received, hasLength(1));
        final event = received.single;
        expect(event, equals(emitted));
        expect(event.globalX, 412.5);
        expect(event.globalY, 288.0);
        expect(event.timestamp, fixedTime);
        expect(event.files, hasLength(2));

        expect(event.files[0].fileName, 'kick.wav');
        expect(event.files[0].fileType, StudioFileType.audioWav);
        expect(event.files[0].sizeBytes, 1024);

        expect(event.files[1].fileName, 'score.musicxml');
        expect(event.files[1].fileType, StudioFileType.score);
        expect(event.files[1].sizeBytes, 2048);
      },
    );

    test(
      'does not emit when all paths are rejected, empty, or after dispose',
      () async {
        final adapter = DesktopExternalOsFileDropAdapter(
          fileSizeResolver: (_) => 100,
        );

        final received = <ExternalOsDropEvent>[];
        final sub = adapter.dropStream.listen(received.add);
        addTearDown(sub.cancel);

        expect(adapter.emitIncomingPaths(const <String>[]), isNull);
        expect(
          adapter.emitIncomingPaths(const <String>['../evil.wav', '']),
          isNull,
        );

        await adapter.dispose();
        expect(
          adapter.emitIncomingPaths(const <String>['/studio/valid.wav']),
          isNull,
        );

        await Future<void>.delayed(Duration.zero);
        expect(received, isEmpty);
      },
    );

    test(
      'resolves actual file size from disk with default fileSizeResolver',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_os_drop_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final sampleFile = File('${tempDir.path}/melody.mid');
        sampleFile.writeAsBytesSync(List<int>.filled(512, 0x42));

        final adapter = DesktopExternalOsFileDropAdapter();
        addTearDown(adapter.dispose);

        final event = adapter.emitIncomingPaths(
          <String>[sampleFile.path],
          x: 50,
          y: 75,
        );

        expect(event, isNotNull);
        expect(event!.files, hasLength(1));
        expect(event.files.single.fileType, StudioFileType.score);
        expect(event.files.single.extension, '.mid');
        expect(event.files.single.sizeBytes, 512);
      },
    );
  });
}
