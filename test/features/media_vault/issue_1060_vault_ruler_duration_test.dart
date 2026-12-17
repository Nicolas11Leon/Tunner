import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_timeline_panel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

TimelineProjectEntity _projectWithDurationMs(int durationMs) {
  final base = TimelineProjectEntity.defaultWorkspace();
  if (durationMs <= 0) return base;
  final firstTrack = base.tracks.first.copyWith(
    clips: <TimelineClipEntity>[
      TimelineClipEntity(
        clipId: 'clip_test_duration',
        assetId: 'asset_test_duration',
        label: 'Test Stem',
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
  group('Issue #1060: Dynamic vault timeline ruler duration and scale', () {
    test('resolveRulerDurationMs and buildRulerSecondMarks scale cleanly', () {
      final empty = _projectWithDurationMs(0);
      expect(MediaVaultTimelinePanel.resolveRulerDurationMs(empty), 30000);
      expect(MediaVaultTimelinePanel.buildRulerSecondMarks(30000), const <int>[
        0,
        5,
        10,
        15,
        20,
        25,
        30,
      ]);

      final tenSec = _projectWithDurationMs(10000);
      expect(MediaVaultTimelinePanel.resolveRulerDurationMs(tenSec), 10000);
      expect(MediaVaultTimelinePanel.buildRulerSecondMarks(10000), const <int>[
        0,
        2,
        4,
        6,
        8,
        10,
      ]);

      final ninetySec = _projectWithDurationMs(90000);
      expect(MediaVaultTimelinePanel.resolveRulerDurationMs(ninetySec), 90000);
      expect(MediaVaultTimelinePanel.buildRulerSecondMarks(90000), const <int>[
        0,
        15,
        30,
        45,
        60,
        75,
        90,
      ]);
    });

    testWidgets(
      '90s project: ruler seeks to 60s and 90s and aligns playhead needle',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
          initialTimeline: _projectWithDurationMs(90000),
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
        final playheadFinder = find.byKey(
          const Key('vault_timeline_scrub_playhead'),
        );
        expect(rulerFinder, findsOneWidget);
        expect(playheadFinder, findsOneWidget);

        for (final label in const <String>[
          '0s',
          '15s',
          '30s',
          '45s',
          '60s',
          '75s',
          '90s',
        ]) {
          expect(
            find.descendant(of: rulerFinder, matching: find.text(label)),
            findsOneWidget,
          );
        }

        final rulerRect = tester.getRect(rulerFinder);

        // Tap at 2/3 of the ruler width -> 60000 ms (60 s).
        final target60Dx = rulerRect.left + rulerRect.width * (2.0 / 3.0);
        await tester.tapAt(Offset(target60Dx, rulerRect.center.dy));
        await tester.pumpAndSettle();

        expect(vm.playheadMs, closeTo(60000, 300));
        final needle60Rect = tester.getRect(playheadFinder);
        expect(needle60Rect.center.dx, closeTo(target60Dx, 3.0));

        // Drag/tap to the right edge of the ruler -> 90000 ms (90 s).
        final target90Dx = rulerRect.right - 1.0;
        await tester.tapAt(Offset(target90Dx, rulerRect.center.dy));
        await tester.pumpAndSettle();

        expect(vm.playheadMs, greaterThan(88000));
        expect(vm.playheadMs, lessThanOrEqualTo(90000));
        final needle90Rect = tester.getRect(playheadFinder);
        expect(needle90Rect.center.dx, closeTo(rulerRect.right - 1.0, 3.0));
      },
    );

    testWidgets(
      '10s project: ruler scales to 10s and playhead never diverges from tap',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = MediaVaultViewModel(
          ioService: const UniversalMediaIoService(),
          initialTimeline: _projectWithDurationMs(10000),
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
        final playheadFinder = find.byKey(
          const Key('vault_timeline_scrub_playhead'),
        );

        for (final label in const <String>[
          '0s',
          '2s',
          '4s',
          '6s',
          '8s',
          '10s',
        ]) {
          expect(
            find.descendant(of: rulerFinder, matching: find.text(label)),
            findsOneWidget,
          );
        }

        final rulerRect = tester.getRect(rulerFinder);

        // Tap at 50% -> 5000 ms (5 s).
        final target50Dx = rulerRect.left + rulerRect.width * 0.5;
        await tester.tapAt(Offset(target50Dx, rulerRect.center.dy));
        await tester.pumpAndSettle();

        expect(vm.playheadMs, closeTo(5000, 100));
        expect(
          tester.getRect(playheadFinder).center.dx,
          closeTo(target50Dx, 3.0),
        );

        // Tap at 90% -> 9000 ms (9 s).
        final target90Dx = rulerRect.left + rulerRect.width * 0.9;
        await tester.tapAt(Offset(target90Dx, rulerRect.center.dy));
        await tester.pumpAndSettle();

        expect(vm.playheadMs, closeTo(9000, 100));
        expect(
          tester.getRect(playheadFinder).center.dx,
          closeTo(target90Dx, 3.0),
        );
      },
    );
  });
}
