import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/offline_wav_decoder.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_helpers.dart';

void main() {
  test('compressed extension is inferred from name and binary signatures', () {
    expect(inferDjCompressedExtension('/music/voice.mp3', null, null), 'mp3');
    expect(
      inferDjCompressedExtension(null, 'track.flac', Uint8List(4)),
      'flac',
    );
    expect(
      inferDjCompressedExtension(
        null,
        null,
        Uint8List.fromList([0x4F, 0x67, 0x67, 0x53]),
      ),
      'ogg',
    );
    expect(inferDjCompressedExtension('track.wav', null, null), isNull);
  });

  test('demo rhythm helper emits a decodable mono WAV buffer', () {
    final wav = generateDjAudibleRhythmWav(
      bpm: 120,
      bassFreqHz: 55,
      durationSeconds: 0.25,
      accentLead: true,
    );

    final decoded = OfflineWavDecoder.decode(wav);
    expect(decoded.sampleRate, 44100);
    expect(decoded.channelSamples, hasLength(1));
    expect(decoded.frameCount, 11025);
  });
}
