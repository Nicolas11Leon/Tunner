import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/tunner_project_archive_codec.dart';

void main() {
  test(
    'TunnerProjectArchiveCodec round-trips bundle and verifies checksums',
    () {
      final bundle = TunnerProjectBundle(
        projectName: 'Session Alpha',
        manifestJson: '{"bpm":124}',
        assets: [
          TunnerProjectAsset(
            relativePath: 'stems/bass.wav',
            bytes: Uint8List.fromList([1, 2, 3, 4, 5, 6]),
          ),
        ],
      );

      final encoded = TunnerProjectArchiveCodec.encode(bundle);
      final decoded = TunnerProjectArchiveCodec.decode(encoded);

      expect(decoded.projectName, 'Session Alpha');
      expect(decoded.manifestJson, '{"bpm":124}');
      expect(decoded.assets.length, 1);
      expect(decoded.assets.first.relativePath, 'stems/bass.wav');
      expect(decoded.assets.first.bytes, orderedEquals([1, 2, 3, 4, 5, 6]));
    },
  );
}
