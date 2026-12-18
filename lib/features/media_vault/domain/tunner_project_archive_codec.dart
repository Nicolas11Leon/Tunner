import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class TunnerProjectAsset {
  const TunnerProjectAsset({required this.relativePath, required this.bytes});

  final String relativePath;
  final Uint8List bytes;
}

class TunnerProjectBundle {
  const TunnerProjectBundle({
    required this.projectName,
    required this.manifestJson,
    required this.assets,
  });

  final String projectName;
  final String manifestJson;
  final List<TunnerProjectAsset> assets;
}

/// Portable `.tunnerproj` codec compressing manifest + embedded assets with
/// FNV-1a 32-bit integrity checksum verification.
class TunnerProjectArchiveCodec {
  const TunnerProjectArchiveCodec._();

  static const String _magic = 'TUNNERPROJ1';

  static int fnv1a32(List<int> data) {
    var hash = 0x811c9dc5;
    for (final byte in data) {
      hash ^= (byte & 0xff);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  static Uint8List encode(TunnerProjectBundle bundle) {
    final payload = <String, dynamic>{
      'magic': _magic,
      'projectName': bundle.projectName,
      'manifest': bundle.manifestJson,
      'assets': bundle.assets
          .map(
            (a) => <String, dynamic>{
              'path': a.relativePath,
              'checksum': fnv1a32(a.bytes),
              'data': base64Encode(a.bytes),
            },
          )
          .toList(),
    };
    final rawBytes = utf8.encode(jsonEncode(payload));
    return Uint8List.fromList(gzip.encode(rawBytes));
  }

  static TunnerProjectBundle decode(Uint8List compressedBytes) {
    final rawJson = utf8.decode(gzip.decode(compressedBytes));
    final map = jsonDecode(rawJson) as Map<String, dynamic>;
    if (map['magic'] != _magic) {
      throw const FormatException('Invalid .tunnerproj archive header.');
    }
    final rawAssets = (map['assets'] as List<dynamic>? ?? const <dynamic>[]);
    final assets = <TunnerProjectAsset>[];
    for (final item in rawAssets) {
      final entry = item as Map<String, dynamic>;
      final bytes = base64Decode(entry['data'] as String);
      final expectedChecksum = entry['checksum'] as int;
      final actualChecksum = fnv1a32(bytes);
      if (actualChecksum != expectedChecksum) {
        throw FormatException(
          'Checksum mismatch for embedded asset ${entry['path']}',
        );
      }
      assets.add(
        TunnerProjectAsset(
          relativePath: entry['path'] as String,
          bytes: Uint8List.fromList(bytes),
        ),
      );
    }
    return TunnerProjectBundle(
      projectName: map['projectName'] as String,
      manifestJson: map['manifest'] as String,
      assets: assets,
    );
  }
}
