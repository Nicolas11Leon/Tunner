import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/offline_wav_decoder.dart';
import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';

void main() {
  final directory = Directory('test/fixtures/acoustic/vcsl');
  final manifest =
      jsonDecode(File('${directory.path}/manifest.json').readAsStringSync())
          as Map<String, dynamic>;
  final samples = manifest['samples'] as List<dynamic>;
  final detector = McleodPitchMethod();

  for (final entry in samples.cast<Map<String, dynamic>>()) {
    final file = entry['file'] as String;
    test('VCSL $file matches its spectral reference', () {
      final bytes = File('${directory.path}/$file').readAsBytesSync();
      expect(sha256.convert(bytes).toString(), entry['sha256']);
      final decoded = OfflineWavDecoder.decode(bytes);
      expect(decoded.sampleRate, entry['sampleRate']);
      expect(decoded.frameCount, 8192);
      final result = detector.estimatePitch(
        decoded.samples,
        sampleRate: decoded.sampleRate,
      );
      expect(result.pitched, isTrue);
      final reference = (entry['referenceHz'] as num).toDouble();
      final error = 1200 * math.log(result.pitchHz / reference) / math.ln2;
      expect(
        error.abs(),
        lessThan(entry['toleranceCents'] as num),
        reason: 'Measured ${result.pitchHz} Hz, reference $reference Hz',
      );
    });
  }
}
