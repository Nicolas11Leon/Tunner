import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/data/vault_audio_encoder.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_synergy_target.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';

bool _hasEncoders() {
  try {
    final result = Process.runSync('ffmpeg', ['-hide_banner', '-encoders']);
    return result.exitCode == 0 &&
        result.stdout.toString().contains('libmp3lame') &&
        result.stdout.toString().contains(' flac ');
  } on ProcessException {
    return false;
  }
}

void main() {
  final asset = MediaAssetEntity(
    id: 'tone',
    title: 'Tone',
    fileName: 'tone.wav',
    extensionName: 'wav',
    kind: MediaAssetKind.audioTrack,
    durationMs: 1000,
    createdAt: DateTime.utc(2026),
    pcmSamples: Float32List.fromList(
      List.generate(
        44100,
        (i) => 0.25 * math.sin(2 * math.pi * 440 * i / 44100),
      ),
    ),
  );
  final project = TimelineProjectEntity.defaultWorkspace().placeAssetOnTrack(
    asset: asset,
    trackId: 'track_deck_a',
    rawStartMs: 0,
    clipId: 'tone_clip',
  );
  const service = UniversalMediaIoService();
  final assets = {asset.id: asset};

  test('renderiza WAV de 24 bits y comunica avance', () async {
    final progress = <double>[];
    final result = await service.exportTimelineWithProgress(
      project: project,
      assetsById: assets,
      format: MediaExportFormat.wav24Mixdown,
      onProgress: progress.add,
    );
    expect(result.success, isTrue, reason: result.message);
    expect(result.fileName, endsWith('.wav'));
    expect(String.fromCharCodes(result.bytes.take(4)), 'RIFF');
    expect(ByteData.sublistView(result.bytes).getUint16(34, Endian.little), 24);
    expect(progress, isNotEmpty);
    expect(progress.last, 1);
  });

  test(
    'codifica FLAC y MP3 con el codificador local',
    () async {
      for (final format in [
        MediaExportFormat.flacMixdown,
        MediaExportFormat.mp3Mixdown,
      ]) {
        final progress = <double>[];
        final result = await service.exportTimelineWithProgress(
          project: project,
          assetsById: assets,
          format: format,
          onProgress: progress.add,
        );
        expect(result.success, isTrue, reason: result.message);
        expect(result.fileName, endsWith('.${format.fileExtension}'));
        expect(result.bytes.length, greaterThan(100));
        if (format == MediaExportFormat.flacMixdown) {
          expect(String.fromCharCodes(result.bytes.take(4)), 'fLaC');
        } else {
          expect(String.fromCharCodes(result.bytes.take(3)), 'ID3');
        }
        expect(progress.last, 1);
      }
    },
    skip: _hasEncoders() ? false : 'FFmpeg con FLAC y libmp3lame no disponible',
  );

  test('informa un codificador ausente sin producir archivo', () async {
    const unavailable = UniversalMediaIoService(
      audioEncoder: VaultAudioEncoder(executable: '/nonexistent/tunner-ffmpeg'),
    );
    final result = await unavailable.exportTimeline(
      project: project,
      assetsById: assets,
      format: MediaExportFormat.mp3Mixdown,
    );
    expect(result.success, isFalse);
    expect(result.bytes, isEmpty);
    expect(result.message, contains('codificar'));
  });
}
