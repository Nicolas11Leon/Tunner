import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/universal_importer/presentation/score_import_file_picker.dart';

class _PickerGateway implements IPlatformFileGateway {
  _PickerGateway({this.result, this.error});

  final PlatformPickedFile? result;
  final Object? error;
  List<String>? allowedExtensions;

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    this.allowedExtensions = allowedExtensions;
    if (error case final error?) throw error;
    return result;
  }

  @override
  Future<String> getDocumentsDirectoryPath() async => '/tmp';

  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '/tmp/$fileName';
}

class _CapturingLogger implements IStudioLogger {
  final warnings =
      <({String tag, String message, Object? error, StackTrace? stackTrace})>[];

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {}

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    warnings.add((
      tag: tag,
      message: message,
      error: error,
      stackTrace: stackTrace,
    ));
  }
}

void main() {
  test(
    'returns selected bytes and requests supported score/audio formats',
    () async {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final gateway = _PickerGateway(
        result: PlatformPickedFile(name: 'pieza.musicxml', bytes: bytes),
      );

      final picked = await ScoreImportFilePicker.pick(gateway: gateway);

      expect(picked?.bytes, same(bytes));
      expect(picked?.fileName, 'pieza.musicxml');
      expect(
        gateway.allowedExtensions,
        containsAll(['mp3', 'wav', 'musicxml', 'midi', 'pdf']),
      );
    },
  );

  test('returns null when cancelled or selected file has no bytes', () async {
    expect(await ScoreImportFilePicker.pick(gateway: _PickerGateway()), isNull);
    expect(
      await ScoreImportFilePicker.pick(
        gateway: _PickerGateway(
          result: const PlatformPickedFile(name: 'remoto.wav'),
        ),
      ),
      isNull,
    );
  });

  test('logs picker failures and returns null', () async {
    final logger = _CapturingLogger();
    final error = StateError('native picker failed');

    final picked = await ScoreImportFilePicker.pick(
      gateway: _PickerGateway(error: error),
      logger: logger,
    );

    expect(picked, isNull);
    expect(logger.warnings, hasLength(1));
    expect(logger.warnings.single.tag, 'ScoreImportFilePicker');
    expect(logger.warnings.single.error, same(error));
    expect(logger.warnings.single.stackTrace, isNotNull);
  });
}
