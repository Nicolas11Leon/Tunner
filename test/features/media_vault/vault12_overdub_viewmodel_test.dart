import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/i_media_io_port.dart';
import 'package:tunner/features/media_vault/domain/i_vault_overdub_service.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_synergy_target.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_profile.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_signal.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

void main() {
  test('guarda una pista en la posición libre del cabezal', () async {
    final service = _Overdub();
    final vm = MediaVaultViewModel(
      overdubService: service,
      ioService: _Io(),
      initialTimeline: const TimelineProjectEntity(
        projectId: 'p',
        title: 'Proyecto',
        tracks: [
          TimelineTrackEntity(
            trackId: 'a',
            name: 'Base',
            kind: TimelineTrackKind.deckA,
            clips: [
              TimelineClipEntity(
                clipId: 'c',
                assetId: 'a',
                label: 'Base',
                assetKind: MediaAssetKind.audioTrack,
                startMs: 0,
                durationMs: 2000,
              ),
            ],
          ),
        ],
      ),
    );
    expect(vm.overdubCountInBars, 1);
    await vm.startOverdub();
    expect(vm.overdubCountingIn, isTrue);
    expect(service.countIn, greaterThan(Duration.zero));
    await vm.stopOverdub();
    expect(service.cancelled, isTrue);
    expect(service.stopped, isFalse);
    vm.setOverdubCountInBars(0);
    vm.seekPlayheadMs(123);
    await vm.startOverdub();
    expect(vm.overdubTaking, isTrue);
    vm.seekPlayheadMs(999);
    await vm.stopOverdub();
    final clip = vm.timeline.tracks.last.clips.single;
    expect(clip.startMs, 123);
    expect(clip.assetKind, MediaAssetKind.practiceRecording);
    expect(service.stopped, isTrue);
    expect(vm.overdubTaking, isFalse);
    vm.dispose();
  });

  test('conserva la toma sin colocarla si cambia el proyecto', () async {
    final vm = MediaVaultViewModel(
      overdubService: _Overdub(),
      ioService: _Io(),
      initialTimeline: const TimelineProjectEntity(
        projectId: 'p',
        title: 'Proyecto',
        tracks: [
          TimelineTrackEntity(
            trackId: 'a',
            name: 'Base',
            kind: TimelineTrackKind.deckA,
            clips: [
              TimelineClipEntity(
                clipId: 'c',
                assetId: 'a',
                label: 'Base',
                assetKind: MediaAssetKind.audioTrack,
                startMs: 0,
                durationMs: 2000,
              ),
            ],
          ),
        ],
      ),
    );
    vm.setOverdubCountInBars(0);
    await vm.startOverdub();
    vm.setMasterBpm(90);
    await vm.stopOverdub();
    expect(vm.timeline.tracks.length, 1);
    expect(vm.statusMessage, contains('sin colocar'));
    vm.dispose();
  });
}

class _Overdub implements IVaultOverdubService {
  bool stopped = false;
  bool cancelled = false;
  Duration countIn = Duration.zero;
  @override
  Future<VaultLoopbackProfile?> currentProfile() async =>
      const VaultLoopbackProfile(0, 1);
  @override
  Future<VaultLoopbackProfile> calibrate() async =>
      const VaultLoopbackProfile(0, 1);
  @override
  Future<void> startTake(
    Uint8List backingWav, {
    Duration countIn = Duration.zero,
  }) async {
    this.countIn = countIn;
  }

  @override
  Future<Uint8List> stopTake({int? maxDurationMs}) async {
    stopped = true;
    return VaultLoopbackSignal.wav(VaultLoopbackSignal.reference(32000), 32000);
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
  }
}

class _Io extends NoOpMediaIoService {
  @override
  Future<MediaExportResult> exportTimeline({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required MediaExportFormat format,
  }) async => MediaExportResult(
    bytes: VaultLoopbackSignal.wav(VaultLoopbackSignal.reference(32000), 32000),
    fileName: 'base.wav',
    success: true,
    message: 'ok',
  );

  @override
  Future<MediaImportResult> importBytes({
    required String fileName,
    required Uint8List bytes,
  }) async => MediaImportResult(
    success: true,
    message: 'ok',
    importedAssets: [
      MediaAssetEntity(
        id: 'take',
        title: 'Toma',
        fileName: fileName,
        extensionName: 'wav',
        kind: MediaAssetKind.audioTrack,
        durationMs: 160,
        sampleRate: 32000,
        createdAt: DateTime.utc(2026),
        rawBytes: bytes,
      ),
    ],
  );
}
