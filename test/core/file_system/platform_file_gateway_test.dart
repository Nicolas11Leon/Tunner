import 'dart:io';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/data/platform_file_gateway.dart';

class _FakeFilePickerPlatform extends FilePickerPlatform {
  List<PlatformFile> result = [];
  FileType? lastType;
  List<String>? lastAllowedExtensions;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    lastType = type;
    lastAllowedExtensions = allowedExtensions;
    return result;
  }
}

final class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({
    required this.name,
    required this.bytes,
    this.path,
    this.omitSynchronousLength = false,
    this.reportedLength,
  });

  @override
  final String name;
  final Uint8List bytes;
  final bool omitSynchronousLength;
  final int? reportedLength;
  @override
  final String? path;

  @override
  Uri get uri => path == null ? Uri.parse('memory://$name') : Uri.file(path!);

  @override
  XFile get xFile => XFile.fromData(bytes, name: name, path: path);

  @override
  int? lengthSync() => omitSynchronousLength ? null : bytes.length;

  @override
  Future<int?> length() async => reportedLength ?? bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory sandbox;
  late FilePickerPlatform previousPicker;
  late _FakeFilePickerPlatform fakePicker;

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('platform_file_gateway_');
    previousPicker = FilePickerPlatform.instance;
    fakePicker = _FakeFilePickerPlatform();
    FilePickerPlatform.instance = fakePicker;
  });

  tearDown(() async {
    FilePickerPlatform.instance = previousPicker;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (await sandbox.exists()) await sandbox.delete(recursive: true);
  });

  test('classifies read limits using normalized case and separators', () {
    const gateway = PlatformFileGateway(
      maxTextReadBytes: 11,
      maxDocumentOrProjectReadBytes: 22,
      maxAudioReadBytes: 33,
    );

    expect(gateway.maxAllowedReadBytesForPath(r'C:\Scores\piece.MUSICXML'), 11);
    expect(gateway.maxAllowedReadBytesForPath('/scores/parts.mid'), 11);
    expect(gateway.maxAllowedReadBytesForPath('/audio/take.FLAC'), 33);
    expect(gateway.maxAllowedReadBytesForPath('/project/session.tunner'), 22);
    expect(gateway.maxAllowedReadBytesForPath('/archive/no_extension'), 22);
  });

  test('normalizes picker filters and reads the selected path', () async {
    final pickedPath = '${sandbox.path}/score.musicxml';
    await File(pickedPath).writeAsBytes([60, 62, 64]);
    fakePicker.result = [
      _FakePlatformFile(
        name: 'score.musicxml',
        path: pickedPath,
        bytes: Uint8List.fromList([60, 62, 64]),
      ),
    ];
    const gateway = PlatformFileGateway();

    final picked = await gateway.pickFile(
      allowedExtensions: [' MusicXML ', 'musicxml', ''],
    );
    expect(fakePicker.lastType, FileType.custom);
    expect(fakePicker.lastAllowedExtensions!.toSet(), {'musicxml', 'MUSICXML'});
    expect(picked!.name, 'score.musicxml');
    expect(picked.bytes, [60, 62, 64]);

    await gateway.pickFile(allowedExtensions: ['musicxml', 'mid']);
    expect(fakePicker.lastType, FileType.any);
    expect(fakePicker.lastAllowedExtensions, isNull);
  });

  test(
    'uses in-memory picker bytes and enforces the selected file size cap',
    () async {
      const gateway = PlatformFileGateway(maxTextReadBytes: 4);
      fakePicker.result = [
        _FakePlatformFile(
          name: 'virtual.txt',
          bytes: Uint8List.fromList([1, 2, 3]),
          omitSynchronousLength: true,
        ),
      ];
      final virtualFile = await gateway.pickFile(allowedExtensions: ['txt']);
      expect(virtualFile!.path, isNull);
      expect(virtualFile.bytes, [1, 2, 3]);

      fakePicker.result = [
        _FakePlatformFile(
          name: 'oversize-memory.txt',
          bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
          omitSynchronousLength: true,
          reportedLength: 2,
        ),
      ];
      await expectLater(
        gateway.pickFile(allowedExtensions: ['txt']),
        throwsA(isA<FileSystemException>()),
      );

      final tooLargePath = '${sandbox.path}/oversize.txt';
      await File(tooLargePath).writeAsBytes([1, 2, 3, 4, 5]);
      fakePicker.result = [
        _FakePlatformFile(
          name: 'oversize.txt',
          path: tooLargePath,
          bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
        ),
      ];
      await expectLater(
        gateway.pickFile(allowedExtensions: ['txt']),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test('streaming picker returns a path without reading file bytes', () async {
    final pickedPath = '${sandbox.path}/audio.wav';
    fakePicker.result = [
      _FakePlatformFile(
        name: 'audio.wav',
        path: pickedPath,
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
    ];
    const gateway = PlatformFileGateway();

    final picked = await gateway.pickFileForStreaming(
      allowedExtensions: [' WAV ', 'wav'],
    );
    expect(fakePicker.lastType, FileType.any);
    expect(fakePicker.lastAllowedExtensions, isNull);
    expect(picked!.path, pickedPath);
    expect(picked.bytes, isNull);
  });

  test(
    'reads bytes and text, returns null for missing paths and rejects unsafe reads',
    () async {
      const gateway = PlatformFileGateway(
        maxTextReadBytes: 4,
        maxDocumentOrProjectReadBytes: 8,
        maxAudioReadBytes: 16,
      );
      final textFile = File('${sandbox.path}/score.txt');
      await textFile.writeAsString('1234');
      final bytes = await gateway.readFileBytes(textFile.path);
      expect(bytes, Uint8List.fromList('1234'.codeUnits));
      expect(await gateway.readFileString(textFile.path), '1234');
      expect(
        await gateway.readFileBytes('${sandbox.path}/missing.txt'),
        isNull,
      );

      await textFile.writeAsString('12345');
      await expectLater(
        gateway.readFileBytes(textFile.path),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        gateway.readFileString(textFile.path),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        gateway.readFileBytes(sandbox.path),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test(
    'lists visible directory entries, filters files and sorts folders first',
    () async {
      final folderZ = Directory('${sandbox.path}/Zulu');
      final folderA = Directory('${sandbox.path}/Alpha');
      await folderZ.create();
      await folderA.create();
      await Directory('${sandbox.path}/.hidden-folder').create();
      await File('${sandbox.path}/notes.TXT').writeAsString('notes');
      await File('${sandbox.path}/score.musicxml').writeAsString('<score/>');
      await File('${sandbox.path}/audio.wav').writeAsBytes([1, 2]);
      await File('${sandbox.path}/.hidden.txt').writeAsString('hidden');
      const gateway = PlatformFileGateway();

      final entries = await gateway.listDirectoryEntries(
        sandbox.path,
        allowedExtensions: {'.txt', 'MUSICXML'},
      );
      expect(entries.map((entry) => entry.name).toList(), [
        'Alpha',
        'Zulu',
        'notes.TXT',
        'score.musicxml',
      ]);
      expect(entries.take(2).every((entry) => entry.isDirectory), isTrue);
      expect(entries[2].extensionName, 'txt');
      expect(entries[2].sizeBytes, 5);
      expect(
        await gateway.listDirectoryEntries('${sandbox.path}/missing'),
        isEmpty,
      );
    },
  );

  test('opens a file stream without buffering its contents', () async {
    final file = File('${sandbox.path}/stream.bin');
    await file.writeAsBytes([0, 1, 2, 255]);
    const gateway = PlatformFileGateway();

    expect(
      await gateway.openFileRead(file.path).expand((chunk) => chunk).toList(),
      [0, 1, 2, 255],
    );
  });

  test(
    'uses path provider for document exports and sanitizes file names',
    () async {
      final documents = Directory('${sandbox.path}/documents');
      await documents.create();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => documents.path,
          );
      const gateway = PlatformFileGateway();

      final saved = await gateway.saveExportedBytes(
        'take one?.mid',
        Uint8List.fromList([1, 2, 3]),
      );
      expect(saved, '${documents.path}${Platform.pathSeparator}take_one_.mid');
      expect(await File(saved).readAsBytes(), [1, 2, 3]);
      expect(await gateway.getDocumentsDirectoryPath(), documents.path);
      expect(await gateway.getTemporaryDirectoryPath(), documents.path);
    },
  );

  test(
    'returns quick directories and includes the application documents folder',
    () async {
      final documents = Directory('${sandbox.path}/documents');
      await documents.create();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => documents.path,
          );
      const gateway = PlatformFileGateway();

      final quickDirectories = await gateway.getQuickDirectories();
      expect(quickDirectories.any((entry) => entry.label == 'Estudio'), isTrue);
      expect(
        quickDirectories.any((entry) => entry.path == documents.path),
        isTrue,
      );
    },
  );
}
