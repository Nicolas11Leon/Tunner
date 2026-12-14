import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';

void main() {
  group('FfmpegAudioTranscoderService temporary cleanup', () {
    late Directory temporaryRoot;

    setUp(() async {
      temporaryRoot = await Directory.systemTemp.createTemp(
        'tunner_transcode_cleanup_test_',
      );
    });

    tearDown(() async {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    });

    test(
      'removes old owned directories and preserves recent entries',
      () async {
        final stale = Directory('${temporaryRoot.path}/tunner_transcode_stale');
        final unrelated = Directory(
          '${temporaryRoot.path}/other_service_stale',
        );
        await stale.create();
        await unrelated.create();
        final matchingFile = File(
          '${temporaryRoot.path}/tunner_transcode_file',
        );
        await matchingFile.writeAsString('preserve');
        final staleModified = (await stale.stat()).modified;
        final futureNow = staleModified.add(const Duration(hours: 25));

        await FfmpegAudioTranscoderService.cleanStaleTemporaryDirectories(
          temporaryRoot: temporaryRoot,
          now: futureNow,
        );

        expect(await stale.exists(), isFalse);
        expect(await unrelated.exists(), isTrue);
        expect(await matchingFile.exists(), isTrue);

        final recent = Directory(
          '${temporaryRoot.path}/tunner_transcode_recent',
        );
        await recent.create();
        await FfmpegAudioTranscoderService.cleanStaleTemporaryDirectories(
          temporaryRoot: temporaryRoot,
        );
        expect(await recent.exists(), isTrue);
      },
    );

    test('preserves an entry exactly at the 24 hour boundary', () async {
      final boundary = Directory(
        '${temporaryRoot.path}/tunner_transcode_boundary',
      );
      await boundary.create();
      final modified = (await boundary.stat()).modified;
      final boundaryNow = modified.add(
        FfmpegAudioTranscoderService.staleTemporaryDirectoryAge,
      );

      await FfmpegAudioTranscoderService.cleanStaleTemporaryDirectories(
        temporaryRoot: temporaryRoot,
        now: boundaryNow,
      );

      expect(await boundary.exists(), isTrue);
    });
  });
}
