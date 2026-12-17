import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_playback_controller.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_timeline_panel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

TimelineProjectEntity _projectWithDurationMs(int durationMs) {
  final base = TimelineProjectEntity.defaultWorkspace();
  if (durationMs <= 0) return base;
  final firstTrack = base.tracks.first.copyWith(
    clips: <TimelineClipEntity>[
      TimelineClipEntity(
        clipId: 'clip_long_project',
        assetId: 'asset_long_project',
        label: 'Long Session Stem',
        assetKind: MediaAssetKind.audioTrack,
        startMs: 0,
        durationMs: durationMs,
      ),
    ],
  );
  return base.copyWith(
    tracks: <TimelineTrackEntity>[firstTrack, ...base.tracks.skip(1)],
  );
}

void main() {
  group('Issue #1061: Vault seek beyond 10 minutes in long projects', () {
    const twelveMinutesMs = 720000;
    const elevenMinutesMs = 660000;

    testWidgets(
      'MediaVaultPlaybackController seeks to minute 11 in 12-minute session and calls syncAudio(660000)',
      (tester) async {
        final controller = MediaVaultPlaybackController()
          ..setUiTelemetryVisible(true);
        final syncCalls = <int>[];

        controller.start(
          durationMs: () => twelveMinutesMs,
          syncAudio: (fromMs) async => syncCalls.add(fromMs),
        );
        expect(syncCalls, <int>[0]);

        controller.seek(
          elevenMinutesMs,
          maxDurationMs: twelveMinutesMs,
          restartAudio: () async => syncCalls.add(controller.playheadMs),
        );
        await tester.pump();

        expect(controller.playheadMs, elevenMinutesMs);
        expect(controller.playheadNotifier.value, elevenMinutesMs);
        expect(syncCalls, <int>[0, elevenMinutesMs]);

        controller.seek(
          -500,
          maxDurationMs: twelveMinutesMs,
          restartAudio: () async => syncCalls.add(controller.playheadMs),
        );
        expect(controller.playheadMs, 0);

        controller.seek(
          900000,
          maxDurationMs: twelveMinutesMs,
          restartAudio: () async => syncCalls.add(controller.playheadMs),
        );
        expect(controller.playheadMs, twelveMinutesMs);

        controller.stop();
      },
    );

    test(
      'MediaVaultViewModel and resolveRulerDurationMs support 12-minute timeline and clamp bounds',
      () {
        final timeline = _projectWithDurationMs(twelveMinutesMs);
        expect(
          MediaVaultTimelinePanel.resolveRulerDurationMs(timeline),
          twelveMinutesMs,
        );

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
          initialTimeline: timeline,
        )..setUiTelemetryVisible(true);
        addTearDown(vm.dispose);

        vm.seekPlayheadMs(elevenMinutesMs);
        expect(vm.playheadMs, elevenMinutesMs);
        expect(vm.playheadMsNotifier.value, elevenMinutesMs);

        vm.seekPlayheadMs(-250);
        expect(vm.playheadMs, 0);

        vm.seekPlayheadMs(999999);
        expect(vm.playheadMs, twelveMinutesMs);
      },
    );

    testWidgets(
      '12-minute project: scrubbing near the end of the ruler seeks beyond 10 minutes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
          initialTimeline: _projectWithDurationMs(twelveMinutesMs),
        )..setUiTelemetryVisible(true);
        addTearDown(vm.dispose);

        await tester.pumpWidget(
          StudioThemeScope(
            controller: StudioThemeController(),
            child: MaterialApp(
              home: Scaffold(
                body: MediaVaultTimelinePanel(
                  viewModel: vm,
                  timeline: vm.timeline,
                  tokens: StudioDesignTokens.studioDark,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rulerFinder = find.byKey(const Key('vault_timeline_scrub_ruler'));
        final rect = tester.getRect(rulerFinder);

        // Tap at 11/12 (~91.7%) of the ruler -> ~660000 ms (minute 11).
        await tester.tapAt(
          Offset(rect.left + rect.width * (11.0 / 12.0), rect.center.dy),
        );
        await tester.pumpAndSettle();

        expect(vm.playheadMs, closeTo(elevenMinutesMs, 10000));
        expect(vm.playheadMs, greaterThan(600000));
      },
    );
  });
}
