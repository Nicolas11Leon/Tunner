import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_clip_waveform_painter.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_workspace_modal.dart';
import 'package:tunner/features/media_vault/presentation/timeline_arrangement_painter.dart';

void main() {
  test('limita el zoom sin modificar el tiempo de los clips', () {
    final vm = MediaVaultViewModel();
    addTearDown(vm.dispose);
    final timeline = vm.timeline;
    vm.setTrackHeight(1000);
    vm.setZoom(1000);
    expect(vm.trackHeight, 160);
    expect(vm.pixelsPerSecond, 240);
    vm.setTrackHeight(-1);
    vm.setZoom(-1);
    expect(vm.trackHeight, 56);
    expect(vm.pixelsPerSecond, 30);
    vm.setTrackHeight(double.nan);
    vm.setZoom(double.infinity);
    expect(vm.trackHeight, 56);
    expect(vm.pixelsPerSecond, 30);
    expect(vm.timeline, same(timeline));
  });

  testWidgets('aísla la cuadrícula y la forma de onda', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final vm = MediaVaultViewModel();
    addTearDown(vm.dispose);
    final asset = vm.allAssets.firstWhere((a) => a.waveformPeaks.isNotEmpty);
    vm.dropAssetOnTrack(
      asset: asset,
      trackId: vm.timeline.tracks.first.trackId,
      dropMs: 0,
    );
    await tester.pumpWidget(
      StudioThemeScope(
        controller: StudioThemeController(),
        child: MaterialApp(home: MediaVaultWorkspaceModal(viewModel: vm)),
      ),
    );
    await tester.pumpAndSettle();
    final grid = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint && widget.painter is TimelineArrangementPainter,
    );
    expect(grid, findsOneWidget);
    expect(
      find.ancestor(of: grid, matching: find.byType(RepaintBoundary)),
      findsWidgets,
    );
    final waveform = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint && widget.painter is ClipWaveformPainter,
    );
    expect(
      find.ancestor(of: waveform, matching: find.byType(RepaintBoundary)),
      findsWidgets,
    );
  });
}
