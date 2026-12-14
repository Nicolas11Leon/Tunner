import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';

class NativeWavMemoryBuffer {
  final Float32List left;
  final Float32List right;
  final int sampleRate;

  const NativeWavMemoryBuffer({
    required this.left,
    required this.right,
    required this.sampleRate,
  });
}

abstract final class NativeWavMemoryDecoder {
  static Future<NativeWavMemoryBuffer?> decode(
    Uint8List bytes, {
    required bool runInIsolate,
  }) async {
    final decoded = runInIsolate
        ? await Isolate.run(() => OfflineWavDecoder.decode(bytes))
        : OfflineWavDecoder.decode(bytes);
    if (decoded.frameCount <= 0 || decoded.channelSamples.isEmpty) return null;
    final left = Float32List.fromList(decoded.channelSamples.first);
    final right = decoded.channelSamples.length > 1
        ? Float32List.fromList(decoded.channelSamples[1])
        : left;
    return NativeWavMemoryBuffer(
      left: left,
      right: right,
      sampleRate: decoded.sampleRate,
    );
  }

  static String? inferCompressedExtension(
    String? filePath,
    String? title,
    Uint8List? bytes,
  ) {
    for (final candidate in [filePath, title]) {
      if (candidate != null && candidate.contains('.')) {
        final extension = candidate.split('.').last.trim().toLowerCase();
        if (extension.isNotEmpty && extension != 'wav') return extension;
      }
    }
    if (bytes != null && bytes.length >= 4) {
      if ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
          (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0)) {
        return 'mp3';
      }
      if (bytes[0] == 0x66 &&
          bytes[1] == 0x4c &&
          bytes[2] == 0x61 &&
          bytes[3] == 0x43) {
        return 'flac';
      }
      if (bytes[0] == 0x4f &&
          bytes[1] == 0x67 &&
          bytes[2] == 0x67 &&
          bytes[3] == 0x53) {
        return 'ogg';
      }
    }
    return null;
  }
}
