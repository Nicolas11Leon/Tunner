import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_audio_transcoder_port.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';

class _Transcoder implements IAudioTranscoderPort {
  final Uint8List? result;
  int calls = 0;
  String? lastExtension;

  _Transcoder(this.result);

  @override
  bool isSupportedCompressedExtension(String extension) => IAudioTranscoderPort
      .compressedAudioExtensions
      .contains(extension.toLowerCase());

  @override
  Future<Uint8List?> transcodeToWav16BitPcm(
    Uint8List inputBytes, {
    required String fileExtension,
    int targetSampleRate = 44100,
    int channels = 1,
  }) async {
    calls++;
    lastExtension = fileExtension;
    return result;
  }
}

class _ThrowingFileSystemRepository extends NoOpStudioFileSystemRepository {
  const _ThrowingFileSystemRepository();

  @override
  Future<Uint8List> readFile(String relativePath) async =>
      throw StateError('workspace read failed');
}

class _ThrowingReadFileSystem extends NoOpStudioWorkspaceFileSystem {
  @override
  StudioFileSystemRepository get fileSystemRepository =>
      const _ThrowingFileSystemRepository();
}

StudioFileEntity _file(String name, {Object? payload}) => StudioFileEntity(
  id: 'qa-file',
  name: name,
  relativePath: '/workspace/$name',
  modifiedAtMicros: 1,
  extension: name.contains('.') ? name.split('.').last : '',
  fileType: StudioFileType.audioWav,
  payload: payload,
);

void main() {
  group('MainShellFileActions QA-01 data preparation', () {
    test(
      'resolves bytes and UTF-8 text already held by the workspace node',
      () async {
        final context = MainShellContext(
          getContext: () => throw StateError('No widget context needed'),
          isMounted: () => true,
          updateState: (callback) => callback(),
        );
        final actions = MainShellFileActions(context);
        final bytes = Uint8List.fromList([1, 2, 255]);

        expect(
          await actions.resolveFileBytes(_file('audio.wav', payload: bytes)),
          bytes,
        );
        expect(
          await actions.resolveFileBytes(_file('preset.txt', payload: 'Do4')),
          Uint8List.fromList('Do4'.codeUnits),
        );
        expect(
          await actions.resolveFileBytes(
            _file('empty.wav', payload: Uint8List(0)),
          ),
          isEmpty,
        );
      },
    );

    test('logs and returns null when lazy workspace byte reads fail', () async {
      final context = MainShellContext(
        getContext: () => throw StateError('No widget context needed'),
        isMounted: () => true,
        updateState: (callback) => callback(),
      )..fileSystemService = _ThrowingReadFileSystem();
      final actions = MainShellFileActions(context);

      expect(await actions.resolveFileBytes(_file('missing.wav')), isNull);
    });

    test(
      'preserves WAV signatures and transcodes supported compressed files',
      () async {
        final transcoder = _Transcoder(
          Uint8List.fromList([0x52, 0x49, 0x46, 0x46]),
        );
        final context = MainShellContext(
          getContext: () => throw StateError('No widget context needed'),
          isMounted: () => true,
          updateState: (callback) => callback(),
        )..audioTranscoder = transcoder;
        final actions = MainShellFileActions(context);
        final wav = Uint8List.fromList([
          0x52,
          0x49,
          0x46,
          0x46,
          0,
          0,
          0,
          0,
          0x57,
          0x41,
          0x56,
          0x45,
        ]);

        final existingWav = await actions.prepareAudioForDjAndScore(
          _file('already.wav'),
          wav,
        );
        expect(existingWav.wavBytes, wav);
        expect(existingWav.wavFileName, 'already.wav');
        expect(transcoder.calls, 0);

        final converted = await actions.prepareAudioForDjAndScore(
          _file('compressed.MP3'),
          Uint8List.fromList([1, 2, 3]),
        );
        expect(converted.wavBytes, transcoder.result);
        expect(converted.wavFileName, 'compressed.wav');
        expect(transcoder.lastExtension, 'mp3');
        expect(transcoder.calls, 1);
      },
    );

    test(
      'returns unsupported and failed conversions without inventing WAV data',
      () async {
        final transcoder = _Transcoder(null);
        final context = MainShellContext(
          getContext: () => throw StateError('No widget context needed'),
          isMounted: () => true,
          updateState: (callback) => callback(),
        )..audioTranscoder = transcoder;
        final actions = MainShellFileActions(context);
        final bytes = Uint8List.fromList([1, 2]);

        final unsupported = await actions.prepareAudioForDjAndScore(
          _file('track.unknown'),
          bytes,
        );
        expect(unsupported.wavBytes, isNull);
        expect(unsupported.wavFileName, 'track.unknown');
        expect(transcoder.calls, 0);

        final failed = await actions.prepareAudioForDjAndScore(
          _file('track.flac'),
          bytes,
        );
        expect(failed.wavBytes, isNull);
        expect(failed.wavFileName, 'track.flac');
        expect(transcoder.calls, 1);
      },
    );
  });
}
